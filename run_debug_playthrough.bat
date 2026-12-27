@echo off
setlocal
cd /d "%~dp0"

if not exist "tools\godot\Godot_v4.3-stable_win64.exe" (
    echo [ERROR] Godot 4.3-stable was not found at tools\godot\Godot_v4.3-stable_win64.exe.
    echo Please run setup.bat first to download and verify the engine.
    pause
    exit /b 1
)

if not exist "tools\debug_playthrough" mkdir "tools\debug_playthrough"

echo Launching Wings of the Brotherhood in DEBUG PLAYTHROUGH MODE...
echo  - [F3] Toggle Debug HUD    [F4] Cycle 3D Hitboxes (Solid / Full+AI / X-Ray)
echo  - [F10] Report Bug Modal   [F2] Instant Quick-Pin Screenshot + Telemetry
echo  - [F7] Instant Unstuck     [F8] Drone Cam ([T] Teleport)   [Alt+M] Free Cursor
echo  - Logs written to tools\debug_playthrough\ and docs\PLAYTHROUGH_BUG_LOG.md
echo.

start "" "tools\godot\Godot_v4.3-stable_win64.exe" --path "." --rendering-method forward_plus --log-file "tools\debug_playthrough\latest_godot.log" -- --debug-playthrough
