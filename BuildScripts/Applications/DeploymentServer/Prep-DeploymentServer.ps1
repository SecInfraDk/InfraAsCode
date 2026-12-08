<# 

    Create folder structure.
    Download scripts from Github.

    ToDo:
    - IF HyperV VM enable PS Module

#>
[CmdletBinding()]
param()


# Keep PowerShell window open on errors
# ------------------------------------------------------------
trap {
    Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red
    Read-Host "Press ENTER to close"
    break
}


# Path to PVE scripts and Functions.
# ------------------------------------------------------------
if ($PSScriptRoot -and $PSScriptRoot -ne "") {
    $RootPath = $PSScriptRoot
} else {
    $RootPath  = "C:\Scripts"
}


# Virtual Directory Name
# ------------------------------------------------------------
$WebLocation  = "Deployment"


# Install IIS Service
# ------------------------------------------------------------
Write-Verbose -Message "Configure DSC to install required Roles"
$Features = @("Web-Server",
              "Web-WebServer",
              "Web-Common-Http",
              "Web-Default-Doc",
              "Web-Dir-Browsing",
              "Web-Http-Errors",
              "Web-Static-Content",
              "Web-Http-Redirect",
              "Web-Health",
              "Web-Http-Logging",
              "Web-Performance",
              "Web-Stat-Compression",
              "Web-Mgmt-Tools",
              "Web-Mgmt-Console",
              "Web-IP-Security",
              "Web-Windows-Auth"
              )


# Start local DSC configuration for Windows Features
# ------------------------------------------------------------
$DscPath = "$env:ProgramData\Bootstrap\DSC"

New-Item -Path $DscPath -ItemType Directory -Force | Out-Null

# Generate DSC configuration from the requested server roles.
# JSON contains only the feature names; DSC owns installation state.
Configuration ServerRoles {

    Import-DscResource -ModuleName PSDesiredStateConfiguration

    Node localhost {
    
        foreach ($Feature in $Features) {

            WindowsFeature $Feature {
                Name   = $Feature
                Ensure = 'Present'
            }
        }

    }
}

[DSCLocalConfigurationManager()]
Configuration DSCLCM {

    Node localhost {

        Settings {
            RefreshMode                    = 'Push'                  # Use local DSC Config
            ConfigurationMode              = 'ApplyAndAutoCorrect'   # Reinstall missing roles and featuers
            ConfigurationModeFrequencyMins = 30                      # Check every 30 min
            RefreshFrequencyMins           = 30                      # 
            RebootNodeIfNeeded             = $true                   # 
            ActionAfterReboot              = 'ContinueConfiguration' # 
        }
    }
}

DSCLCM -OutputPath $DscPath | Out-Null
Set-DscLocalConfigurationManager -Path $DscPath -Force

# Compile configuration and submit it to the local DSC engine.
ServerRoles -OutputPath $DscPath | Out-Null

Start-DscConfiguration -Path $DscPath -Force | Out-Null


# Wait for DSC to complete before continuing
# ------------------------------------------------------------
Write-Verbose -Message "Wait DSC Configuration"
$DscJob = Get-Job | Where-Object { $_.Command -like '*Start-DscConfiguration*' -and $_.State -eq 'Running' }
if ($DscJob) { $DscJob | Wait-Job | Receive-Job -ErrorAction Stop }


# Get Default Site configuration
# ------------------------------------------------------------
Write-Verbose -Message "Import Web Admin Modules"
Import-Module WebAdministration -ErrorAction Stop

$DefaultSite  = Get-ChildItem "IIS:\Sites" | Select-Object -First 1
$SiteName     = $DefaultSite.Name
$PhysicalPath = [Environment]::ExpandEnvironmentVariables($DefaultSite.physicalPath)


# Ensure IIS have been installed, and we can find the default site path.
# ------------------------------------------------------------
if ([string]::IsNullOrWhiteSpace($PhysicalPath) -or (-not (Test-Path -Path $PhysicalPath))) {
    throw "Invalid IIS physical path: $PhysicalPath"
}


# Create Virtual Directory
# ------------------------------------------------------------
Write-Verbose -Message "Create Web Virtual Directory"

$FileLocation = Join-Path -Path $PhysicalPath -ChildPath $WebLocation

if (-NOT (Test-Path "$FileLocation")) {
    New-Item -Path "$FileLocation" -ItemType Directory | Out-Null
}

$DeploymentSite = Get-WebVirtualDirectory -Site $DefaultSite.Name -Name $WebLocation -ErrorAction SilentlyContinue
if (-NOT ($DeploymentSite)) {
    New-WebVirtualDirectory -Site $DefaultSite.Name -Name $WebLocation -PhysicalPath "$FileLocation" -Force | Out-Null
}


# Allow Directory Browse
# ------------------------------------------------------------
Write-Verbose -Message "Configure Dir Browse"

If (-NOT ((Get-WebConfigurationProperty -Location "$($DefaultSite.Name)/$WebLocation" -filter "/system.webServer/directoryBrowse" -Name enabled).Value)) {
    Set-WebConfigurationProperty -Location "$($DefaultSite.Name)/$WebLocation" -filter "/system.webServer/directoryBrowse" -Name enabled -Value $true
}

# Add FileExtension .PS1
# ------------------------------------------------------------
Write-Verbose -Message "Add PowerShell Extension"

$StaticContent = Get-WebConfigurationProperty -Location "$($DefaultSite.Name)/$WebLocation" -Filter "system.webServer/staticContent" -Name "."
if (-NOT ($StaticContent.Collection.fileExtension.Contains(".ps1"))) {
    Add-WebConfigurationProperty -Location "$($DefaultSite.Name)/$WebLocation" -Filter "system.webServer/staticContent" -Name "." -Value @{ fileExtension='.ps1'; mimeType='text/plain' }
}


# Select platform.
# ------------------------------------------------------------
Write-Verbose -Message "Select Platform"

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
Write-Verbose -Message "Download required files from GIT"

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


# Initiate ISO Download.
# ------------------------------------------------------------
$MediaScript = Get-ChildItem -Path $RootPath -Recurse -Filter "Get-IntallMediaFiles.ps1"
Start-Process -FilePath "Powershell.exe" -ArgumentList $($MediaScript.FullName)
