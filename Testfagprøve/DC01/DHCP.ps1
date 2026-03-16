# =================================
# DHCP Server Promotion Script
# =================================

$ScopeName = Read-Host 'Enter the Scope Name'
$SubnetOctet    = 10
$ScopeID = "192.168.$SubnetOctet.0"
$StartRange = "192.168.$SubnetOctet.50"
$EndRange = "192.168.$SubnetOctet.200"
$SubnetMask = "255.255.255.0"
$DefaultGateway = "192.168.$SubnetOctet.1"
$DNSServer = "192.168.$SubnetOctet.1"
#$LeaseDuration = "8.00:00:00"
$DomainName = (Get-CimInstance Win32_ComputerSystem).Domain
$DnsServerIP = "192.168.$SubnetOctet.1" # IP of your Domain Controller

Write-Host "=== Installing DHCP Server Role ==="

Install-WindowsFeature DHCP -IncludeManagementTools

Write-Host "=== Authorizing DHCP Server ==="

# =================================
# Authorize DHCP Server in Active Directory
# =================================

if ((Get-CimInstance Win32_ComputerSystem).PartOfDomain) {
    $IPV4 = Get-NetIPAddress -AddressFamily IPv4 |
        Where-Object {
            $_.IPAddress -notlike "169.*" -and
            $_.IPAddress -ne "127.0.0.1" -and
            $_.Type -eq "Unicast"
       } |
       Select-Object -First 1 -ExpandProperty IPAddress

    if (-not $IPv4) {
        throw "No valid IPv4 address found for DHCP authorization."
    }

    Add-DhcpServerInDC -DnsName $env:COMPUTERNAME -IPAddress $IPv4
    Write-Host " DHCP Server authorized in Active Directory."

}
else {
    Write-Host "Server is NOT domain joined - skipping authorization."
}

Write-Host "=== Creating DHCP Scope ==="

# =================================
# Create DHCP Scope
# =================================

Add-DhcpServerv4Scope `
    -Name $ScopeName `
    -StartRange $StartRange `
    -EndRange $EndRange `
    -SubnetMask $SubnetMask `
    -State Inactive

Write-Host "=== Configuring Scope Option ==="

Set-DhcpServerv4OptionValue -ScopeId $ScopeID -Router $DefaultGateway

Set-DhcpServerv4OptionValue -ScopeId $ScopeID -DnsServer $DNSServer -DnsDomain $DomainName

#Set-DhcpServerv4Scope -ScopeId $ScopeID -LeaseDuration $LeaseDuration

Write-Host "=== Activating DHCP Scope ==="
Set-DhcpServerv4Scope -ScopeId $ScopeID -state Active

#Set-NetIPConfiguration -InterfaceAlias "Ethernet" -DefaultGateway 192.168.20.1

# Assign static IP to the server
#$ServerIP = "192.168.$SubnetOctet.10"
#$Interface = "Ethernet" #change to your adapter name
#New-NetIPAddress -InterfaceAlias $Interface -IPAddress $ServerIP -PrefixLength 24 -DefaultGateway $DefaultGateway

# Set DNS server
$Interface = (Get-NetAdapter | Where-Object {$_.Status -eq "Up"} | Select-Object -First 1 -ExpandProperty Name)
Set-DnsClientServerAddress -InterfaceAlias $Interface -ServerAddresses $DnsServerIP

Write-Host "=== Starting DHCP Service ==="
Start-Service DhcpServer

Write-Host "=== DHCP Server Promotion Complete ==="
