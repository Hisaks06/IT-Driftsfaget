# Import Active Directory Module
Import-Module ActiveDirectory

# ============================
# Domain Info
# ============================
$Domain    = (Get-CimInstance Win32_ComputerSystem).Domain
$DomainDN      = (($Domain -split '\.') | ForEach-Object { "DC=$_" }) -join ','
$DomainNetBIOS = (Get-ADDomain).NetBIOSName

$FileServer = "FS01"
$DepartmentSharePath = "\\$FileServer\Felles"

Write-Host "Domain: $Domain, DomainDN: $DomainDN"

# ============================
# Define Destination OU
# ============================
$DestinationOU = "OU=UserGroups,OU=Grupper,OU=$DomainNetBIOS,$DomainDN"

# Verify OU exists
if (-not (Get-ADOrganizationalUnit -Filter {DistinguishedName -eq $DestinationOU} -ErrorAction SilentlyContinue)) {
    Write-Host "ERROR: Destination OU '$DestinationOU' does not exist!"
    throw "Destination OU '$DestinationOU' does not exist!"
} else {
    Write-Host "Destination OU '$DestinationOU' found."
}

# ============================
# Load CSV (Groups to Create)
# ============================
$CSVPath = "C:\Temp\Groups\NewStandardGroups.csv"
if (-not (Test-Path $CSVPath)) {
    Write-Host "ERROR: CSV file not found at $CSVPath"
    throw "CSV file not found at $CSVPath"
}

$Groups = Import-Csv $CSVPath

Write-Host "CSV file loaded with $($Groups.Count) groups."

# ============================
# Debug CSV structure
# ============================
Write-Host "Verifying CSV structure..."
$Groups | Select-Object -First 1 | Format-List * # Display all properties of the first row in CSV

# ============================
# Define Valid Group Scopes and Categories
# ============================
$ValidScopes = "Global", "DomainLocal", "Universal"
$ValidCategories = "Security", "Distribution"

# ============================
# Process Groups
# ============================
$CreatedCount = 0
$SkippedCount = 0
$ErrorCount = 0

foreach ($Group in $Groups) {
    # Debugging: Check what properties are available for the group
    Write-Host "Processing group: $($Group.PSObject.Properties.Name)"

    # Explicitly access the property names
    $GroupName = $Group.'GroupName'
    $GroupScope = $Group.'GroupScope'
    $GroupCategory = $Group.'GroupCategory'
    $Description = $Group.'Description'

    Write-Host "Using GroupName: '$GroupName', GroupScope: '$GroupScope', GroupCategory: '$GroupCategory', Description: '$Description'"

    # Check if group already exists
    $ExistingGroup = Get-ADGroup -Filter { SamAccountName -eq $GroupName } -ErrorAction SilentlyContinue
    if ($ExistingGroup) {
        Write-Host "Group '$GroupName' already exists. Skipping..."
        $SkippedCount++
        continue
    }

    # Validate Group Scope and Category
    if ($ValidScopes -notcontains $GroupScope) {
        Write-Host "ERROR: Invalid GroupScope '$GroupScope' for '$GroupName'."
        $ErrorCount++
        continue
    }

    if ($ValidCategories -notcontains $GroupCategory) {
        Write-Host "ERROR: Invalid GroupCategory '$GroupCategory' for '$GroupName'."
        $ErrorCount++
        continue
    }

    # Create Group with Description
    try {
        New-ADGroup -Name $GroupName `
            -SamAccountName $GroupName `
            -GroupScope $GroupScope `
            -GroupCategory $GroupCategory `
            -Description $Description `
            -Path $DestinationOU `
            -Verbose

        Write-Host "Created group '$GroupName' in '$DestinationOU' with description '$Description'."
        $CreatedCount++
    } catch {
        Write-Host "ERROR: Failed to create group '$GroupName'. Error: $_"
        $ErrorCount++
    }

    # =================================
    # Create Department Folder
    # =================================

    if (-not (Test-Path $DepartmentSharePath)) {
        throw "Department share not reachable: $DepartmentSharePath"
    }

    $DepartmentFolderPath = "$DepartmentSharePath\$GroupName"
    try {
        if (-not (Test-Path $DepartmentFolderPath)) {
            New-Item -Path $DepartmentFolderPath -ItemType Directory -ErrorAction Stop | Out-Null
        }
    } catch {
        $msg = "Failed to create department folder for $GroupName. Skipping group."
        Write-Warning $msg
        $msg | Out-File $LogFile -Append
        continue
    }


    if (-not (Get-ADOrganizationalUnit -Identity $DestinationOU -ErrorAction SilentlyContinue)) {
        Write-Warning "OU does not exist: '$DestinationOU'"
        continue
    }

    # =================================
    # Set NTFS Permissions on Department Folder
    # =================================

    try {
        $acl = Get-Acl $DepartmentFolderPath
        $acl.SetAccessRuleProtection($true, $false)

        $groupRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            "$DomainNetBIOS\$GroupName",
            "FullControl",
            "ContainerInherit,ObjectInherit",
            "None",
            "Allow"
        )

        $adminRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            "BUILTIN\Administrators",
            "FullControl",
            "ContainerInherit,ObjectInherit",
            "None",
            "Allow"
        )

        $systemRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            "NT AUTHORITY\SYSTEM",
            "FullControl",
            "ContainerInherit,ObjectInherit",
            "None",
            "Allow"
        )

        $acl.SetAccessRule($groupRule)
        $acl.AddAccessRule($adminRule)
        $acl.AddAccessRule($systemRule)

        Set-Acl -Path $DepartmentFolderPath -AclObject $acl
    } catch {
        $msg = "Failed to set NTFS permissions for $GroupName"
        Write-Warning $msg
        $msg | Out-File $LogFile -Append
    }
}

# ============================
# Summary
# ============================
Write-Host "Bulk Group Creation Summary:"
Write-Host "Groups Created: $CreatedCount"
Write-Host "Groups Skipped: $SkippedCount"
Write-Host "Groups Failed: $ErrorCount"
Write-Host "Bulk Group Creation Script Finished"
