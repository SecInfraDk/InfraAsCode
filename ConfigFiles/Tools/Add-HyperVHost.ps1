<#
.SYNOPSIS

.DESCRIPTION

.NOTES

.EXAMPLE

#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing


$ScriptRoot = "C:\Scripts\InfraAsCode\ConfigFiles"

# Import master config
# ------------------------------------------------------------
if (-NOT (Test-Path -Path "$ScriptRoot\MasterServerConfig.json")) {

    Add-Type -AssemblyName System.Windows.Forms

    $FileDialog = New-Object System.Windows.Forms.OpenFileDialog
    $FileDialog.InitialDirectory = $RootPath
    $FileDialog.Filter = "JSON files (*.json)|*.json"
    $FileDialog.Title  = "Select file"

    if ($FileDialog.ShowDialog() -eq "OK") {
        $MasterJSON = Get-Content -Path $FileDialog.FileName | ConvertFrom-Json
    }
    else {
        Throw "No file selected"
    }
} else {
    $MasterJSON  = Get-Content "$ScriptRoot\MasterServerConfig.json" | ConvertFrom-Json
}

$MasterJSON = $MasterJSON | Where {$_.Name -like "*Node*"}


# Guest JSON directory Path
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
    New-Item -Path "$JSONRoot\JSON" -ItemType Directory | Out-Null
}


# Load Template "Function"
# ------------------------------------------------------------
$loadTemplate = {
    Write-Host $ServerTemplate.SelectedIndex
    $JSON.Roles

    if ($ServerTemplate.SelectedIndex -eq 0) {
        $ServerName.Parent.Controls | Foreach {
            if ($_ -like "System.Windows.Forms.TextBox*") {
                $_.clear()
            }
            if ($_ -like "System.Windows.Forms.ListBox*") {
                $_.Items.Clear()
            }
            if ($_ -like "System.Windows.Forms.ComboBox*") {
                $_.SelectedIndex = 0
            }
            if ($_ -like "System.Windows.Forms.NumericUpDown*") {
                $_.Value = 1
            }
        }

    } else {
        $Script:JSON = $MasterJSON[$($ServerTemplate.SelectedIndex -1)]

        # Populate form controls
        $ServerName.Text         = $JSON.Name
        $Description.Text        = $JSON.Description
        $DomainName.Text         = $(if ($null -eq $JSON.DomainName) { "" } else { $JSON.DomainName })

        # Join options
        $UserDomain.Text         = $JSON.JoinOptions.UserDomain
        $UserDNSDomain.Text      = $JSON.JoinOptions.UserDNSDomain
        $OrganizationalUnit.Text = $(if ($null -eq $JSON.JoinOptions.OrganizationalUnit) { "" } else { $JSON.JoinOptions.OrganizationalUnit })
        $UserName.Text           = $JSON.JoinOptions.Username
        $Password.Text           = $JSON.JoinOptions.Password

        # Network
#        $MACAddress.Text         = $JSON.Network.PhysicalAddress
        $IPAddress.Text          = $JSON.Network.IPv4Address
        $SubnetMask.Text         = $JSON.Network.SubnetMask
        $DefaultGateway.Text     = $JSON.Network.DefaultGateway
        $DNSServers.Text         = ($JSON.Network.DNSServers -join ", ")

        # Hardware
#        $CPUSockets.Value        = $JSON.Hardware.CPUSockets
#        $CPUCores.Value          = $JSON.Hardware.CPUCores
#        $MaxMemory.SelectedItem  = $JSON.Hardware.MaxMemory
#        $OSDisk.SelectedItem     = $JSON.Hardware.Disks.System

        # Data Disks
#        for ($i=0; $i -lt $ComboDataDisks.Count; $i++) {
#            if ($i -lt $JSON.Hardware.Disks.Data.Count) {
#                $ComboDataDisks[$i].SelectedItem = [int]$JSON.Hardware.Disks.Data[$i]
#            }
#            else {
#                $ComboDataDisks[$i].SelectedItem = 0
#            }
#        }
    }
}

<#
$UpdateMac = {
    if ([System.Net.IPAddress]::TryParse(($IPAddress.Text), [ref]$null)) {
        $ip = ($IPAddress.Text) -split("\.")
        $MACAddress.Text = "BC-24-{0:X2}-{1:X2}-{2:X2}-{3:X2}" -f [int]$ip[0], [int]$ip[1], [int]$ip[2], [int]$ip[3]
    } else {
        $MACAddress.Text = "Err"
    }
}
#>

