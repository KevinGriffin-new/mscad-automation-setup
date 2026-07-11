<#
    Enable Hyper-V on the host. Requires Windows 10/11 Pro/Enterprise/Education.
    REBOOTS the machine — if you are RDP'd in, the session drops and reconnects.
    Run elevated.
#>
#Requires -RunAsAdministrator

$feat = Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V
if ($feat.State -eq 'Enabled') {
    Write-Host "Hyper-V already enabled. Launch Hyper-V Manager with: virtmgmt.msc"
    return
}

Write-Host "Enabling Hyper-V (this will require a reboot)..."
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All
Write-Host "Done. Reboot, then create the guest via Hyper-V Manager -> Quick Create"
Write-Host "-> 'Windows 11 dev environment' (pre-licensed ~90 days)."
