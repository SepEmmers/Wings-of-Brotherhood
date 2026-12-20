param(
    [switch]$ForceVenv
)

$ErrorActionPreference = "Stop"
$FoundryDir = $PSScriptRoot
$VenvDir = Join-Path $FoundryDir ".venv"
$CacheDir = Join-Path $FoundryDir "cache\motionbert"

Write-Host "=== AnimFoundry Setup (RTX 3070 Ti / CUDA 12.4 + MotionBERT) ===" -ForegroundColor Cyan

$PySys = $null
foreach ($cand in @(
    "C:\Users\seppi\AppData\Local\Programs\Python\Python310\python.exe",
    (Get-Command python -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
)) {
    if ($cand -and (Test-Path $cand)) {
        $PySys = $cand
        break
    }
}
if (-not $PySys) {
    Write-Error "Python 3.10+ not found on PATH."
    exit 2
}

if ($ForceVenv -and (Test-Path $VenvDir)) {
    Remove-Item $VenvDir -Recurse -Force
}

$VenvPy = Join-Path $VenvDir "Scripts\python.exe"
if (-not (Test-Path $VenvPy)) {
    Write-Host "[1/4] Creating Python virtualenv at $VenvDir ..." -ForegroundColor Cyan
    & $PySys -m venv $VenvDir
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host "[2/4] Installing PyTorch CUDA 12.4 wheels (RTX 3070 Ti)..." -ForegroundColor Cyan
& $VenvPy -m pip install --upgrade pip wheel
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $VenvPy -m pip install torch torchvision --index-url https://download.pytorch.org/whl/cu124
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[3/4] Installing pose, video, and scientific wheels..." -ForegroundColor Cyan
& $VenvPy -m pip install onnxruntime-gpu rtmlib yt-dlp opencv-python-headless imageio imageio-ffmpeg scipy numpy pyyaml einops huggingface_hub
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
# Ensure CPU onnxruntime (pulled by rtmlib) does not shadow onnxruntime-gpu's CUDAExecutionProvider!
& $VenvPy -m pip uninstall -y onnxruntime
& $VenvPy -m pip install --force-reinstall --no-deps onnxruntime-gpu
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[4/4] Fetching MotionBERT global 3D pose checkpoint (walterzhu/MotionBERT)..." -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null

$dlScript = @'
import os, sys, urllib.request

cache_dir = sys.argv[1]
base_url = "https://huggingface.co/walterzhu/MotionBERT/resolve/main/"
files = [
    "configs/pose3d/MB_ft_h36m_global_lite.yaml",
    "checkpoint/pose3d/FT_MB_lite_MB_ft_h36m_global_lite/best_epoch.bin",
]
for rel in files:
    dest = os.path.join(cache_dir, rel.replace("/", os.sep))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    if not (os.path.isfile(dest) and os.path.getsize(dest) > 512):
        urllib.request.urlretrieve(base_url + rel, dest)
    print(f"[OK] {rel} -> {dest} ({os.path.getsize(dest)} bytes)")
'@

& $VenvPy -c $dlScript $CacheDir
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "[VERIFY] Checking CUDA GPU availability..." -ForegroundColor Cyan
& $VenvPy -c "import torch; assert torch.cuda.is_available(), 'CUDA unavailable'; print('CUDA_OK:', torch.cuda.get_device_name(0), 'PyTorch', torch.__version__, 'CUDA', torch.version.cuda)"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "=== AnimFoundry Setup Complete ===" -ForegroundColor Green
exit 0
