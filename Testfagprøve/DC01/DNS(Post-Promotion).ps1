# ================================
# DNS SETUP SCRIPT FOR DC
# ================================

$DomainName     = (Get-CimInstance Win32_ComputerSystem).Domain
$DCName         = $env:COMPUTERNAME
$SubnetOctet    = 10
$DCIP           = "192.168.$SubnetOctet.1"

$Forwarders     = @("1.1.1.1","8.8.8.8")
$ReverseNetwork = "192.168.$SubnetOctet.0/24"

Write-Host "=== DNS setup starting for $DomainName === with $DCIP" -ForegroundColor Cyan

# =================================
# 1. Verify required AD zones exist
# =================================
$RequiredZones = @(
    $DomainName,
    "_msdcs.$DomainName"
)

foreach ($Zone in $RequiredZones) {
    if (-not (Get-DnsServerZone -Name $Zone -ErrorAction SilentlyContinue)) {
        Write-Error "Required AD DNS zone missing: $Zone"
        exit 1
    }
}

Write-Host "AD DNS zones verified"

# =================================
# 2. Configure DNS forwards
# =================================
$ExistingForwarders = (Get-DnsServerForwarder).IPAddress.IPAddressToString
foreach ($Forwarder in $Forwarders) {
    if ($ExistingForwarders -notcontains $Forwarder) {
        Add-DnsServerForwarder -IPAddress $Forwarder
        Write-Host "Added forwarder $Forwarder"
    }
}

# =================================
# 3. Create reverse lookup zone if missing
# =================================

$ReverseZone = ((($ReverseNetwork -split '/')[0] -split '\.')[2.0] -join '.') + ".in-addr.arpa"

if (-not (Get-DnsServerZone -Name $ReverseZone -ErrorAction SilentlyContinue)) {
    Add-DnsServerPrimaryZone `
        -NetworkId $ReverseNetwork `
        -ReplicationScope Domain
    Write-Host "Reverse zone created"
} else {
    Write-Host "Reverse zone already exists"
}

# =================================
# 4. Add non-DC A records (optional)
# =================================

function Ensure-Arecord {
    param ($Name, $IP)

    if (-not (Get-DnsServerResourceRecord -ZoneName $DomainName -Name $Name -RRType "A" -ErrorAction SilentlyContinue)) {
        Add-DnsServerResourceRecordA `
            -ZoneName $DomainName `
            -Name $Name `
            -IPv4Address $IP `
            -CreatePtr
        Write-Host "Created A/PTR record: $Name"
    }
}

# =================================
# 5. DNS Health Check
# =================================
Write-Host "`n=== DNS Health Checks ===" -ForegroundColor Cyan

Resolve-DnsName "$DCName.$DomainName"
Resolve-DnsName "_ldap._tcp.dc._msdcs.$DomainName"
Resolve-DnsName "_kerberos._tcp.$DomainName"

Write-Host "`n=== DNS setup completed successfully ===" -ForegroundColor Green
