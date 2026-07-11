<#
    OPTIONAL but recommended for a permanent rig: a static Internal switch for
    the host<->guest link, so the share IP never drifts across host reboots
    (the Default Switch IP does, which would silently break the guest's mapped
    drive and every automated run).

    After running this: attach the VM's network adapter to 'rig-internal', give
    the guest a static IP 192.168.170.10/24, and map \\192.168.170.1\mscadrig.
    Keep the Default Switch attached too if the guest needs internet (CloudPaging
    license checks). Run elevated.
#>
#Requires -RunAsAdministrator

param(
    [string]$SwitchName = 'rig-internal',
    [string]$HostIp     = '192.168.170.1',
    [int]$Prefix        = 24
)

if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    New-VMSwitch -Name $SwitchName -SwitchType Internal | Out-Null
    Write-Host "Created internal switch '$SwitchName'."
}

$alias = "vEthernet ($SwitchName)"
if (-not (Get-NetIPAddress -InterfaceAlias $alias -IPAddress $HostIp -ErrorAction SilentlyContinue)) {
    New-NetIPAddress -InterfaceAlias $alias -IPAddress $HostIp -PrefixLength $Prefix | Out-Null
    Write-Host "Assigned host $HostIp/$Prefix on '$alias'."
}

Write-Host "`nNext: in the VM's settings add a Network Adapter on '$SwitchName',"
Write-Host "then in the GUEST:"
Write-Host "  New-NetIPAddress -InterfaceAlias 'Ethernet' -IPAddress 192.168.170.10 -PrefixLength $Prefix"
Write-Host "  net use Z: \\$HostIp\mscadrig /user:<HOSTNAME>\rig <password> /persistent:yes"
