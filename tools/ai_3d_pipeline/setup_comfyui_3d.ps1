<#
.SYNOPSIS
    Sets up and validates a local 8GB-VRAM ComfyUI 3D (TRELLIS.2) pipeline for Wings of the Brotherhood.

.DESCRIPTION
    Designed for a Desktop with RTX 3070 Ti (8GB VRAM) + 16GB DDR4 RAM, controlled remotely
    over LAN from a 32GB DDR5 laptop so the desktop doesn't waste RAM on a web browser.

    What this script does:
      1. Checks Windows Virtual Memory / Pagefile size via CIM and warns clearly if < 32GB.
      2. Loads COMFYUI_DIR from tools/ai_3d_pipeline/.env (or -ComfyDir parameter, default C:\AI\ComfyUI_windows_portable).
      3. Validates ComfyUI Portable directories and creates model subdirectories if missing.
      4. Generates run_3d_lowvram_server.bat with:
           --windows-standalone-build --lowvram --force-fp16 --listen 0.0.0.0
         and prints the desktop's LAN URL (http://<DESKTOP_IP>:8188).
      5. Prints a model checklist and optionally downloads the 8GB-friendly TRELLIS.2 models
         when invoked with -DownloadModels.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\ai_3d_pipeline\setup_comfyui_3d.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\ai_3d_pipeline\setup_comfyui_3d.ps1 -ComfyDir "D:\AI\ComfyUI_windows_portable" -DownloadModels
#>

param(
    [string]$ComfyDir = "",
    [switch]$DownloadModels
)

$ErrorActionPreference = "Stop"
$ScriptDir = $PSScriptRoot
$EnvFile = Join-Path $ScriptDir ".env"

function Write-Section([string]$Title) {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
}

# 0. Load optional .env overrides
if ([string]::IsNullOrWhiteSpace($ComfyDir) -and (Test-Path $EnvFile)) {
    foreach ($line in Get-Content $EnvFile) {
        $trimmed = $line.Trim()
        if ($trimmed -and -not $trimmed.StartsWith("#") -and $trimmed.Contains("=")) {
            $parts = $trimmed.Split("=", 2)
            $key = $parts[0].Trim()
            $val = $parts[1].Trim().Trim('"').Trim("'")
            if ($key -eq "COMFYUI_DIR" -and -not [string]::IsNullOrWhiteSpace($val)) {
                $ComfyDir = $val
            }
        }
    }
}
if ([string]::IsNullOrWhiteSpace($ComfyDir)) {
    $ComfyDir = "C:\AI\ComfyUI_windows_portable"
}

Write-Section "1. Hardware & Windows Virtual Memory (Pagefile) Check"

try {
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    $ramGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
    Write-Host "Physical RAM detected: $ramGB GB" -ForegroundColor White

    $gpuList = Get-CimInstance -ClassName Win32_VideoController
    foreach ($gpu in $gpuList) {
        if ($gpu.Name) {
            Write-Host "GPU detected: $($gpu.Name)" -ForegroundColor White
        }
    }

    $pfUsage = @(Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue)
    $pfSetting = @(Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue)

    $allocatedMB = 0
    foreach ($pf in $pfUsage) { $allocatedMB += [int]$pf.AllocatedBaseSize }
    $maxConfiguredMB = 0
    foreach ($pfs in $pfSetting) { $maxConfiguredMB += [int]$pfs.MaximumSize }

    $effectivePagefileGB = [math]::Round([math]::Max($allocatedMB, $maxConfiguredMB) / 1024.0, 1)
    Write-Host "Windows Pagefile (allocated/max): $effectivePagefileGB GB (Allocated: $([math]::Round($allocatedMB/1024.0,1)) GB)" -ForegroundColor White

    if ($effectivePagefileGB -lt 32.0) {
        Write-Host ""
        Write-Host "[WARNING] Windows Pagefile is below 32 GB ($effectivePagefileGB GB detected)!" -ForegroundColor Yellow
        Write-Host "  On a 16 GB DDR4 + 8 GB VRAM RTX 3070 Ti desktop, TRELLIS.2 --lowvram offloads" -ForegroundColor Yellow
        Write-Host "  weights to system RAM/pagefile. A pagefile < 32 GB can cause Out-Of-Memory crashes." -ForegroundColor Yellow
        Write-Host "  Recommended fix:" -ForegroundColor Yellow
        Write-Host "    Win+R -> sysdm.cpl -> Advanced -> Performance Settings -> Advanced -> Virtual Memory -> Change" -ForegroundColor Gray
        Write-Host "    Set Custom size on your fastest NVMe/SSD: Initial = 32768 MB, Maximum = 49152 MB." -ForegroundColor Gray
    } else {
        Write-Host "[OK] Pagefile >= 32 GB. Safe for --lowvram 3D model offloading." -ForegroundColor Green
    }
} catch {
    Write-Host "[WARN] Could not query WMI/CIM memory info: $($_.Exception.Message)" -ForegroundColor Yellow
}

