<#
    Create the read/write SMB share used as the rig's data channel.
    Faces BOTH the LAN (other machines drop source / read results) AND the guest
    VM (mapped Z:). Scoped to a dedicated local 'rig' account — do NOT open to
    Everyone/guest. Run elevated.
#>
#Requires -RunAsAdministrator

param(
    [string]$ShareRoot = 'C:\mscad-rig\share',
    [string]$ShareName = 'mscadrig',
    [string]$Account   = 'rig'
)

# folders: source in, results out
New-Item -ItemType Directory -Force -Path "$ShareRoot\repo","$ShareRoot\results" | Out-Null

# dedicated local account (host + guest are standalone -> SMB auth via local acct)
if (-not (Get-LocalUser -Name $Account -ErrorAction SilentlyContinue)) {
    $pw = Read-Host -AsSecureString "Password for local '$Account' account"
    New-LocalUser -Name $Account -Password $pw -PasswordNeverExpires -AccountNeverExpires | Out-Null
    Write-Host "Created local account '$Account'."
}

# share read/write to that account
if (-not (Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name $ShareName -Path $ShareRoot -FullAccess $Account | Out-Null
    Write-Host "Shared $ShareRoot as \\<host>\$ShareName (FullAccess: $Account)."
}

# NTFS full control to match the share ACL
$acl  = Get-Acl $ShareRoot
$rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
    $Account,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
$acl.SetAccessRule($rule); Set-Acl $ShareRoot $acl

# SMB through the firewall; make sure the LAN profile is Private (Public blocks sharing)
Enable-NetFirewallRule -DisplayGroup 'File and Printer Sharing'
Write-Host "`nLAN reachability check — set any 'Public' NIC to Private:"
Get-NetConnectionProfile | Select-Object InterfaceAlias, NetworkCategory | Format-Table
Write-Host "Fix with: Set-NetConnectionProfile -InterfaceAlias '<alias>' -NetworkCategory Private"
Write-Host "`nHost LAN IP(s) to mount from another machine:"
Get-NetIPAddress -AddressFamily IPv4 |
    Where-Object { $_.InterfaceAlias -notlike '*Loopback*' } |
    Select-Object InterfaceAlias, IPAddress | Format-Table
