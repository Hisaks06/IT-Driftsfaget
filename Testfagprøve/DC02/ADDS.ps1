# =================================
# Install Active Directory Domain Services and Promote to Domain Controller
# =================================

Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools

$DomainName = (Get-CimInstance Win32_ComputerSystem).Domain
#$DomainNetBIOS = $DomainName.NetBIOSName
#$DomainDN = $DomainName.DistinguishedName
$SafeModePassword = Read-Host "Enter DSRM password" -AsSecureString

Import-Module ADDSDeployment

Install-ADDSDomainController `
-DomainName "$DomainName" `
-DatabasePath "C:\Windows\NTDS" `
-LogPath "C:\Windows\NTDS" `
-SysvolPath "C:\Windows\SYSVOL" `
-InstallDns:$true `
-Credential (Get-Credential) `
-NoGlobalCatalog:$false `
-SafeModeAdministratorPassword $SafeModePassword `
-Verbose `
-Force:$true