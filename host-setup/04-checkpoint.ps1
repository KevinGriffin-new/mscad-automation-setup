<#
    Checkpoint helpers. Capture 'ready-baseline' ONCE with MSCAD running at the
    Start Page and the share mapped (Z:) in the guest — that captured RUNNING
    state is what makes reverts instant (no MSCAD relaunch, no health-poll).

    IMPORTANT: use STANDARD checkpoints (saves running memory), NOT Production
    (disk-only -> would cold-boot MSCAD each revert). And never checkpoint while
    a modal is up, or every revert inherits the stuck dialog.

    Usage:
      .\04-checkpoint.ps1 -VMName rig-mscad -Action set     # capture ready-baseline
      .\04-checkpoint.ps1 -VMName rig-mscad -Action revert  # back to clean MSCAD
#>
#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory)][string]$VMName,
    [ValidateSet('set','revert','list')][string]$Action = 'list',
    [string]$Name = 'ready-baseline'
)

# ensure Standard checkpoints for instant-ready reverts
Set-VM -Name $VMName -CheckpointType Standard

switch ($Action) {
    'set' {
        Get-VMSnapshot -VMName $VMName -Name $Name -ErrorAction SilentlyContinue |
            Remove-VMSnapshot -Confirm:$false
        Checkpoint-VM -Name $VMName -SnapshotName $Name
        Write-Host "Captured checkpoint '$Name' for $VMName."
    }
    'revert' {
        Restore-VMSnapshot -VMName $VMName -Name $Name -Confirm:$false
        Write-Host "Reverted $VMName to '$Name'."
    }
    'list' {
        Get-VMSnapshot -VMName $VMName | Select-Object Name, SnapshotType, CreationTime
    }
}
