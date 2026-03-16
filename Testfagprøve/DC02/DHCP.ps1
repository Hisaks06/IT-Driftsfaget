Install-WindowsFeature DHCP -IncludeManagementTools

# Get IPv4
$IPv4 = Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object {
        $_.IPAddress -notlike "169.*" -and
        $_.IPAddress -ne "127.0.0.1" -and
        $_.Type -eq "Unicast"
    } |
    Select-Object -First 1 -ExpandProperty IPAddress

Add-DhcpServerInDC -DnsName $env:COMPUTERNAME -IPAddress $IPv4

Start-Service DhcpServer

#Get-DhcpServerInDC