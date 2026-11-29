<#

    Connect to MS Eval center and download selected ISO files

#>


# Define download dir
# ------------------------------------------------------------
$DownloadDir = "C:\Scripts\Downloads"


# Create Required folders
# ------------------------------------------------------------
if (-not (Test-Path $DownloadDir)) {
    New-Item -Path $DownloadDir -ItemType Directory -Force | Out-Null
}

if (-not (Test-Path "$DownloadDir\ISO")) {
    New-Item -Path "$DownloadDir\ISO" -ItemType Directory -Force | Out-Null
}

if (-not (Test-Path "$DownloadDir\Media")) {
    New-Item -Path "$DownloadDir\Media" -ItemType Directory -Force | Out-Null
}


# Define OS ISO files to download
# ------------------------------------------------------------
$EvalCenter = Invoke-WebRequest -Uri "https://www.microsoft.com/en-us/evalcenter" -UseBasicParsing
$EvalVersions = ($EvalCenter.links | where {$_.href -like "*evaluate-windows-server-20*"}).href | 
    ForEach-Object { [regex]::Match($_, '\d{4}(?=-|$)').Value } |
        Sort-Object -Unique
$ServerVersionsISO = $EvalVersions | Out-GridView -Title "Select the required Windows Server versions" -OutputMode Multiple


# Download Selected Media Files
# ------------------------------------------------------------
$ServerVersionsISO | Foreach {

    $Response = Invoke-WebRequest -Uri "https://www.microsoft.com/en-us/evalcenter/download-windows-server-$($_)" -UseBasicParsing
    $Source = ($response.Links | Where { $_.'aria-label' -like "*ISO*en-US*" }).href

    $Destination = Join-Path "$DownloadDir\ISO" "Server_$($_)_Eval.iso"
    if (Test-Path $Destination) {
        Write-Host "ISO already exists: $Destination"
        return
    }

    if (-not $Source) {
        Write-Warning "No ISO download URL found for Windows Server $_"
        return
    }

    Start-BitsTransfer -Source $Source -Destination $Destination


    if (Test-Path $Destination) {
        Mount-DiskImage -ImagePath $Destination -StorageType ISO | Out-Null
	    $MountDrive = $((Get-DiskImage -ImagePath $Destination | get-volume).DriveLetter) + ":"
    }
    if (Test-Path -Path "$MountDrive\sources\install.wim") {
        $Target = Join-Path "$DownloadDir\Media" "Server_$($_)_Eval"

        New-Item -Path $Target -ItemType Directory | Out-Null
        Copy-Item -Path "$MountDrive\*" -Destination "$Target\" -Recurse
    }

    Dismount-DiskImage -ImagePath $Destination | Out-Null
}
