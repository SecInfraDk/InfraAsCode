# Required for unsigned scripts & modules.
# ------------------------------------------------------------
#Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force -Confirm:$false


# Path to PVE scripts and Functions.
# ------------------------------------------------------------
$RootPath  = "C:\Scripts"


# JSON directory Path
# ------------------------------------------------------------
Import-Module WebAdministration -ErrorAction Stop

$DefaultSite  = Get-ChildItem "IIS:\Sites" | Select-Object -First 1
$SiteName     = $DefaultSite.Name
$PhysicalPath = [Environment]::ExpandEnvironmentVariables($DefaultSite.physicalPath)

if ([string]::IsNullOrWhiteSpace($PhysicalPath) -or (-not (Test-Path -Path $PhysicalPath))) {
    throw "Invalid IIS physical path: $PhysicalPath"
}

$JSONRoot = Join-Path -Path $PhysicalPath -ChildPath "\Deployment\ConfigFiles"
if (-NOT (Test-Path -Path "$JSONRoot\JSON")) {
    throw "JSON Path not found"
    Start-Sleep -Seconds 9999
}


# Import Shared modules
# ------------------------------------------------------------
# Rember to update the PATH
Get-ChildItem -Path $RootPath -Recurse -File -Filter "*.psm1" |
    ForEach-Object { Import-Module -Name $_.FullName -Force }


# Import master config
# ------------------------------------------------------------
$MasterConfigFile = Get-ChildItem -Path $RootPath -Recurse -File -Filter "MasterServerConfig.json"
$MasterConfig = Get-Content -Path $MasterConfigFile.FullName | ConvertFrom-Json


# Find Existing Domains.
# ------------------------------------------------------------
#$MacFilter = ((IP2Mac -IpAddress "0.0.0.11") -split("-"))[-1]
$ExistingServers = (Get-ChildItem -Path "$JSONRoot\JSON" -Filter "*.json" | % { Get-Content $_.FullName | ConvertFrom-Json })

if ($ExistingServers.JoinOptions.UserDNSDomain.Count -gt 1) {
    $SelectedDomain = $ExistingServers.JoinOptions.UserDNSDomain | Select-Object -Unique | Out-GridView -Title "Select AD domain where to join the server" -OutputMode Single
} else {
    $SelectedDomain = $ExistingServers.JoinOptions.UserDNSDomain
}
$DomainServers = $ExistingServers | where {$_.JoinOptions.UserDNSDomain -eq $SelectedDomain}
if ($null -eq $DomainServers) {
    Throw "No Active Directory domains have been created, use C:\Scripts\Tools\Create-VMDomain.ps1 to create."
}

# Select server type to add
# ------------------------------------------------------------
$SelectedServers = $MasterConfig | Select-Object Name,Description | Where {$_.Name -notlike "*NODE*" -and $_.Name -NotIn $DomainServers.Name} | Out-GridView -Title "Select servers to add to selected domain" -OutputMode Multiple


Foreach ($Server in $SelectedServers.Name) {

    $ServerData = $MasterConfig | Where {$_.Name -eq $Server}

    # Get IP addr from server master data, and replace with default network definition
    $NewNetworkAddress = (($DomainServers[0].Network.IPv4Address -Split("\."))[0..2]) -join(".")
    $NetworkData       = $ServerData.Network.IPv4Address -split("\.")
    $ServerAddress     = ($NetworkData)[-1]
    $OldNetworkAddress = ($NetworkData[0..2]) -join(".")

    # Update the Server Values
    $ServerData.Network.IPv4Address     = ($NewNetworkAddress, $ServerAddress) -join(".")
    $ServerData.Network.PhysicalAddress = ("00","00") + (((IP2Mac -IpAddress $ServerData.Network.IPv4Address) -Split("-"))[2..5]) -Join("-")
    $ServerData.Network.DefaultGateway  = ($NewNetworkAddress, "1") -join(".")

    # Update DNS servers
    $ServerData.Network.DNSServers = $ServerData.Network.DNSServers -replace "^$([regex]::Escape($OldNetworkAddress))\.(\d+)$", "$NewNetworkAddress.`$1"

    # Update Domain Value
    if ($ServerData.DomainName -ne $null) {
        $ServerData.DomainName = $SelectedDomain
    }

    # Update Domain Join values
    $ServerData.JoinOptions.UserDNSDomain = $DomainServers[0].JoinOptions.UserDNSDomain
    $ServerData.JoinOptions.UserDomain    = $DomainServers[0].JoinOptions.UserDomain
    $ServerData.JoinOptions.Password      = $DomainServers[0].JoinOptions.Password

    if (-NOT (Test-Path -Path "$JSONRoot\JSON\$($ServerData.Network.PhysicalAddress).json")) {
        $ServerData | ConvertTo-Json -Depth 5 | Out-File -FilePath "$JSONRoot\JSON\$($ServerData.Network.PhysicalAddress).json" -Encoding utf8
    } else {
        Write-Warning "The server $($ServerData.Name).$($ServerData.JoinOptions.UserDNSDomain) already exist"
    }
}


<#
# Create selected servers
# Change to Universal CreateVM script
# ------------------------------------------------------------
switch(Prompt-YesNo -Title "Create Servers" -Message "Execute the Create-PVEServers script ?")
{
	0 { }
	1 { 
        $CreateVM = Get-ChildItem -Path $RootPath -Recurse -File -Filter "Create-PVEVMs.ps1"
        & $CreateVM.FullName
      }
}
#>
