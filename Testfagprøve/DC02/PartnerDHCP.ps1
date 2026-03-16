$SubnetOctet    = 20
$PartnerServer = "192.168.$SubnetOctet.10"
$ScopeID = "192.168.$SubnetOctet.0"
$FailoverName = "DHCP-FO-$SubnetOctet"
$SharedSecret = Read-Host "Shared Secret Password:"

Add-DhcpServerv4Failover `
    -Name $FailoverName `
    -PartnerServer $PartnerServer `
    -ScopeId $ScopeID `
    -MaxClientLeadTime 01:00:00 `
    -SharedSecret $SharedSecret `
    -AutoStateTransition $true `
    -StateSwitchInterval 01:00:00