$ShowRoles = {
<#
    $RolesJSON = Get-Content "$JSONRoot\MasterRoles.json" -Raw | ConvertFrom-Json
    $RolesJSON | % {
        $displayName = '"{0}";' -f $_.DisplayName
        $Name = '"{0}";' -f $_.Name
        Write-Host ('[PSCustomObject]@{{ "DisplayName" = {0,-38} "Name" = {1,-26} }}' -f $DisplayName, $Name)
    }
#>

    $RolesJSON  = @(
        [PSCustomObject]@{ "DisplayName" = "Hyper-V";             "Name" = "Hyper-V";             }
        [PSCustomObject]@{ "DisplayName" = "Failover Clustering"; "Name" = "Failover-Clustering"; }
    )


    # Roles list Window
    # ------------------------------------------------------------
    $Rolesform = New-Object System.Windows.Forms.Form
    $Rolesform.Text = 'Select Server Roles'
    $Rolesform.Size = New-Object System.Drawing.Size(300,525)
    #$Rolesform.StartPosition = 'CenterScreen'
    $Rolesform.StartPosition = "CenterParent"
    $Rolesform.FormBorderStyle = 'FixedDialog'
    $Rolesform.MaximizeBox = $false
    $Rolesform.MinimizeBox = $false

    # Roles Check List Box
    $Rolesclb = New-Object System.Windows.Forms.CheckedListBox
    $Rolesclb.Location = New-Object System.Drawing.Point(10,15)
    $Rolesclb.Size = New-Object System.Drawing.Size(270,450)
    $Rolesclb.CheckOnClick = $true

    for ($i=0; $i -lt $Rolesclb.Items.Count; $i++) {
        $Rolesclb.SetItemChecked($i, $false)
    }

    foreach ($Feature in $RolesJSON) {
        $Item = [PSCustomObject]@{
            Name        = $Feature.Name
            DisplayName = $Feature.DisplayName
        }
        [void]$Rolesclb.Items.Add($item)

        if ($JSON.Roles.Name -contains $Feature.Name) {
            $Rolesclb.SetItemChecked($Rolesclb.Items.Count - 1, $true)
        }
    }

    # Show DisplayName in UI
    $Rolesclb.DisplayMember = "DisplayName"
    $Rolesform.Controls.Add($Rolesclb)

    # Update Botton
    $updateButton = New-Object System.Windows.Forms.Button
    $updateButton.Location = New-Object System.Drawing.Point(120,465)
    $updateButton.Size = New-Object System.Drawing.Size(73,22)
    $updateButton.Text = 'Update'
    $updateButton.Add_Click({

        $json.Roles = $Rolesclb.CheckedItems
        $Rolesform.Close()

    })
    $Rolesform.Controls.Add($updateButton)

    # Exit Button
    $exitButton = New-Object System.Windows.Forms.Button
    $exitButton.Location = New-Object System.Drawing.Point(205,465)
    $exitButton.Size = New-Object System.Drawing.Size(73,22)
    $exitButton.Text = 'Exit'
    $Rolesform.CancelButton = $exitButton
    $Rolesform.Controls.Add($exitButton)

    $Rolesform.ShowDialog() | Out-Null
}

