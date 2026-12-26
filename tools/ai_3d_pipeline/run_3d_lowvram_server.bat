@echo off
setlocal
title ComfyUI 3D Low-VRAM LAN Server (RTX 3070 Ti 8GB)

set "COMFY_DIR=C:\AI\ComfyUI_windows_portable"
if not exist "%COMFY_DIR%\python_embeded\python.exe" (
    echo [ERROR] ComfyUI Portable not found at: %COMFY_DIR%
    echo Edit COMFYUI_DIR in tools\ai_3d_pipeline\.env and re-run setup_comfyui_3d.ps1.
    pause
    exit /b 1
)

echo ============================================================
echo   ComfyUI 3D Low-VRAM Server Starting (RTX 3070 Ti 8GB)
echo   Connect from your 32GB Laptop browser to:
echo     http://26.84.74.111:8188
echo   (Avoid opening a browser on the 16GB Desktop to save RAM!)
echo ============================================================
echo.

cd /d "%COMFY_DIR%"
.\python_embeded\python.exe -s ComfyUI\main.py --windows-standalone-build --lowvram --force-fp16 --listen 0.0.0.0
pause
