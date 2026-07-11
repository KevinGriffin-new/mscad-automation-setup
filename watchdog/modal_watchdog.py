"""Modal watchdog for MicroSurvey CAD — a safety net that keeps the app from
wedging on stray modals during automated runs.

Standalone (pywin32 only). Polls top-level #32770 dialogs OWNED BY Icad.exe and
clears the known wedge-makers by control id; everything else it only LOGS (so it
never blindly clicks an unexpected dialog). Scoping to the MSCAD pid is
deliberate — on a shared desktop, unrelated apps' dialogs (PuTTY, Notepad++,
installers) show up in a global dialog enumeration and must not be touched.

Point Protection is NOT auto-handled by default: during a COGO run the gate owns
that decision (which of OverWrite/Average/Unused/New Point). Pass
--pp-policy overwrite only if you want the watchdog to handle it as a fallback.

Usage:
  python modal_watchdog.py                 # log-only for unknowns, clear wedge modals
  python modal_watchdog.py --dismiss-errors --log Z:/results/watchdog.log
  python modal_watchdog.py --pp-policy overwrite   # also click Point Protection OverWrite
"""
from __future__ import annotations

import argparse
import time

import win32con
import win32gui
import win32process

DIALOG_CLASS = "#32770"

# Point Protection buttons (raised when a COGO solve-point number already exists)
PP_BUTTONS = {"overwrite": 9027, "average": 9028, "unused": 9035, "new": 9029}


def _mscad_pid() -> int | None:
    """PID of MicroSurvey CAD, found via its main window title."""
    hit = []

    def cb(hwnd, _):
        if win32gui.IsWindowVisible(hwnd):
            t = win32gui.GetWindowText(hwnd)
            if "MicroSurvey CAD" in t:
                _, pid = win32process.GetWindowThreadProcessId(hwnd)
                hit.append(pid)
        return True

    win32gui.EnumWindows(cb, None)
    return hit[0] if hit else None


def _dialogs_for_pid(pid: int):
    """(hwnd, title) for visible #32770 dialogs owned by pid."""
    out = []

    def cb(hwnd, _):
        if (win32gui.IsWindowVisible(hwnd)
                and win32gui.GetClassName(hwnd) == DIALOG_CLASS):
            _, wpid = win32process.GetWindowThreadProcessId(hwnd)
            if wpid == pid:
                out.append((hwnd, win32gui.GetWindowText(hwnd)))
        return True

    win32gui.EnumWindows(cb, None)
    return out


def _controls(dlg):
    rows = []

    def cb(child, _):
        rows.append((
            win32gui.GetClassName(child),
            win32gui.GetDlgCtrlID(child),
            win32gui.GetWindowText(child),
        ))
        return True

    win32gui.EnumChildWindows(dlg, cb, None)
    return rows


def _child_by_id(dlg, ctrl_id):
    hit = []

    def cb(child, _):
        if win32gui.GetDlgCtrlID(child) == ctrl_id:
            hit.append(child)
        return True

    win32gui.EnumChildWindows(dlg, cb, None)
    return hit[0] if hit else None


def _click(dlg, ctrl_id, timeout_ms=4000):
    h = _child_by_id(dlg, ctrl_id)
    if not h:
        return False
    try:
        win32gui.SendMessageTimeout(
            h, win32con.BM_CLICK, 0, 0, win32con.SMTO_ABORTIFHUNG, timeout_ms)
    except Exception:
        pass  # handler may pump a modal loop; the click still lands
    return True


def _decide(title, ctrl_texts, args):
    """Return (action_label, ctrl_id_to_click) or (log_label, None)."""
    blob = " ".join(t for t in ctrl_texts if t)
    t = (title or "").strip()

    if "save the drawing to another name" in blob:
        return "save-name-warning -> OK", 2            # known wedge-maker
    if "CODEBASE" in t.upper() or "CODEBASE" in blob.upper():
        return "codebase-error -> dismiss", 2

    # Point Protection — gate-owned by default
    if any("OverWrite" in x for x in ctrl_texts):
        if args.pp_policy:
            return f"point-protection -> {args.pp_policy}", PP_BUTTONS[args.pp_policy]
        return "point-protection (LEFT for gate)", None

    # Generic single-OK MicroSurvey message
    if t == "MicroSurvey" and args.dismiss_errors:
        return "microsurvey-message -> dismiss", 2

    return f"UNHANDLED modal '{t}'", None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--interval", type=float, default=0.5)
    ap.add_argument("--dismiss-errors", action="store_true",
                    help="also dismiss generic single-OK 'MicroSurvey' messages")
    ap.add_argument("--pp-policy", choices=list(PP_BUTTONS),
                    help="fallback Point Protection choice (default: leave for the gate)")
    ap.add_argument("--log", help="append events to this file (e.g. Z:\\results\\watchdog.log)")
    args = ap.parse_args()

    def emit(msg):
        line = f"{time.strftime('%H:%M:%S')} {msg}"
        print(line, flush=True)
        if args.log:
            try:
                with open(args.log, "a", encoding="utf-8") as f:
                    f.write(line + "\n")
            except Exception:
                pass

    emit("modal_watchdog started")
    seen = {}
    while True:
        pid = _mscad_pid()
        if pid:
            for hwnd, title in _dialogs_for_pid(pid):
                texts = [txt for _cls, _id, txt in _controls(hwnd)]
                label, cid = _decide(title, texts, args)
                key = (hwnd, label)
                if cid is not None:
                    if _click(hwnd, cid):
                        emit(f"CLEARED {label} (hwnd={hwnd})")
                elif key not in seen:
                    seen[key] = True
                    emit(f"SAW  {label} :: buttons={[t for t in texts if t][:6]}")
        time.sleep(args.interval)


if __name__ == "__main__":
    main()
