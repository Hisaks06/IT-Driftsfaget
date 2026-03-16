# ==========================
# DC + Router Setup Script
# ==========================

# =================================
# 1. Rename Computer
# =================================

$CurrentHostname = $env:COMPUTERNAME
$NewHostname = Read-Host "Enter the new hostname"

if ($CurrentHostname -ne $NewHostname) {
    Write-Host "Renaming computer from '$CurrentHostname' to '$NewHostname'..."
    Rename-Computer -NewName $NewHostname -Force
    Write-Host "Computer renamed. A reboot is required to apply the new hostname."
} else {
    Write-Host "Hostname is already '$NewHostname'. Skipping rename."
}

# =================================
# 2. Configure Static IPv4
# =================================

#$Interface = (Get-NetAdapter | Where-Object {$_.Status -eq "Up"}).Name
$Interface = "Ethernet"
$SubnetOctet = 10
$IP = "192.168.$SubnetOctet.1"
$Mask = 24
$Gateway = "192.168.$SubnetOctet.1"
$DNS = "192.168.$SubnetOctet.1"

# Check if IP already exists on interface
$ExistingIP = Get-NetIPAddress -InterfaceAlias $Interface -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -eq $IP }

if (-not $ExistingIP) {
    Write-Host "Assigning static IP $IP/$Mask with gateway $Gateway..."
    # Remove existing IPv4 addresses first (optional, avoids conflicts)
    Get-NetIPAddress -InterfaceAlias $Interface -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue

    # Assign IP and default gateway in one step (idempotent)
    New-NetIPAddress -InterfaceAlias $Interface `
                     -IPAddress $IP `
                     -PrefixLength $Mask `
                     -DefaultGateway $Gateway
} else {
    Write-Host "IP $IP already assigned to $Interface. Skipping."
}

# =================================
# 3. Set DNS Server
# =================================

$CurrentDNS = (Get-DnsClientServerAddress -InterfaceAlias $Interface -AddressFamily IPv4).ServerAddresses
if ($CurrentDNS -ne $DNS) {
    Write-Host "Setting DNS server to $DNS..."
    Set-DnsClientServerAddress -InterfaceAlias $Interface -ServerAddresses $DNS
} else {
    Write-Host "DNS server is already set to $DNS. Skipping."
}

# =================================
# 4. Disable IPv6
# =================================

$Adapters = Get-NetAdapter | Where-Object { $_.Status -eq "Up" }
foreach ($adapter in $Adapters) {
    $binding = Get-NetAdapterBinding -Name $adapter.Name -ComponentID ms_tcpip6
    if ($binding.Enabled) {
        Write-Host "Disabling IPv6 on adapter $($adapter.Name)..."
        Disable-NetAdapterBinding -Name $adapter.Name -ComponentID ms_tcpip6
    } else {
        Write-Host "IPv6 already disabled on adapter $($adapter.Name). Skipping."
    }
}

Write-Host "✅ Network configuration complete. Reboot recommended if hostname was changed."

restart-computer