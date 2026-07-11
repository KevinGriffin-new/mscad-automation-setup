# Guest VM provisioning → `ready-baseline`

Build sheet for the Win11 guest that runs MicroSurvey CAD 2024. Two steps are
operator-side (licensing + the local-only repo); the rest is mechanical.

## A. First-boot hygiene
Fresh Win11 → the OneDrive / "finish setting up your device" nags apply. Disable
them (elevated PowerShell), then note the guest's **local admin user + password**
(the host uses these for PowerShell Direct):

```powershell
New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' -Force | Out-Null
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive' -Name 'DisableFileSyncNGSC' -Type DWord -Value 1
Get-Process OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force
New-Item -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' -Force | Out-Null
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' -Name 'ScoobeSystemSettingEnabled' -Type DWord -Value 0
```

## B. Prerequisites (in the guest)
1. **Python 3.11 or 3.12** — `winget install Python.Python.3.12` (pythonnet 3.x is happy on these).
2. **CloudPaging Player + provision MicroSurvey CAD 2024** — *operator's normal
   activation flow*. This is the go/no-go pivot and the one seat it costs.
   Confirm `C:\Program Files\MicroSurvey\MSCAD2024\Icad.exe` launches to the
   Start Page.
3. **Map the share as `Z:`** (see `host-setup/03-internal-switch.ps1` for the
   static-IP path). Map it PERSISTENTLY and BEFORE the checkpoint:
   ```powershell
   net use Z: \\192.168.170.1\mscadrig /user:<HOSTNAME>\rig <password> /persistent:yes
   ```
   `mscad-mcp` source lives on `Z:\repo` (edited from the host/LAN); results go
   to `Z:\results`.
4. **Recreate the venv LOCALLY** (venvs are flaky on SMB — keep it on C:, only
   source+data on Z:):
   ```powershell
   py -3.12 -m venv C:\rig\.venv
   C:\rig\.venv\Scripts\python -m pip install pythonnet pywin32 "mcp[cli]"
   ```

## C. THE go / no-go — MSCAD at Start Page:
```powershell
C:\rig\.venv\Scripts\python Z:\repo\mscad-mcp\tools_recon\mscad_health.py
```
`{"verdict":"ready","com_alive":true,"version":"24.0.1.6547"}` = **GREEN**, the
rig is buildable. Red on `com_alive` → the pythonnet `ConnectToComHost` bridge
isn't reaching CloudPaging's Icad.exe in the VM (usual suspects: the SDK DLLs
`IcadDotnetSdk.dll` / `IcadAuto.interop.dll` not found, or a CloudPaging
COM-visibility quirk in the VM). Capture the exact error before falling back to
bare metal.

## D. Capture the baseline (from the HOST)
With MSCAD at the Start Page and `Z:` mapped:
```powershell
.\host-setup\04-checkpoint.ps1 -VMName <vmname> -Action set
```
That Standard checkpoint — MSCAD *already running*, share mapped — is the
instant clean state every run reverts to.

## E. Prove the host can drive it (from the HOST)
```powershell
Invoke-Command -VMName <vmname> -Credential (Get-Credential) -ScriptBlock {
  & 'C:\rig\.venv\Scripts\python.exe' 'Z:\repo\mscad-mcp\tools_recon\mscad_health.py'
}
```
`ready` from the host side = the controller design works. You're at C-green.