Write-Section "2. ComfyUI Portable Directory Validation"

$ComfyAppDir = Join-Path $ComfyDir "ComfyUI"
$ModelsDir = Join-Path $ComfyAppDir "models"
$PythonExe = Join-Path $ComfyDir "python_embeded\python.exe"

Write-Host "Target ComfyUI Portable Path: $ComfyDir" -ForegroundColor White

if (-not (Test-Path $ComfyDir)) {
    Write-Host "[INFO] Directory not found yet: $ComfyDir" -ForegroundColor Yellow
    Write-Host "  1. Download ComfyUI Portable (Windows NVIDIA CUDA) from:" -ForegroundColor Gray
    Write-Host "     https://github.com/comfyanonymous/ComfyUI/releases" -ForegroundColor Gray
    Write-Host "  2. Extract it to: $ComfyDir (or set COMFYUI_DIR in tools\ai_3d_pipeline\.env)" -ForegroundColor Gray
    Write-Host "  3. Re-run this script." -ForegroundColor Gray
} else {
    Write-Host "[OK] Found ComfyUI Portable root." -ForegroundColor Green
    if (Test-Path $PythonExe) {
        Write-Host "[OK] Found embedded Python: $PythonExe" -ForegroundColor Green
    } else {
        Write-Host "[WARN] python_embeded\python.exe not found inside $ComfyDir" -ForegroundColor Yellow
    }

    $requiredSubdirs = @(
        "diffusion_models",
        "vae",
        "clip_vision",
        "background_removal"
    )
    foreach ($sub in $requiredSubdirs) {
        $p = Join-Path $ModelsDir $sub
        if (-not (Test-Path $p)) {
            New-Item -ItemType Directory -Path $p -Force | Out-Null
            Write-Host "  Created model dir: $p" -ForegroundColor DarkCyan
        }
    }
}

Write-Section "3. Generating Low-VRAM LAN Server Launcher"

# Detect primary IPv4 LAN address for the 32GB laptop to connect to
$lanIP = "<DESKTOP_IP>"
try {
    $ipObj = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object {
            $_.IPAddress -notlike "127.*" -and
            $_.IPAddress -notlike "169.254.*" -and
            $_.InterfaceAlias -notmatch "Loopback|vEthernet|WSL|Docker|Tailscale"
        } |
        Sort-Object -Property InterfaceMetric |
        Select-Object -First 1
    if ($ipObj -and $ipObj.IPAddress) {
        $lanIP = $ipObj.IPAddress
    }
} catch {
    # Fallback to ipconfig parse if Get-NetIPAddress is unavailable
}

$launcherContent = @"
@echo off
setlocal
title ComfyUI 3D Low-VRAM LAN Server (RTX 3070 Ti 8GB)

set "COMFY_DIR=$ComfyDir"
if not exist "%COMFY_DIR%\python_embeded\python.exe" (
    echo [ERROR] ComfyUI Portable not found at: %COMFY_DIR%
    echo Edit COMFYUI_DIR in tools\ai_3d_pipeline\.env and re-run setup_comfyui_3d.ps1.
    pause
    exit /b 1
)

echo ============================================================
echo   ComfyUI 3D Low-VRAM Server Starting (RTX 3070 Ti 8GB)
echo   Connect from your 32GB Laptop browser to:
echo     http://${lanIP}:8188
echo   (Avoid opening a browser on the 16GB Desktop to save RAM!)
echo ============================================================
echo.

cd /d "%COMFY_DIR%"
.\python_embeded\python.exe -s ComfyUI\main.py --windows-standalone-build --lowvram --force-fp16 --listen 0.0.0.0
pause
"@

$localBat = Join-Path $ScriptDir "run_3d_lowvram_server.bat"
Set-Content -Path $localBat -Value $launcherContent -Encoding ASCII
Write-Host "[OK] Wrote launcher: $localBat" -ForegroundColor Green

