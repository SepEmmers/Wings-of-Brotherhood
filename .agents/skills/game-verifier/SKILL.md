---
name: game-verifier
description: >-
  Run headless Godot 4.3 compilation, scene loading, and script validation checks
  and inspect logs to confirm zero parse or runtime startup errors after editing
  GDScript or .tscn files.
---

# Game Verifier Skill

Validates that the Godot 4.3 project compiles all GDScript files and loads
`scenes/Main.tscn` cleanly.

## Steps

1. Run Godot 4.3 headless verification with a log file:
   ```powershell
   Remove-Item "tools\godot_check.log" -ErrorAction SilentlyContinue
   $p = Start-Process -FilePath ".\tools\godot\Godot_v4.3-stable_win64.exe" -ArgumentList "--headless","--path",".","--quit-after","20","--log-file","tools\godot_check.log" -Wait -PassThru
   Get-Content "tools\godot_check.log"
   ```
2. Confirm `ExitCode` is `0` and `tools\godot_check.log` contains **zero**
   `ERROR:` or `USER SCRIPT ERROR:` lines.
3. Remove `tools\godot_check.log` after verification.

## Full Smoke Suite, Rendered Screenshot Audit & Windows PowerShell Gotchas

- **Full Smoke Suite:** After region, portal, preset, UI/dialogue, or progression changes, run:
  ```powershell
  powershell -ExecutionPolicy Bypass -File tools\smoke_test.ps1
  ```
  Confirm `SMOKE_PASS` and zero errors across presets, regions, and portals.
- **Rendered Visual Screenshot Audit (`tools/capture_audit.ps1`):** Whenever editing visuals, regions, sprites, lighting, shadows, or UI/DialogueBox layout, run a **targeted** filtered capture (1–3 relevant HD-2D shots) at the **end** of your edit batch so image tokens aren't carried across editing turns:
  ```powershell
  powershell -ExecutionPolicy Bypass -File tools\capture_audit.ps1 -Filter <comma_separated_shot_ids>
  ```
  `capture_audit.ps1` prints only PNGs written during the current run (`CAPTURED: ...`). Open **only those newly captured PNGs** with `read_file` to verify shadow alignment, zero UI clipping, clean ground transitions, landmark readability, and zero missing-asset fallbacks (`prop_crate.png` etc.). Reserve unfiltered full runs (or `-Clean`) for major milestone audits.
- **Windows / PowerShell 5.1 Execution Rules:**
  - Always launch `.\tools\godot\Godot_v4.3-stable_win64.exe` via `Start-Process ... -Wait -PassThru` — never invoke `Godot_v4.3-stable_win64_console.exe` (which fails on Windows with error 193) and never run the `.exe` bare without waiting for exit.
  - Chain commands with `;` instead of `&&` in Windows PowerShell 5.1, and use `Select-String` or `python` instead of `rg`.
