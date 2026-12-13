param(
    [switch]$Headless,
    [int]$Leg = -1,
    [double]$StepPx = 96,
    [double]$PhotoSpacingPx = 700,
    [double]$AerialSpacingPx = 1800,
    [switch]$Clean,
    [switch]$OpenGallery
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$Godot = Resolve-WotbGodot -RepoRoot $RepoRoot
$OutDir = Join-Path $RepoRoot "tools\audit_shots\canal_audit"
$LogFile = "tools\canal_audit.log"

if ([string]::IsNullOrWhiteSpace($Godot)) {
    Write-Error "Godot executable not found (checked local tools\godot, git common worktree, and WOTB_GODOT_EXE). Run setup.bat first."
    Pop-Location
    exit 2
}
Ensure-WotbGodotCache -GodotExe $Godot -RepoRoot $RepoRoot

if ($Clean -and (Test-Path $OutDir)) {
    Remove-Item "$OutDir\*.png" -ErrorAction SilentlyContinue
}
if (Test-Path $LogFile) {
    Remove-Item $LogFile -Force
}

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$ArgsList = @()
if ($Headless) {
    $ArgsList += @("--headless", "--audio-driver", "Dummy", "--path", ".", "--quit-after", "300", "--log-file", $LogFile, "--", "--canal-audit")
} else {
    $ArgsList += @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--log-file", $LogFile, "--", "--canal-audit-visual")
}

if ($Leg -ge 0) {
    $ArgsList += "--canal-leg=$Leg"
}
$ArgsList += ("--canal-step-px=" + $StepPx.ToString($inv))
$ArgsList += ("--canal-photo-spacing=" + $PhotoSpacingPx.ToString($inv))
$ArgsList += ("--canal-aerial-spacing=" + $AerialSpacingPx.ToString($inv))

Write-Host ("Running Boat Canal Network Audit ({0})..." -f ($(if ($Headless) { "headless geometry check" } else { "geometry check + fog-free visual gallery" }))) -ForegroundColor Cyan
$proc = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru
Start-Sleep -Milliseconds 250

if (Test-Path $LogFile) {
    $errLines = @(Select-String -Path $LogFile -Pattern "SCRIPT ERROR|Parse Error|Failed to load")
    $auditLines = @(Select-String -Path $LogFile -Pattern "CANAL_AUDIT_")
    foreach ($al in $auditLines) {
        Write-Host $al.Line -ForegroundColor Green
    }
    if ($errLines.Count -gt 0) {
        Write-Host "Script/parse errors detected:" -ForegroundColor Red
        foreach ($el in ($errLines | Select-Object -First 20)) {
            Write-Host ("  " + $el.Line) -ForegroundColor Red
        }
        Pop-Location
        exit 1
    }
}

$galleryPath = Join-Path $OutDir "index.html"
if (-not $Headless -and $OpenGallery -and (Test-Path $galleryPath)) {
    Start-Process $galleryPath
}

Pop-Location
exit $proc.ExitCode
