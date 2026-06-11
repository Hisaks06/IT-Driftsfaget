Import-Module ActiveDirectory

# =============================
# Configuration
# =============================
$Domain = (Get-ADDomain)
$DomainFQDN = $Domain.DNSRoot
$DomainNetBIOS = $Domain.NetBIOSName
$DomainDN = $Domain.DistinguishedName

$FileServer = "FS01"
$HomeSharePath = "\\$FileServer\Home$"
$HomeDrive     = "H:"
$PasswordLength = 14

# CSV path (leave empty for single user)
$CsvPath = "C:\Temp\Users\NewUsers.csv"

$Users = @()

# =============================
# Collect users
# =============================
if ([string]::IsNullOrWhiteSpace($CsvPath)) {
    # Single user mode
    $FirstName = Read-Host "Enter first name"
    $LastName  = Read-Host "Enter last name"
    $Department = Read-Host "Enter Department"
    $Groups    = Read-Host "Enter group(s), comma-separated" -Split ',' | ForEach-Object { $_.Trim() }
    
    if ([string]::IsNullOrWhiteSpace($FirstName) -or [string]::IsNullOrWhiteSpace($LastName)) {
        Write-Host "First name and Last name are required." -ForegroundColor Red
        exit
    }

    $Users += [PSCustomObject]@{
        FirstName  = $FirstName
        LastName   = $LastName
        Department = $Department
        Groups     = $Groups -join ','
    }

} else {
    # Bulk mode
    if (-not (Test-Path $CsvPath)) {
        Write-Host "CSV file not found. Aborting." -ForegroundColor Red
        exit
    }
    $Users = Import-Csv $CsvPath

    # Validate CSV
    foreach ($user in $Users) {
        if ([string]::IsNullOrWhiteSpace($user.FirstName) -or [string]::IsNullOrWhiteSpace($user.LastName)) {
            Write-Host "CSV row missing FirstName or LastName. Aborting." -ForegroundColor Red
            exit
        }
        if ([string]::IsNullOrWhiteSpace($user.Department)) {
            Write-Host "CSV row missing Department. Aborting." -ForegroundColor Red
            exit
        }
        if ([string]::IsNullOrWhiteSpace($user.Groups)) {
            $user.Groups = "" # Default to empty if no group provided
        }
        if ([string]::IsNullOrWhiteSpace($User.EmployeeId)) {
            Write-Host "CSV row missing EmployeeId. Aborting." -ForegroundColor Red
            exit
        }
    }
}

$Results = @()

# =================================
# User Creation Loop
# =================================

