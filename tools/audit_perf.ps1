param(
    [string]$Filter = "",
    [int]$Frames = 45,
    [int]$Warmup = 12,
    [string]$OutDir = "tools\audit_shots\perf_audit",
    [string]$SaveBaseline = "",
    [string]$CompareBaseline = "",
    [int]$MaxDrawCalls = 0,
    [double]$MinFps = 0,
    [switch]$Orbit,
    [switch]$KeepLog
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$Godot = Resolve-WotbGodot -RepoRoot $RepoRoot
$LogFile = "tools\perf_audit.log"

if ([string]::IsNullOrWhiteSpace($Godot)) {
    Write-Error "Godot executable not found (checked local tools\godot, git common worktree, and WOTB_GODOT_EXE). Run setup.bat first."
    Pop-Location
    exit 2
}
Ensure-WotbGodotCache -GodotExe $Godot -RepoRoot $RepoRoot

if (Test-Path $LogFile) {
    Remove-Item $LogFile -Force
}

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$ArgsList = @(
    "--windowed",
    "--resolution", "1280x720",
    "--audio-driver", "Dummy",
    "--path", ".",
    "--log-file", $LogFile,
    "--",
    "--perf-bench",
    "--perf-frames=$Frames",
    "--perf-warmup=$Warmup",
    "--perf-out=$($OutDir -replace '\\', '/')"
)

if (-not [string]::IsNullOrWhiteSpace($Filter)) {
    $ArgsList += "--perf-filter=$Filter"
}
if (-not [string]::IsNullOrWhiteSpace($SaveBaseline)) {
    $ArgsList += "--perf-save-baseline=$($SaveBaseline -replace '\\', '/')"
}
if (-not [string]::IsNullOrWhiteSpace($CompareBaseline)) {
    $ArgsList += "--perf-compare=$($CompareBaseline -replace '\\', '/')"
}
if ($MaxDrawCalls -gt 0) {
    $ArgsList += "--perf-max-draws=$MaxDrawCalls"
}
if ($MinFps -gt 0) {
    $ArgsList += ("--perf-min-fps=" + $MinFps.ToString($inv))
}
if ($Orbit) {
    $ArgsList += "--perf-orbit"
}

$sw = [System.Diagnostics.Stopwatch]::StartNew()
Write-Host "Running HD-2D Performance & Draw-Call Benchmark (1280x720 GL Compatibility, VSync OFF)..." -ForegroundColor Cyan
$proc = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru
$sw.Stop()
Start-Sleep -Milliseconds 250

if (-not (Test-Path $LogFile)) {
    Write-Error "Expected log file not found at $LogFile"
    Pop-Location
    exit 1
}

$errLines = @(Select-String -Path $LogFile -Pattern "SCRIPT ERROR|Parse Error|Failed to load")
$benchLines = @(Select-String -Path $LogFile -Pattern "^PERF_BENCH ")
$summaryLines = @(Select-String -Path $LogFile -Pattern "^PERF_SUMMARY |^PERF_DELTA |^PERF_BASELINE_SAVED |^PERF_DONE ")
$failLines = @(Select-String -Path $LogFile -Pattern "^PERF_GATE_FAIL ")

if ($errLines.Count -gt 0) {
    Write-Host "Script/parse errors detected during perf audit:" -ForegroundColor Red
    foreach ($el in ($errLines | Select-Object -First 20)) {
        Write-Host ("  " + $el.Line) -ForegroundColor Red
    }
    Pop-Location
    exit 1
}

$txtReport = Join-Path $RepoRoot (Join-Path $OutDir "perf_report.txt")
if (Test-Path $txtReport) {
    Write-Host ""
    Get-Content $txtReport -Encoding UTF8
} else {
    foreach ($bl in $benchLines) {
        Write-Host $bl.Line
    }
}

foreach ($sl in $summaryLines) {
    Write-Host $sl.Line -ForegroundColor Green
}
foreach ($fl in $failLines) {
    Write-Host $fl.Line -ForegroundColor Red
}

Write-Host ("Elapsed: {0:F1}s | JSON: {1}" -f $sw.Elapsed.TotalSeconds, (Join-Path $OutDir "perf_report.json")) -ForegroundColor DarkCyan

if (-not $KeepLog -and (Test-Path $LogFile)) {
    Remove-Item $LogFile -Force
}

Pop-Location
exit $proc.ExitCode
