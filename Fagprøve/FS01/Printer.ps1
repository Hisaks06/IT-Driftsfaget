# ==============================
# Variables
# ==============================

$DomainFQDN    = (Get-CimInstance Win32_ComputerSystem).Domain
$DomainNetBIOS = ($DomainFQDN -split "\.")[0].ToUpper() 
#$DomainDN = $Domain.DistinguishedName

$PrinterName   = "${DomainNetBIOS}_Virtual_Printer"
$ShareName     = "${DomainNetBIOS}Printer"
$DriverName    = "Generic / Text Only"
$PortName      = "VirtualPrinterPort"

# ==============================
# Install Print Server Role
# ==============================
Write-Host "Installing Print Server feature..." -ForegroundColor Cyan
$printServer = Get-WindowsFeature Print-Server
if (-not $printServer.Installed) {
    Install-WindowsFeature Print-Server -IncludeManagementTools
    Write-Host "Print Server feature installed." -ForegroundColor Green
} else {
    Write-Host "Print Server feature already installed." -ForegroundColor Yellow
}

# ==============================
# Ensure Print Spooler Service
# ==============================
Write-Host "Ensuring Print Spooler is running..." -ForegroundColor Cyan
$spooler = Get-Service Spooler
if ($spooler.StartType -ne "Automatic") {
    Set-Service Spooler -StartupType Automatic
}
if ($spooler.Status -ne "Running") {
    Start-Service Spooler
}
Write-Host "Print Spooler is running and set to Automatic." -ForegroundColor Green

# ==============================
# Install Printer Driver
# ==============================
Write-Host "Checking printer driver..." -ForegroundColor Cyan
if (-not (Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue)) {
    Add-PrinterDriver -Name $DriverName
    Write-Host "Printer driver installed." -ForegroundColor Green
} else {
    Write-Host "Printer driver already exists." -ForegroundColor Yellow
}

# ==============================
# Create Printer Port
# ==============================
Write-Host "Checking printer port..." -ForegroundColor Cyan
if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
    Add-PrinterPort -Name $PortName
    Write-Host "Printer port created." -ForegroundColor Green
} else {
    Write-Host "Printer port already exists." -ForegroundColor Yellow
}

# ==============================
# Create and Share Printer 
# ==============================
Write-Host "Checking printer..." -ForegroundColor Cyan
if (-not (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue)) {
    Add-Printer `
        -Name $PrinterName `
        -DriverName $DriverName `
        -PortName $PortName `
        -Shared `
        -ShareName $ShareName `
        -Published:$false
    Write-Host "Virtual printer created and shared successfully!" -ForegroundColor Green
} else {
    Write-Host "Printer already exists." -ForegroundColor Yellow
}