foreach ($User in $Users) {

    # =================================
    # Check for existing user by EmployeeId
    # =================================

    $existingByEmployee = Get-ADUser -Filter "EmployeeId -eq '$($User.EmployeeId)'" -ErrorAction SilentlyContinue

    if ($existingByEmployee) {
        Write-Host "User with EmployeeId $($User.EmployeeId) already exists: $($existingByEmployee.SamAccountName). Skipping." -ForegroundColor Yellow
        
        #Update attributes
        Set-ADUser $existingByEmployee `
            -GivenName $User.FirstName `
            -SurName $User.LastName `
            -DisplayName "$($User.FirstName) $($User.LastName)" `
            -Department $User.Department
        Write-Host "Updated existing user: $($existingByEmployee.SamAccountName)" -ForegroundColor Cyan
        continue
        
    }

    # =================================
    # Generate Unique Username
    # =================================

    $fnPart = if ($User.FirstName.Length -ge 3) { $User.FirstName.Substring(0,3) } else { $User.FirstName }
    $lnPart = if ($User.LastName.Length  -ge 3) { $User.LastName.Substring(0,3) } else { $User.LastName }

    do {
        $randNum  = Get-Random -Minimum 100 -Maximum 1000
        $Username = ($fnPart + $lnPart + $randNum).ToLower()
        $existingUser = Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue
    } while ($existingUser)

    Write-Host "Generated unique username: $Username" -ForegroundColor Cyan

    # =================================
    # Determine OU Path
    # =================================

    $Department = $User.Department.Trim()
    $OUPath = "OU=$Department,OU=Users,OU=$DomainNetBIOS,$DomainDN"

    # =================================
    # Create secure password
    # =================================

    Add-Type -AssemblyName System.Security
    $PlainPassword = -join (
        (48..57 + 65..90 + 97..122 + 33,35,36,37,38,64) |
        Get-Random -Count $PasswordLength |
        ForEach-Object { [char]$_ }
    )
    $Password = ConvertTo-SecureString $PlainPassword -AsPlainText -Force

    # =================================
    # Create Home Folder
    # =================================

    if (-not (Test-Path $HomeSharePath)) {
        throw "Home share not reachable: $HomeSharePath"
    }

    $HomeFolderPath = "$HomeSharePath\$Username"
    try {
        if (-not (Test-Path $HomeFolderPath)) {
            New-Item -Path $HomeFolderPath -ItemType Directory -ErrorAction Stop | Out-Null
        }
    } catch {
        $msg = "Failed to create home folder for $Username. Skipping user."
        Write-Warning $msg
        $msg | Out-File $LogFile -Append
        continue
    }


    if (-not (Get-ADOrganizationalUnit -Identity $OUPath -ErrorAction SilentlyContinue)) {
        Write-Warning "OU does not exist: '$OUPath'"
        continue
    }

    # =================================
    # Create AD User
    # =================================

    Write-Host ">>> ABOUT TO CREATE USER: $Username" -ForegroundColor Magenta
    Start-Sleep -Seconds 2

    try {
        New-ADUser `
            -Name $Username `
            -SamAccountName $Username `
            -GivenName $User.FirstName `
            -Surname $User.LastName `
            -DisplayName "$($User.FirstName) $($User.LastName)" `
            -UserPrincipalName "$Username@$DomainFQDN" `
            -AccountPassword $Password `
            -ChangePasswordAtLogon $true `
            -EmployeeId $User.EmployeeId `
            -Enabled $true `
            -Path $OUPath `
            -HomeDrive $HomeDrive `
            -HomeDirectory $HomeFolderPath `
            -ErrorAction Stop
    } catch {
        $msg = "Failed to create AD user $Username. Skipping."
        Write-Warning $msg
        $msg | Out-File $LogFile -Append
        continue
    }

    Write-Host ">>> USER CREATION COMMAND EXECUTED" -ForegroundColor Green
    Get-ADUser -Identity $Username -ErrorAction Stop

    # =================================
    # Set NTFS Permissions on Home Folder
    # =================================

    try {
        $acl = Get-Acl $HomeFolderPath
        $acl.SetAccessRuleProtection($true, $false)

        $userRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            "$DomainNetBIOS\$Username",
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

        $acl.SetAccessRule($userRule)
        $acl.AddAccessRule($adminRule)
        $acl.AddAccessRule($systemRule)

        Set-Acl -Path $HomeFolderPath -AclObject $acl
    } catch {
        $msg = "Failed to set NTFS permissions for $Username"
        Write-Warning $msg
        $msg | Out-File $LogFile -Append
    }

    # =================================
    # Add User to Groups
    # =================================

    $UserGroups = $User.Groups -split ','
    foreach ($Group in $UserGroups) {
        $GroupObj = Get-ADGroup -Identity $Group -ErrorAction SilentlyContinue
        if ($GroupObj) {
            try { Add-ADGroupMember -Identity $Group -Members $Username } catch {
                $msg = "Failed to add $Username to group $Group"
                Write-Warning $msg
                $msg | Out-File $LogFile -Append
            }
        } else {
            $msg = "Group $Group does not exist."
            Write-Warning $msg
            $msg | Out-File $LogFile -Append
        }
    }

    # =================================
    # Save results
    # =================================

    $Results += [PSCustomObject]@{
        Username   = $Username
        Password   = $PlainPassword
        HomeFolder = $HomeFolderPath
        Groups     = $User.Groups
        Department = $User.Department
        EmployeeId = $User.EmployeeId
    }

    Write-Host "User $Username created successfully!" -ForegroundColor Green
    "User $Username created successfully." | Out-File $LogFile -Append
}

Write-Host "Department raw: '$($User.Department)'" -ForegroundColor Yellow
Write-Host "Department trimmed: '$Department'" -ForegroundColor Green

# =================================
# Export Credentials to CSV
# =================================

$OutputCsv = "C:\Temp\NewUsers-Credentials.csv"
$Results | Export-Csv -Path $OutputCsv -NoTypeInformation -Force
Write-Host "`nAll users processed. Credentials saved to $OutputCsv" -ForegroundColor Cyan
"==== $(Get-Date) Finished user creation ====" | Out-File $LogFile -Append
