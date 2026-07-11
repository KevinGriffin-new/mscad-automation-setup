<#
    Host-side controller for ONE gate run against the MSCAD appliance:
      revert to clean MSCAD -> launch watchdog + gate in the guest -> collect result.

    The agent (this or any LAN machine) has already written the source under the
    share's repo\ folder, which the guest sees as Z:\repo. Results land in
    Z:\results (= C:\mscad-rig\share\results on the host).

    Control channel = PowerShell Direct (Invoke-Command -VMName, no network).
    This is a SKELETON: fill in the gate module path once the value-level gate
    lands in mscad-mcp (extends bench_cogo_route_a.py with per-vertex coord
    checks). Run elevated on the host.

    Usage:
      $cred = Get-Credential            # guest local admin
      .\run-loop.ps1 -VMName rig-mscad -Cred $cred -Gate 'route_a'
#>
#Requires -RunAsAdministrator

param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][pscredential]$Cred,
    [string]$Gate = 'route_a',
    [string]$Venv = 'C:\rig\.venv\Scripts\python.exe',
    [string]$RepoInGuest = 'Z:\repo\mscad-mcp',
    [string]$ResultsHost = 'C:\mscad-rig\share\results',
    [string]$Baseline = 'ready-baseline'
)

$ErrorActionPreference = 'Stop'

# 1) Revert to the clean, MSCAD-already-running baseline (instant).
Restore-VMSnapshot -VMName $VMName -Name $Baseline -Confirm:$false
Start-Sleep -Seconds 3   # let the resumed VM settle

# 2) One durable session for both watchdog + gate.
$s = New-PSSession -VMName $VMName -Credential $Cred

try {
    # 2a) Launch the modal watchdog in the background (safety net).
    Invoke-Command -Session $s -ScriptBlock {
        param($venv)
        Start-Process $venv -ArgumentList `
            'Z:\repo\mscad-automation-setup\watchdog\modal_watchdog.py','--log','Z:\results\watchdog.log' `
            -WindowStyle Hidden
    } -ArgumentList $Venv

    # 2b) Run the value-level gate; it writes Z:\results\<gate>.jsonl and exits nonzero on fail.
    $exit = Invoke-Command -Session $s -ScriptBlock {
        param($venv, $repo, $gate)
        & $venv (Join-Path $repo "tools_recon\bench_$gate.py")   # TODO: value-level gate
        $LASTEXITCODE
    } -ArgumentList $Venv, $RepoInGuest, $Gate

    # 3) Read the result off the share (host-local path).
    $jsonl = Join-Path $ResultsHost "$Gate.jsonl"
    if (Test-Path $jsonl) {
        Write-Host "=== $Gate result ==="
        Get-Content $jsonl -Tail 1
    }
    Write-Host "gate exit code: $exit"
    exit $exit
}
finally {
    # stop the watchdog and close the session; next run reverts anyway.
    Invoke-Command -Session $s -ScriptBlock {
        Get-Process python -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -match 'modal_watchdog' } |
            Stop-Process -Force -ErrorAction SilentlyContinue
    }
    Remove-PSSession $s
}
