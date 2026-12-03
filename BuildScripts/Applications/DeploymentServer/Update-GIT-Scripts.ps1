# Path to PVE scripts and Functions.
# ------------------------------------------------------------
if ($PSScriptRoot -and $PSScriptRoot -ne "") {
    $RootPath = $PSScriptRoot
} else {
    $RootPath  = "C:\Scripts"
}


# Select platform.
# ------------------------------------------------------------
$ComputerSystem = Get-CimInstance -ClassName Win32_ComputerSystem
switch ($ComputerSystem.Manufacturer) {
    "QEMU" {
        $Platform = "ProxmoxAsCode"
    }
    "Microsoft Corporation" {
        if ($ComputerSystem.Model -eq "Virtual Machine") {
            $Platform = "HyperVAsCode"
        }
    }
    "VMware, Inc." {
        $Platform = "VMwareAsCode"
    }
}

if (-not $Platform) {
    throw "Unsupported virtualization platform: $($ComputerSystem.Manufacturer) / $($ComputerSystem.Model)"
}


# List all GIT Repos
# ------------------------------------------------------------
$Uri = "https://api.github.com/orgs/SecInfraDk/repos?per_page=100"
$Repositories = Invoke-RestMethod -Uri $Uri -UseBasicParsing -ErrorAction Stop


# Select Required Repos
# ------------------------------------------------------------
$RequiredRepos = @("InfraAsCode","InfraTools","InfraModules")
$RequiredRepos += $Platform


# Download and Extract Repo files
# ------------------------------------------------------------
$Repositories | Where {$_.name -in $RequiredRepos} | ForEach-Object {

    $RepoPath = "$RootPath\$($_.Name)"
    $ZipPath  = "$RepoPath.zip"
    $Name = $_.Name

    # Download
    Invoke-RestMethod -Uri "$($_.html_url)/zipball/$($_.Default_Branch)" -UseBasicParsing -OutFile $ZipPath

    # Expand
    Expand-Archive -Path $ZipPath -DestinationPath $RepoPath -Force

    # Cleanup
    $ExtractedRoot = Get-ChildItem -Path $RepoPath -Filter "*$Name*" -Directory | Select-Object -First 1
    $Files = (Get-ChildItem -Path $ExtractedRoot.FullName -Recurse -file).FullName
    
    $Files | foreach {
        $Destination = $_ -replace("\\$($ExtractedRoot.Name)", "")
        $Parent = $(Split-Path -Path $Destination -Parent)
        
        if (!(Test-Path -Path $Parent)) {
            New-Item -Path $Parent -ItemType Directory | Out-Null
        }
        Move-Item -Path $($_) -Destination $Destination -Force
    }

    Remove-Item -Path $ExtractedRoot.FullName -Recurse -Force

    Remove-Item -Path $ZipPath
}