if (Test-Path $ComfyDir) {
    $comfyBat = Join-Path $ComfyDir "run_3d_lowvram_server.bat"
    Set-Content -Path $comfyBat -Value $launcherContent -Encoding ASCII
    Write-Host "[OK] Copied launcher to: $comfyBat" -ForegroundColor Green
}

Write-Host ""
Write-Host "Remote Laptop Web UI URL:  http://${lanIP}:8188" -ForegroundColor Magenta
Write-Host "  Tip: Ensure Windows Firewall allows inbound TCP 8188 on Private networks." -ForegroundColor Gray

Write-Section "4. 8GB-Friendly ComfyUI Native 3D Model Checklist"

$modelManifest = @(
    @{
        Name   = "trellis_2_int8_convrot.safetensors"
        Subdir = "diffusion_models"
        Repo   = "Comfy-Org/TRELLIS_2_repackaged"
        File   = "split_files/diffusion_models/trellis_2_int8_convrot.safetensors"
        Notes  = "INT8 quantized TRELLIS.2 diffusion backbone (fits 8GB VRAM with --lowvram)"
    },
    @{
        Name   = "trellis_2_shape_vae_bf16.safetensors"
        Subdir = "vae"
        Repo   = "Comfy-Org/TRELLIS_2_repackaged"
        File   = "split_files/vae/trellis_2_shape_vae_bf16.safetensors"
        Notes  = "TRELLIS.2 geometry/shape VAE (BF16)"
    },
    @{
        Name   = "trellis_2_texture_vae_bf16.safetensors"
        Subdir = "vae"
        Repo   = "Comfy-Org/TRELLIS_2_repackaged"
        File   = "split_files/vae/trellis_2_texture_vae_bf16.safetensors"
        Notes  = "TRELLIS.2 PBR texture/appearance VAE (BF16)"
    },
    @{
        Name   = "dino_v3_L_naf_fp32.safetensors"
        Subdir = "clip_vision"
        Repo   = "Comfy-Org/TRELLIS_2_repackaged"
        File   = "split_files/clip_vision/dino_v3_L_naf_fp32.safetensors"
        Notes  = "DINOv3 Large image encoder for single-image 3D conditioning"
    },
    @{
        Name   = "birefnet.safetensors"
        Subdir = "background_removal"
        Repo   = "Comfy-Org/TRELLIS_2_repackaged"
        File   = "split_files/background_removal/birefnet.safetensors"
        Notes  = "Clean foreground matting for white-background prop/A-pose sheets"
    }
)

$hasHfCli = $null -ne (Get-Command "huggingface-cli" -ErrorAction SilentlyContinue)

foreach ($m in $modelManifest) {
    $destDir = Join-Path $ModelsDir $m.Subdir
    $destPath = Join-Path $destDir $m.Name
    $exists = Test-Path $destPath
    $status = if ($exists) { "[FOUND]  " } else { "[MISSING]" }
    $color = if ($exists) { "Green" } else { "Yellow" }
    Write-Host ("{0} models/{1}/{2}" -f $status, $m.Subdir, $m.Name) -ForegroundColor $color
    Write-Host ("          {0}" -f $m.Notes) -ForegroundColor Gray

    if (-not $exists -and $DownloadModels) {
        if (-not (Test-Path $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        $url = "https://huggingface.co/$($m.Repo)/resolve/main/$($m.File)"
        Write-Host "          Downloading from $url ..." -ForegroundColor Cyan
        try {
            if ($hasHfCli) {
                & huggingface-cli download $m.Repo $m.File --local-dir $destDir --local-dir-use-symlinks False
                $nested = Join-Path $destDir ($m.File -replace "/", "\")
                if ((Test-Path $nested) -and -not (Test-Path $destPath)) {
                    Move-Item -Path $nested -Destination $destPath -Force
                }
            } else {
                Invoke-WebRequest -Uri $url -OutFile $destPath -UseBasicParsing
            }
            Write-Host "          [OK] Saved to $destPath" -ForegroundColor Green
        } catch {
            Write-Host "          [ERROR] Download failed: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "          Download manually from Hugging Face and place in: $destPath" -ForegroundColor Yellow
        }
    }
}

if (-not $DownloadModels) {
    Write-Host ""
    Write-Host "Tip: Run with -DownloadModels to fetch missing models automatically (requires Hugging Face access)." -ForegroundColor Cyan
}

Write-Host ""
Write-Host "Setup check complete." -ForegroundColor Green
