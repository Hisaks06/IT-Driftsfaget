Import-Module ActiveDirectory

# =============================
# Domain information
# =============================
$DomainFQDN    = (Get-CimInstance Win32_ComputerSystem).Domain
$DomainDN      = (($DomainFQDN -split '\.') | ForEach-Object { "DC=$_" }) -join ','
$DomainNetBIOS = (Get-ADDomain).NetBIOSName

$OUPath = "OU=UserGroups,OU=Grupper,OU=$DomainNetBIOS,$DomainDN"

# =================================
# variables for new group
# =================================

$GroupName = Read-Host "Enter group name"
#$Description = "Group for IT department employees"
$GroupScope = "Global"
$GroupCategory = "Security"

# =================================
# Check if group already exists
# =================================

$ExistingGroup = Get-ADGroup -Filter "Name -eq '$GroupName'" -ErrorAction SilentlyContinue

if ($ExistingGroup) {
    Write-Host "Group '$GroupName' already exists in Active Directory." -ForegroundColor Yellow
} else {
    New-ADGroup -Name $GroupName `
                -Path $OUPath `
                -GroupScope $GroupScope `
                -GroupCategory $GroupCategory 
    Write-Host "Group '$GroupName' created successfully!" -ForegroundColor Green
}
