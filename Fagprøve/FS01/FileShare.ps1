# =========================
# CONFIGURATION
# =========================
$Admin = "FileShare-Admin"
$Backup = "Backup-Admin"
$Employee = "Employee"
$Guest = "External"

$Folders = @{
    "C:\Share\Backup$" = @{
        ShareName = "Backup$"
        NTFS = @{
            "$Backup" = "FullControl"
            "Administrator" = "FullControl"
        }
        Share = @{
            "$Backup" = "Full"
            "Administrator" = "Full"
        }
    }
    "C:\Share\Felles" = @{
        ShareName = "Felles"
        NTFS = @{
            "$Admin" = "FullControl"
            "$Employee" = "Modify"
            "$Guest" = "Deny"
        }
        Share = @{
            "$Admin" = "Full"
            "$Employee" = "Change"
            "$Guest" = "NoAccess"
        }
    }
    "C:\Share\Programmer" = @{
        ShareName = "Programmer"
        NTFS = @{
            "$Admin" = "FullControl"
            "$Employee" = "Modify"
            "$Guest" = "Deny"
        }
        Share = @{
            "$Admin" = "Full"
            "$Employee" = "Change"
            "$Guest" = "NoAccess"
        }
    }
    "C:\Share\Home$" = @{
        ShareName = "Home$"
        NTFS = @{
            "$Admin" = "FullControl"
            "$Employee" = "Modify"
            "$Guest" = "Deny"
        }
        Share = @{
            "$Admin" = "Full"
            "$Employee" = "Change"
            "$Guest" = "NoAccess"
        }
        CreatorOwner = $true
    }
}

# =========================
# SCRIPT START
# =========================

foreach ($FolderPath in $Folders.Keys) {
    $config = $Folders[$FolderPath]
    $ShareName = $config.ShareName

    # ==============================
    # Create folder if missing
    # ==============================
    if (-Not (Test-Path $FolderPath)) {
        New-Item -ItemType Directory -Path $FolderPath | Out-Null
        Write-Host "Folder created at $FolderPath"
    } else {
        Write-Host "Folder already exists at $FolderPath"
    }

    # ==============================
    # Create the network share if missing
    # ==============================
    if (-Not (Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue)) {
        New-SmbShare -Name $ShareName -Path $FolderPath -Description "Share $ShareName" -FullAccess "Administrators"
        Write-Host "Share '$ShareName' created"
    } else {
        Write-Host "Share '$ShareName' already exists"
    }

    # ==============================
    # Set NTFS permissions
    # ==============================
    $acl = Get-Acl $FolderPath
    foreach ($group in $config.NTFS.Keys) {
        $perm = $config.NTFS[$group]

        # Check if rule already exists
        $existingRule = $acl.Access | Where-Object {
            $_.IdentityReference -eq $group -and
            $_.FileSystemRights.ToString() -eq $perm -and
            $_.AccessControlType -eq (if ($perm -eq "Deny") {"Deny"} else {"Allow"})
        }

        if (-not $existingRule) {
            if ($perm -eq "Deny") {
                $accessRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                    $group, "FullControl", "ContainerInherit,ObjectInherit", "None", "Deny")
            } else {
                $accessRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                    $group, $perm, "ContainerInherit,ObjectInherit", "None", "Allow")
            }
            $acl.AddAccessRule($accessRule)
            Write-Host "NTFS permission '$perm' applied for $group on $FolderPath"
        } else {
            Write-Host "NTFS permission '$perm' already exists for $group on $FolderPath"
        }
    }

    # Special CREATOR OWNER for Home$
    if ($config.ContainsKey("CreatorOwner") -and $config.CreatorOwner) {
        $creatorOwnerRule = $acl.Access | Where-Object {
            $_.IdentityReference -eq "CREATOR OWNER" -and
            $_.FileSystemRights -eq [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        if (-not $creatorOwnerRule) {
            $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                "CREATOR OWNER", "FullControl", "ContainerInherit,ObjectInherit", "InheritOnly", "Allow")
            $acl.AddAccessRule($rule)
            Write-Host "CREATOR OWNER FullControl applied on subfolders/files for $FolderPath"
        } else {
            Write-Host "CREATOR OWNER rule already exists on $FolderPath"
        }
    }

    Set-Acl $FolderPath $acl

    # ==============================
    # Set Share Permissions
    # ==============================
    $existingAccess = Get-SmbShareAccess -Name $ShareName
    foreach ($group in $config.Share.Keys) {
        $perm = $config.Share[$group]
        # Skip NoAccess (Deny)
        if ($perm -eq "NoAccess") {
            # Remove if it exists
            $rule = $existingAccess | Where-Object { $_.AccountName -eq $group }
            if ($rule) {
                Revoke-SmbShareAccess -Name $ShareName -AccountName $group -Force
                Write-Host "Removed existing share access for $group"
            }
            continue
        }

        # Apply permission if not already set
        $rule = $existingAccess | Where-Object { $_.AccountName -eq $group -and $_.AccessControlType -eq "Allow" -and $_.AccessRight.ToString() -eq $perm }
        if (-not $rule) {
            Grant-SmbShareAccess -Name $ShareName -AccountName $group -AccessRight $perm -Force
            Write-Host "Share permission '$perm' applied for $group on $ShareName"
        } else {
            Write-Host "Share permission '$perm' already exists for $group on $ShareName"
        }
    }

    Write-Host "`n"
}

Write-Host "All folders, shares, and permissions configured successfully!"