$ShowTasks = {

<#
    $TasksJSON = Get-Content "$JSONRoot\MasterTasks.json" -Raw | ConvertFrom-Json
    $TasksJSON | % {
        $displayName = '"{0}";' -f $_.DisplayName
        $Name = '"{0}";' -f $_.Name
        Write-Host ('[PSCustomObject]@{{ "DisplayName" = {0,-50} "Name" = {1,-24} "Priority" = {2,-4}}}' -f $DisplayName, $Name, $("$($_.Priority)"))
    }
#>


    $TasksJSON = @(
        [PSCustomObject]@{ "DisplayName" = "General Cleanup Script";                          "Name" = "Cleanup.ps1";           "Priority" = 100 }
    )


    # Roles list Window
    # ------------------------------------------------------------
    $Tasksform = New-Object System.Windows.Forms.Form
    $Tasksform.Text = 'Select RunOnce'
    $Tasksform.Size = New-Object System.Drawing.Size(400,525)
    $Tasksform.StartPosition = "CenterParent"
    $Tasksform.FormBorderStyle = 'FixedDialog'
    $Tasksform.MaximizeBox = $false
    $Tasksform.MinimizeBox = $false

    # Roles List Box
    $Tasksclb = New-Object System.Windows.Forms.CheckedListBox
    $Tasksclb.Location = New-Object System.Drawing.Point(10,15)
    $Tasksclb.Size = New-Object System.Drawing.Size(370,450)
    $Tasksclb.CheckOnClick = $true

    foreach ($Task in $($TasksJSON | Sort-Object -Property Priority)) {
        # Store object instead of just string
        [void]$Tasksclb.Items.Add([PSCustomObject]@{
            Name        = $Task.Name
            DisplayName = "($($Task.Priority)) $($Task.DisplayName)"
            Priority    = $Task.Priority
        })
        if ($JSON.Tasks.Name -contains $Task.name) {
            $Tasksclb.SetItemChecked($Tasksclb.Items.Count - 1, $true)
        }
    }

    $Tasksclb.DisplayMember = "DisplayName"

    $Tasksclb.Add_ItemCheck({

        # Only act when checking (not unchecking)
        if ($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {

            $selectedItem = $Tasksclb.Items[$_.Index]
            $priority = $selectedItem.Priority

            for ($i = 0; $i -lt $Tasksclb.Items.Count; $i++) {

                if ($i -ne $_.Index) {

                    $item = $Tasksclb.Items[$i]

                    # Same priority → uncheck
                    if ($item.Priority -eq $priority -and $Tasksclb.GetItemChecked($i)) {
                        $Tasksclb.SetItemChecked($i, $false)
                    }
                }
            }
        }
    })

    $Tasksform.Controls.Add($Tasksclb)

    $updateButton = New-Object System.Windows.Forms.Button
    $updateButton.Location = New-Object System.Drawing.Point(120,465)
    $updateButton.Size = New-Object System.Drawing.Size(73,22)
    $updateButton.Text = 'Update'
    $updateButton.Add_Click({

        #$listRoles.Items.Clear()
        #foreach ($role in $Tasksclb.CheckedItems) {
        #        [void]$listRoles.Items.Add($role.Name)
        #}
        $JSON.Tasks = $Tasksclb.CheckedItems
#        Write-Host $Tasksclb.CheckedItems
#        Write-Host $JSON.Tasks
        $Tasksform.Close()
    
    })
    $Tasksform.Controls.Add($updateButton)

    $exitButton = New-Object System.Windows.Forms.Button
    $exitButton.Location = New-Object System.Drawing.Point(205,465)
    $exitButton.Size = New-Object System.Drawing.Size(73,22)
    $exitButton.Text = 'Exit'
    $Tasksform.CancelButton = $exitButton
    $Tasksform.Controls.Add($exitButton)

    $Tasksform.ShowDialog() | Out-Null
}

$update= {
    # Convert FormData To JSON config and Save
    # ------------------------------------------------------------
    $DomainName = $DomainName.Text.Trim()
    $OrganizationalUnit = $OrganizationalUnit.Text.Trim()

    $Roles = @(
        foreach ($roleName in $($json.Roles.name)) {
            [ordered]@{
                name   = $roleName
                status = 'Pending'
            }
        }
    )

    $Tasks = @(
        foreach ($taskName in $JSON.Tasks.Name) {
            [ordered]@{
                name   = $taskName
                status = 'Pending'
            }
        }
    )

    $Compute = @(
        $ComputeMacOne.Text.Trim().ToUpperInvariant() -replace("[:-]","-")
        $ComputeMacTwo.Text.Trim().ToUpperInvariant() -replace("[:-]","-")
    )
    
    $Storage = @(
        if ($StorageMacOne.Text.Trim()) {
            [ordered]@{
                PhysicalAddress  = $StorageMacOne.Text.Trim().ToUpperInvariant() -replace("[:-]","-")
                IPv4Address = $StorageIPOne.Text.Trim()
                SubnetMask  = $StorageMaskOne.Text.Trim()
            }
        }

        if ($StorageMacTwo.Text.Trim()) {
            [ordered]@{
                PhysicalAddress  = $StorageMacTwo.Text.Trim().ToUpperInvariant() -replace("[:-]","-")
                IPv4Address = $StorageIPTwo.Text.Trim()
                SubnetMask  = $StorageMaskTwo.Text.Trim()
            }
        }
    )

    $ServerConfig = [ordered]@{
        Name        = $ServerName.Text.Trim()
        Description = $Description.Text.Trim()
        DomainName  = if ($DomainName) { $DomainName } else { $null }

        JoinOptions = [ordered]@{
            UserDomain         = $UserDomain.Text.Trim()
            UserDNSDomain      = $UserDNSDomain.Text.Trim()
            OrganizationalUnit = if ($OrganizationalUnit) { $OrganizationalUnit } else { $null }
            Username           = $UserName.Text.Trim()
            Password           = $Password.Text
        }

        Network = [ordered]@{
            PhysicalAddress = @(
                    ($MGMTMacOne.Text -replace("[:-]","-")),
                    ($MGMTMacTwo.Text -replace("[:-]","-"))
                )
            IPv4Address     = $IPAddress.Text.Trim()
            SubnetMask      = $SubnetMask.Text.Trim()
            DefaultGateway  = $DefaultGateway.Text.Trim()
            DNSServers      = @($DNSServers.Text.Trim() -split(", "))
        }

        Roles    = $Roles
        Tasks    = $Tasks
    }


    if ($Storage.Count -gt 0) {
        $ServerConfig.Network['Storage'] = $Storage
    }

    if ($Compute.Count -gt 0) {
        $ServerConfig.Network['Compute'] = $Compute
    }

    $ServerJsonData = $ServerConfig | ConvertTo-Json -Depth 5 | Out-File -FilePath "$JSONRoot\JSON\$(($ServerConfig.Network.PhysicalAddress)[0]).json" -Encoding utf8 -ErrorAction Stop
    $Queryform.Close()
}


# Query window
# ------------------------------------------------------------
$Queryform = New-Object System.Windows.Forms.Form
$Queryform.Text = 'Create VM'
$Queryform.Size = New-Object System.Drawing.Size(530,760)
$Queryform.StartPosition = 'CenterScreen'
$Queryform.FormBorderStyle = 'Fixed3D'
$Queryform.MaximizeBox = $false
$Queryform.MinimizeBox = $false

# ------------------------------------------------------------
# Server Name and Description
# ------------------------------------------------------------

# Server Information Label
$JoinOptionsLabel = New-Object System.Windows.Forms.Label
$JoinOptionsLabel.Location = New-Object System.Drawing.Point(10,15)
$JoinOptionsLabel.Size = New-Object System.Drawing.Size(150,15)
$JoinOptionsLabel.Text = 'Server Information:'
$Queryform.Controls.Add($JoinOptionsLabel)

$line = New-Object System.Windows.Forms.Panel
$line.Location = New-Object System.Drawing.Point(12, 30)
$line.Size = New-Object System.Drawing.Size(135, 1)
$line.BackColor = [System.Drawing.Color]::Gray
$Queryform.Controls.Add($line)

# ------------------------------------------------------------
# Server Template Label
$ServerTemplateLabel = New-Object System.Windows.Forms.Label
$ServerTemplateLabel.Location = New-Object System.Drawing.Point(10,40)
$ServerTemplateLabel.Size = New-Object System.Drawing.Size(120,20)
$ServerTemplateLabel.Text = 'Select Template:'
$Queryform.Controls.Add($ServerTemplateLabel)

# Server Name
$ServerTemplate = New-Object System.Windows.Forms.ComboBox
$ServerTemplate.Location = New-Object System.Drawing.Point(160,40)
$ServerTemplate.Size = New-Object System.Drawing.Size(110,20)
$ServerTemplate.DropDownStyle = 'DropDownList'

[void]$ServerTemplate.Items.AddRange(@("Select template") + $MasterJSON.name)

$ServerTemplate.SelectedIndex = 0
$ServerTemplate.Add_SelectedIndexChanged({ & $loadTemplate })
$Queryform.Controls.Add($ServerTemplate)


# Server Name Label
$ServerNameLabel = New-Object System.Windows.Forms.Label
$ServerNameLabel.Location = New-Object System.Drawing.Point(10,65)
$ServerNameLabel.Size = New-Object System.Drawing.Size(120,20)
$ServerNameLabel.Text = 'Server Name:'
$Queryform.Controls.Add($ServerNameLabel)

# Server Name
$ServerName = New-Object System.Windows.Forms.TextBox
$ServerName.Location = New-Object System.Drawing.Point(160,65)
$ServerName.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($ServerName)

# Description Label
$DescriptionLabel = New-Object System.Windows.Forms.Label
$DescriptionLabel.Location = New-Object System.Drawing.Point(10,90)
$DescriptionLabel.Size = New-Object System.Drawing.Size(120,20)
$DescriptionLabel.Text = 'Description:'
$Queryform.Controls.Add($DescriptionLabel)

# Description
$Description = New-Object System.Windows.Forms.TextBox
$Description.Location = New-Object System.Drawing.Point(160,90)
$Description.Size = New-Object System.Drawing.Size(350,20)
$Queryform.Controls.Add($Description)

# Domain Name Label
$DomainNameLabel = New-Object System.Windows.Forms.Label
$DomainNameLabel.Location = New-Object System.Drawing.Point(10,115)
$DomainNameLabel.Size = New-Object System.Drawing.Size(120,20)
$DomainNameLabel.Text = 'Domain Name:'
$Queryform.Controls.Add($DomainNameLabel)

# Domain Name
$DomainName = New-Object System.Windows.Forms.TextBox
$DomainName.Location = New-Object System.Drawing.Point(160,115)
$DomainName.Size = New-Object System.Drawing.Size(200,20)
$Queryform.Controls.Add($DomainName)


# ------------------------------------------------------------
# Domain Join Options.
# ------------------------------------------------------------

# Join Options Label
$JoinOptionsLabel = New-Object System.Windows.Forms.Label
$JoinOptionsLabel.Location = New-Object System.Drawing.Point(10,150)
$JoinOptionsLabel.Size = New-Object System.Drawing.Size(145,15)
$JoinOptionsLabel.Text = 'Domain Join:'
$Queryform.Controls.Add($JoinOptionsLabel)

$line = New-Object System.Windows.Forms.Panel
$line.Location = New-Object System.Drawing.Point(12, 165)
$line.Size = New-Object System.Drawing.Size(135, 1)
$line.BackColor = [System.Drawing.Color]::Gray
$Queryform.Controls.Add($line)

# ------------------------------------------------------------

# User Domain Label
$UserDomainLabel = New-Object System.Windows.Forms.Label
$UserDomainLabel.Location = New-Object System.Drawing.Point(10,175)
$UserDomainLabel.Size = New-Object System.Drawing.Size(120,20)
$UserDomainLabel.Text = 'UserDomain:'
$Queryform.Controls.Add($UserDomainLabel)

# User Domain
$UserDomain = New-Object System.Windows.Forms.TextBox
$UserDomain.Location = New-Object System.Drawing.Point(160,175)
$UserDomain.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($UserDomain)

# User DNS Domain Label
$UserDNSDomainLabel = New-Object System.Windows.Forms.Label
$UserDNSDomainLabel.Location = New-Object System.Drawing.Point(10,200)
$UserDNSDomainLabel.Size = New-Object System.Drawing.Size(120,15)
$UserDNSDomainLabel.Text = 'UserDNSDomain:'
$Queryform.Controls.Add($UserDNSDomainLabel)

# User DNS Domain
$UserDNSDomain = New-Object System.Windows.Forms.TextBox
$UserDNSDomain.Location = New-Object System.Drawing.Point(160,200)
$UserDNSDomain.Size = New-Object System.Drawing.Size(200,20)
$Queryform.Controls.Add($UserDNSDomain)

# Organizational Unit Label
$OrganizationalUnitLabel = New-Object System.Windows.Forms.Label
$OrganizationalUnitLabel.Location = New-Object System.Drawing.Point(10,225)
$OrganizationalUnitLabel.Size = New-Object System.Drawing.Size(120,20)
$OrganizationalUnitLabel.Text = 'Organizational Unit:'
$Queryform.Controls.Add($OrganizationalUnitLabel)

# Organizational Unit
$OrganizationalUnit = New-Object System.Windows.Forms.TextBox
$OrganizationalUnit.Location = New-Object System.Drawing.Point(160,225)
$OrganizationalUnit.Size = New-Object System.Drawing.Size(350,20)
$Queryform.Controls.Add($OrganizationalUnit)

# UserName Label
$UserNameLabel = New-Object System.Windows.Forms.Label
$UserNameLabel.Location = New-Object System.Drawing.Point(10,250)
$UserNameLabel.Size = New-Object System.Drawing.Size(130,20)
$UserNameLabel.Text = 'Username:'
$Queryform.Controls.Add($UserNameLabel)

# UserName
$UserName = New-Object System.Windows.Forms.TextBox
$UserName.Location = New-Object System.Drawing.Point(160,250)
$UserName.Size = New-Object System.Drawing.Size(150,20)
$Queryform.Controls.Add($UserName)

# Password Label
$PasswordLabel = New-Object System.Windows.Forms.Label
$PasswordLabel.Location = New-Object System.Drawing.Point(10,275)
$PasswordLabel.Size = New-Object System.Drawing.Size(130,20)
$PasswordLabel.Text = 'Password:'
$Queryform.Controls.Add($PasswordLabel)

# Password
$Password = New-Object System.Windows.Forms.TextBox
$Password.Location = New-Object System.Drawing.Point(160,275)
$Password.Size = New-Object System.Drawing.Size(150,20)
$Queryform.Controls.Add($Password)


# ------------------------------------------------------------
# Network Options.
# ------------------------------------------------------------

# Network Label
$NetworkLabel = New-Object System.Windows.Forms.Label
$NetworkLabel.Location = New-Object System.Drawing.Point(10,310)
$NetworkLabel.Size = New-Object System.Drawing.Size(145,15)
$NetworkLabel.Text = 'Management Network:'
$Queryform.Controls.Add($NetworkLabel)

$line = New-Object System.Windows.Forms.Panel
$line.Location = New-Object System.Drawing.Point(12, 325)
$line.Size = New-Object System.Drawing.Size(135, 1)
$line.BackColor = [System.Drawing.Color]::Gray
$Queryform.Controls.Add($line)

# ------------------------------------------------------------

# Mac Address Label
$MGMTLabel = New-Object System.Windows.Forms.Label
$MGMTLabel.Location = New-Object System.Drawing.Point(10,335)
$MGMTLabel.Size = New-Object System.Drawing.Size(120,20)
$MGMTLabel.Text = 'Interfaces:'
$Queryform.Controls.Add($MGMTLabel)

# Mac Address One
$MGMTMacOne = New-Object System.Windows.Forms.TextBox
$MGMTMacOne.Location = New-Object System.Drawing.Point(160,335)
$MGMTMacOne.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($MGMTMacOne)

# Mac Address Two
$MGMTMacTwo = New-Object System.Windows.Forms.TextBox
$MGMTMacTwo.Location = New-Object System.Drawing.Point(280,335)
$MGMTMacTwo.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($MGMTMacTwo)

# IPv4Address Label
$IPAddressLabel = New-Object System.Windows.Forms.Label
$IPAddressLabel.Location = New-Object System.Drawing.Point(10,360)
$IPAddressLabel.Size = New-Object System.Drawing.Size(120,20)
$IPAddressLabel.Text = 'IP Address:'
$Queryform.Controls.Add($IPAddressLabel)

# IPv4Address
$IPAddress = New-Object System.Windows.Forms.TextBox
$IPAddress.Location = New-Object System.Drawing.Point(160,360)
$IPAddress.Size = New-Object System.Drawing.Size(110,20)
$IPAddress.Add_TextChanged(
    {
        $MGMT_IP = $IPAddress.Text.Trim()
        if ($MGMT_IP -notmatch '^(?:[0-9]{1,3}\.){3}([0-9]{1,3})$') { return }

        $lastOctet = [int]$Matches[1]
        if ($lastOctet -gt 255) { return }

        $lastOctetPattern = '(?<=\.)(?:x|[0-9]{1,3})$'
        $StorageIPOne.Text = $StorageIPOne.Text -replace $lastOctetPattern, "$lastOctet"
        $StorageIPTwo.Text = $StorageIPTwo.Text -replace $lastOctetPattern, "$lastOctet"
    }
)
$Queryform.Controls.Add($IPAddress)

# SubnetMask Label
$SubnetMaskLabel = New-Object System.Windows.Forms.Label
$SubnetMaskLabel.Location = New-Object System.Drawing.Point(10,385)
$SubnetMaskLabel.Size = New-Object System.Drawing.Size(120,20)
$SubnetMaskLabel.Text = 'Subnet Mask:'
$Queryform.Controls.Add($SubnetMaskLabel)

# SubnetMask
$SubnetMask = New-Object System.Windows.Forms.TextBox
$SubnetMask.Location = New-Object System.Drawing.Point(160,385)
$SubnetMask.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($SubnetMask)

# Default Gateway Label
$DefaultGatewayLabel = New-Object System.Windows.Forms.Label
$DefaultGatewayLabel.Location = New-Object System.Drawing.Point(10,410)
$DefaultGatewayLabel.Size = New-Object System.Drawing.Size(120,20)
$DefaultGatewayLabel.Text = 'Default Gateway:'
$Queryform.Controls.Add($DefaultGatewayLabel)

# Default Gateway
$DefaultGateway = New-Object System.Windows.Forms.TextBox
$DefaultGateway.Location = New-Object System.Drawing.Point(160,410)
$DefaultGateway.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($DefaultGateway)

# DNS Servers Label
$DNSServersLabel = New-Object System.Windows.Forms.Label
$DNSServersLabel.Location = New-Object System.Drawing.Point(10,435)
$DNSServersLabel.Size = New-Object System.Drawing.Size(120,20)
$DNSServersLabel.Text = 'DNS Servers:'
$Queryform.Controls.Add($DNSServersLabel)

# DNS Servers
$DNSServers = New-Object System.Windows.Forms.TextBox
$DNSServers.Location = New-Object System.Drawing.Point(160,435)
$DNSServers.Size = New-Object System.Drawing.Size(250,20)
$Queryform.Controls.Add($DNSServers)

# Network Label
$NetworkLabel = New-Object System.Windows.Forms.Label
$NetworkLabel.Location = New-Object System.Drawing.Point(10,470)
$NetworkLabel.Size = New-Object System.Drawing.Size(145,15)
$NetworkLabel.Text = 'Compute Network:'
$Queryform.Controls.Add($NetworkLabel)

$line = New-Object System.Windows.Forms.Panel
$line.Location = New-Object System.Drawing.Point(12, 485)
$line.Size = New-Object System.Drawing.Size(135, 1)
$line.BackColor = [System.Drawing.Color]::Gray
$Queryform.Controls.Add($line)

# Mac Address Label
$DATALabel = New-Object System.Windows.Forms.Label
$DATALabel.Location = New-Object System.Drawing.Point(10,495)
$DATALabel.Size = New-Object System.Drawing.Size(120,20)
$DATALabel.Text = 'Interfaces:'
$Queryform.Controls.Add($DATALabel)

# Mac Address One
$ComputeMacOne = New-Object System.Windows.Forms.TextBox
$ComputeMacOne.Location = New-Object System.Drawing.Point(160,495)
$ComputeMacOne.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($ComputeMacOne)

# Mac Address Two
$ComputeMacTwo = New-Object System.Windows.Forms.TextBox
$ComputeMacTwo.Location = New-Object System.Drawing.Point(280,495)
$ComputeMacTwo.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($ComputeMacTwo)

# Network Label
$NetworkLabel = New-Object System.Windows.Forms.Label
$NetworkLabel.Location = New-Object System.Drawing.Point(10,530)
$NetworkLabel.Size = New-Object System.Drawing.Size(145,15)
$NetworkLabel.Text = 'Storage Network:'
$Queryform.Controls.Add($NetworkLabel)

$line = New-Object System.Windows.Forms.Panel
$line.Location = New-Object System.Drawing.Point(12, 545)
$line.Size = New-Object System.Drawing.Size(135, 1)
$line.BackColor = [System.Drawing.Color]::Gray
$Queryform.Controls.Add($line)

# Mac Address Label
$StorageLabel = New-Object System.Windows.Forms.Label
$StorageLabel.Location = New-Object System.Drawing.Point(10,555)
$StorageLabel.Size = New-Object System.Drawing.Size(120,20)
$StorageLabel.Text = 'Interfaces:'
$Queryform.Controls.Add($StorageLabel)

# Mac Address One
$StorageMacOne = New-Object System.Windows.Forms.TextBox
$StorageMacOne.Location = New-Object System.Drawing.Point(160,555)
$StorageMacOne.Size = New-Object System.Drawing.Size(110,20)
$StorageMacOne.Add_TextChanged(
    {
        if ($StorageMacOne.Text.Trim() -notmatch '^(?:[0-9A-F]{2}-){5}[0-9A-F]{2}$') {
            return
        }

        if ($IPAddress.Text.Trim() -notmatch '^(?:[0-9]{1,3}\.){3}([0-9]{1,3})$') {
            return
        }

        $lastOctet = [int]$Matches[1]
        if ($lastOctet -gt 255) {
            return
        }

        $StorageIPOne.Text   = "10.71.1.$lastOctet"
        $StorageIPTwo.Text   = "10.71.2.$lastOctet"
        $StorageMaskOne.Text = '255.255.255.0'
        $StorageMaskTwo.Text = '255.255.255.0'
    }
)
$Queryform.Controls.Add($StorageMacOne)

# Mac Address Two
$StorageMacTwo = New-Object System.Windows.Forms.TextBox
$StorageMacTwo.Location = New-Object System.Drawing.Point(280,555)
$StorageMacTwo.Size = New-Object System.Drawing.Size(110,20)
$Queryform.Controls.Add($StorageMacTwo)

# IPv4Address Label
$IPAddressLabel = New-Object System.Windows.Forms.Label
$IPAddressLabel.Location = New-Object System.Drawing.Point(10,580)
$IPAddressLabel.Size = New-Object System.Drawing.Size(120,20)
$IPAddressLabel.Text = 'IP Address:'
$Queryform.Controls.Add($IPAddressLabel)

# IPv4Address
$StorageIPOne = New-Object System.Windows.Forms.TextBox
$StorageIPOne.Location = New-Object System.Drawing.Point(160,580)
$StorageIPOne.Size = New-Object System.Drawing.Size(110,20)
$StorageIPOne.ReadOnly   = $true
$Queryform.Controls.Add($StorageIPOne)

# IPv4Address
$StorageIPTwo = New-Object System.Windows.Forms.TextBox
$StorageIPTwo.Location = New-Object System.Drawing.Point(280,580)
$StorageIPTwo.Size = New-Object System.Drawing.Size(110,20)
$StorageIPTwo.ReadOnly   = $true
$Queryform.Controls.Add($StorageIPTwo)

# SubnetMask Label
$SubnetMaskLabel = New-Object System.Windows.Forms.Label
$SubnetMaskLabel.Location = New-Object System.Drawing.Point(10,605)
$SubnetMaskLabel.Size = New-Object System.Drawing.Size(120,20)
$SubnetMaskLabel.Text = 'Subnet Mask:'
$Queryform.Controls.Add($SubnetMaskLabel)

# SubnetMask
$StorageMaskOne = New-Object System.Windows.Forms.TextBox
$StorageMaskOne.Location = New-Object System.Drawing.Point(280,605)
$StorageMaskOne.Size = New-Object System.Drawing.Size(110,20)
$StorageMaskOne.ReadOnly = $true
$Queryform.Controls.Add($StorageMaskOne)

# SubnetMask
$StorageMaskTwo = New-Object System.Windows.Forms.TextBox
$StorageMaskTwo.Location = New-Object System.Drawing.Point(160,605)
$StorageMaskTwo.Size = New-Object System.Drawing.Size(110,20)
$StorageMaskTwo.ReadOnly = $true
$Queryform.Controls.Add($StorageMaskTwo)


# ------------------------------------------------------------
# Roles..
# ------------------------------------------------------------

$btnAddRoles = New-Object System.Windows.Forms.Button
$btnAddRoles.Text = "Add/Remove Roles and Features"
$btnAddRoles.Location = New-Object System.Drawing.Point(10, 655)
$btnAddRoles.Size = New-Object System.Drawing.Size(190, 25)
$btnAddRoles.Add_Click({ & $ShowRoles })
$Queryform.Controls.Add($btnAddRoles)


# ------------------------------------------------------------
# Tasks..
# ------------------------------------------------------------

$btnAddTasks = New-Object System.Windows.Forms.Button
$btnAddTasks.Text = "Add/Remove RunOnce Tasks/Scripts"
$btnAddTasks.Location = New-Object System.Drawing.Point(210, 655)
$btnAddTasks.Size = New-Object System.Drawing.Size(210, 25)
$btnAddTasks.Add_Click({ & $ShowTasks })
$Queryform.Controls.Add($btnAddTasks)

# ------------------------------------------------------------
# Buttons
# ------------------------------------------------------------

# Add / Update button
$updateButton = New-Object System.Windows.Forms.Button
$updateButton.Location = New-Object System.Drawing.Point(320,690)
$updateButton.Size = New-Object System.Drawing.Size(73,22)
$updateButton.Text = 'Create'
$updateButton.Add_Click($update)
$Queryform.Controls.Add($updateButton)

# Exit Button
$exitButton = New-Object System.Windows.Forms.Button
$exitButton.Location = New-Object System.Drawing.Point(405,690)
$exitButton.Size = New-Object System.Drawing.Size(73,22)
$exitButton.Text = 'Exit'
$Queryform.CancelButton = $exitButton
$Queryform.Controls.Add($exitButton)

$Queryform.ShowDialog() | Out-Null
