param(
    [switch]$Visual,
    [switch]$Headless,
    [switch]$Quick,
    [string]$Filter = "",
    [double]$RadiusM = 54,
    [int]$MaxDefectShots = 2,
    [switch]$Clean,
    [Alias("OpenGallery")]
    [switch]$Open,
    [switch]$KeepLog
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$Godot = Resolve-WotbGodot -RepoRoot $RepoRoot
$OutDir = Join-Path $RepoRoot "tools\audit_shots\playthrough_audit"
$LogFile = "tools\playthrough_audit.log"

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
    $ArgsList += @("--headless", "--audio-driver", "Dummy", "--path", ".", "--quit-after", "360", "--log-file", $LogFile, "--", "--playthrough-audit")
} elseif ($Visual) {
    $ArgsList += @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--log-file", $LogFile, "--", "--playthrough-audit-visual")
} else {
    $ArgsList += @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--log-file", $LogFile, "--", "--playthrough-audit")
}

if ($Quick) {
    $ArgsList += "--playthrough-quick"
}
if (-not [string]::IsNullOrWhiteSpace($Filter)) {
    $ArgsList += "--playthrough-filter=$Filter"
}
$ArgsList += ("--playthrough-radius=" + $RadiusM.ToString($inv))
$ArgsList += ("--playthrough-max-defects=" + $MaxDefectShots.ToString($inv))

$modeDesc = if ($Headless) {
    "headless 2D navigation & playthrough smoke"
} elseif ($Visual) {
    "3D geometry scan + fog-free visual Rapid-Review gallery"
} else {
    "programmatic 3D scene-integrity scan"
}
$tourDesc = if ($Quick) { "Quick 6-stop tour" } elseif (-not [string]::IsNullOrWhiteSpace($Filter)) { "Filter: $Filter" } else { "Full 25-stop tour" }

$sw = [System.Diagnostics.Stopwatch]::StartNew()
Write-Host ("Running Automated Playthrough & 3D Geometry Audit ({0} | {1})..." -f $modeDesc, $tourDesc) -ForegroundColor Cyan
$proc = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru
$sw.Stop()
Start-Sleep -Milliseconds 250

if (Test-Path $LogFile) {
    $errLines = @(Select-String -Path $LogFile -Pattern "SCRIPT ERROR|Parse Error|Failed to load")
    $auditLines = @(Select-String -Path $LogFile -Pattern "^PLAYTHROUGH_AUDIT_(START|STOP|SUMMARY|REPORT|GALLERY|SKIP)")
    foreach ($al in $auditLines) {
        $col = if ($al.Line -match "SUMMARY|REPORT|GALLERY") { "Green" } else { "Gray" }
        Write-Host $al.Line -ForegroundColor $col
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

Write-Host ("Elapsed: {0:F1}s | Report: {1}" -f $sw.Elapsed.TotalSeconds, (Join-Path $OutDir "playthrough_audit_report.txt")) -ForegroundColor DarkCyan

$galleryPath = Join-Path $OutDir "gallery.html"
if ($Visual -and -not $Headless -and $Open -and (Test-Path $galleryPath)) {
    Start-Process $galleryPath
}

if (-not $KeepLog -and (Test-Path $LogFile)) {
    Remove-Item $LogFile -Force
}

Pop-Location
exit $proc.ExitCode
