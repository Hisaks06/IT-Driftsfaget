# =================================
# Script to join a computer to a domain
# =================================

$HostName = $env:COMPUTERNAME
Write-Host "Current computer name is $HostName" -ForegroundColor Green

$Domain = (Read-Host "Enter domain name").Trim()
$DomainDN = (($Domain -split "\.") | ForEach-Object { "DC=$_"}) -join "," 
$DomainNetBIOS = ($Domain -split "\.")[0].ToUpper() 
$OU = "OU=Klienter,OU=Windows,OU=Maskiner,OU=$DomainNetBIOS,$DomainDN"

$username = "$Domain\administrator"
$password = Read-Host "Enter password for $username" -AsSecureString
$cred = New-Object System.Management.Automation.PSCredential ($username, $password)

Add-Computer `
    -ComputerName "$HostName" `
    -DomainName "$Domain" `
    -Credential $cred `
    -OUPath "$OU" `
    -Restart
