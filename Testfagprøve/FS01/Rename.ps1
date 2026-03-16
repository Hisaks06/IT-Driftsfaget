#$Mac = (Get-NetAdapter | Where-Object {$_.Name -like "*Ethernet*" }).MacAddress
#$MacSuffix = $Mac.Replace(":", "")[-4..-1] -join ""
#$NewName = "FS01" + $MacSuffix
#$SerialNumber = (Get-WmiObject -class win32_bios).SerialNumber

#$NewName = (Read-Host "Enter new computer name").Trim()

# =================================
# Rename Computer and Restart
# =================================

$NewName = "FS01"

Write-Host "Renaming computer to $NewName and restarting..." -ForegroundColor Green

Rename-Computer -NewName $NewName -Restart -Force