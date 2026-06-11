
Import-Module ActiveDirectory -ErrorAction Stop

#=============================
# Load Logging
#=============================
$CommonPath = Join-Path $PSScriptRoot "..\Common\Logging.ps1"
$CommonPath = (Resolve-Path $CommonPath).Path
#$CommonPath = "C:\Projects\Common\Logging.ps1"

if (-not (Test-Path $CommonPath)) {
    throw "Logging.ps1 not found at $CommonPath"
}

. $CommonPath
Write-Log "OU creation script started"

# ===============================
# Domain info
# ===============================
$Domain = Get-ADDomain
$DomainNetBIOS = $Domain.NetBIOSName
$DomainDN = $Domain.DistinguishedName

# ===============================
# Function: Create OU if it doesn't exist
# ===============================
function New-OUIfNotExists {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Path
    )

    try {
        if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $Path -ErrorAction SilentlyContinue)) {
            New-ADOrganizationalUnit `
                -Name $Name `
                -Path $Path `
                -ProtectedFromAccidentalDeletion $true

            Write-Log "Created OU: $Name under $Path"
        }
        else {
            Write-Log "OU already exists: $Name under $Path" "WARN"
        }
    }
    catch {
        Write-Log "Failed to create OU '$Name' under '$Path': $_" "ERROR"
        throw
    }
}

# ===============================
# Ensure DomainNetBIOS root OU
# ===============================
New-OUIfNotExists -Name $DomainNetBIOS -Path $DomainDN
$RootPath = "OU=$DomainNetBIOS,$DomainDN"

# ===============================
# 1. Core OUs (Users / Groups / Devices)
# ===============================
$CoreOUs = @("Brukere", "Grupper", "Maskiner")

foreach ($ou in $CoreOUs) {
    New-OUIfNotExists -Name $ou -Path $RootPath
}

# ===============================
# 2. Devices → OS → Roles
# ===============================
$OSes = @("Windows")
$DeviceRoles = @("Klienter", "Server")

$DevicesPath = "OU=Maskiner,$RootPath"

foreach ($os in $OSes) {
    New-OUIfNotExists -Name $os -Path $DevicesPath

    $OSPath = "OU=$os,$DevicesPath"
    foreach ($role in $DeviceRoles) {
        New-OUIfNotExists -Name $role -Path $OSPath
    }
}

# ===============================
# 3. Users structure
# ===============================
$UserSubOUs = @("Admin", "Employee", "Guest", "HR", "IT")

foreach ($userOU in $UserSubOUs) {
    New-OUIfNotExists -Name $userOU -Path "OU=Brukere,$RootPath"
}

# ===============================
# 4. Groups structure
# ===============================
$GroupSubOUs = @("UserGroups", "ComputerGroups")

foreach ($groupOU in $GroupSubOUs) {
    New-OUIfNotExists -Name $groupOU -Path "OU=Grupper,$RootPath"
}

# ===============================
# 5. Redirect default containers
# ===============================
if (Get-Command redircmp -ErrorAction SilentlyContinue) {
    redircmp "OU=Klienter,OU=Windows,OU=Maskiner,$RootPath"
    Write-Log "Default computer container redirected"
}
else {
    Write-Log "redircmp not found. Skipping computer redirect." "WARN"
}

if (Get-Command redirusr -ErrorAction SilentlyContinue) {
    redirusr "OU=Brukere,$RootPath"
    Write-Log "Default user container redirected"
}
else {
    Write-Log "redirusr not found. Skipping user redirect." "WARN"
}

Write-Log "OU creation script completed successfully"
