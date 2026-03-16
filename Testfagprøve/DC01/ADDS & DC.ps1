# =================================
# Install Active Directory Domain Services and Promote to Domain Controller
# =================================

Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools

$DomainName = (Read-Host 'Enter the domain name (e.g. company.no)').Trim()
$DomainNetBIOS = ($DomainName -split '\.')[0].ToUpper()

Import-Module ADDSDeployment

Install-ADDSForest `
-DomainName "$DomainName" `
-DomainNetbiosName "$DomainNetBIOS" `
-DomainMode "WinThreshold" `
-ForestMode "Winthreshold" `
-DatabasePath "C:\Windows\NTDS" `
-LogPath "C:\Windows\NTDS" `
-SysvolPath "C:\Windows\SYSVOL" `
-InstallDns:$true `
-CreateDnsDelegation:$false `
-NoRebootOnCompletion:$false `
-Force:$true