# mscad-automation-setup

Infrastructure to run the **MicroSurvey CAD 2024 MCP test rig** as a
self-resetting, non-wedging, headless appliance — so the `mscad-mcp` server and
its gates can be iterated on without babysitting MSCAD restarts, modal wedges,
or accumulated document pollution.

This repo is the **rig plumbing**. The MCP server and its value-level gates live
in the separate `mscad-mcp` repo; this repo stands up the environment that runs
them.

## Why this exists

Driving licensed MSCAD by hand (or by ad-hoc scripts) is slow and fragile:
reaching a clean state means killing/relaunching `Icad.exe` (~60s + a health
poll), COM `doc.Close()` can't close documents (raises E_FAIL through the
bridge), and stray modals ("save to another name", Point Protection, CODEBASE
errors, duplicate General Config) wedge the app mid-run. On a shared desktop,
unrelated apps' dialogs even pollute dialog enumeration.

The fix is a **Hyper-V appliance with an instant-revert snapshot** plus a
**modal watchdog**, driven from a host controller over a LAN/host share.

## Architecture

```
  agent (any LAN machine)
        │  writes source → \\host\mscadrig\repo ,  reads \\host\mscadrig\results
        ▼
  HOST (Windows 11 Pro, Hyper-V)
    ├─ SMB share  C:\mscad-rig\share  ↔  \\host\mscadrig  (LAN + guest)
    ├─ controller (PowerShell): Restore-VMCheckpoint → run gate in guest → collect
    └─ GUEST VM (Win11) ── mapped Z: = the share
         ├─ CloudPaging → MicroSurvey CAD 2024 (Icad.exe at Start Page)
         ├─ mscad-mcp (source on Z:\repo, local .venv), runs the value-level gate
         └─ modal_watchdog.py (auto-clears wedge modals alongside the gate)
    checkpoint `ready-baseline` = MSCAD up at Start Page, share mapped
```

**Control channel:** PowerShell Direct (`Invoke-Command -VMName`, no network
needed). **Data channel:** the SMB share (fluid source-in / results-out).

## The loop

1. Agent writes current `mscad-mcp` source to `\\host\mscadrig\repo`.
2. Controller: `Restore-VMCheckpoint ready-baseline` (instant clean MSCAD).
3. Controller: launch `modal_watchdog.py` + the value-level gate in the guest.
4. Gate reads `Z:\repo`, drives MSCAD, writes `Z:\results\run.jsonl`.
5. Agent reads results off the share. Repeat.

## Go / no-go (do this first)

The whole rig is gated on one test: **does CloudPaging + MSCAD provision and the
pythonnet bridge attach inside the VM?** Provision the guest (see
`guest-setup/PROVISIONING.md`), then run `mscad-mcp/tools_recon/mscad_health.py`.
`{"verdict":"ready","com_alive":true}` = green, build the rig. Red on
`com_alive` = the bridge can't reach CloudPaging's Icad.exe in the VM → fall
back to bare-metal + a reset script; everything else here still applies.

## Layout

- `host-setup/`   — one-time host PowerShell: enable Hyper-V, SMB share,
  internal switch, checkpoint helpers.
- `guest-setup/`  — `PROVISIONING.md`: in-VM build sheet → `ready-baseline`.
- `controller/`   — the host-side run loop (revert → run gate → collect).
- `watchdog/`     — `modal_watchdog.py`: clears known wedge modals by control id.

## Status (2026-07-10)

Design + host-setup scripts + provisioning checklist + modal watchdog: drafted.
Controller: skeleton. Blocked on the **go/no-go** (CloudPaging-in-VM). The
value-level gate itself lives in `mscad-mcp` (extends `bench_cogo_route_a.py`
with per-vertex coordinate checks — the count-only gate went green on wrong
geometry, see that repo's handoff).

Machine placement and the self-improvement taxonomy motivating this rig are in
the operator's memory notes (`infra_machine_map`, `selfimprovement_taxonomy`).
