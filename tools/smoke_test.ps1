param(
    [switch]$KeepLog,
    [switch]$Capture
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$GodotGui = Resolve-WotbGodot -RepoRoot $RepoRoot
$LogFile = "tools\godot_smoke.log"

if ([string]::IsNullOrWhiteSpace($GodotGui)) {
    Write-Error "Godot executable not found. Run setup.bat first."
    Pop-Location
    exit 2
}
Ensure-WotbGodotCache -GodotExe $GodotGui -RepoRoot $RepoRoot

if (Test-Path $LogFile) {
    Remove-Item $LogFile -Force
}

Write-Host "Running headless Full-3D Main Game smoke suite..." -ForegroundColor Cyan
$proc = Start-Process -FilePath $GodotGui `
    -ArgumentList @("--headless", "--verbose", "--path", ".", "--quit-after", "720", "--log-file", $LogFile, "--", "--smoke-3d-main") `
    -Wait -PassThru -NoNewWindow

$exitCode = $proc.ExitCode
Start-Sleep -Milliseconds 250

if (-not (Test-Path $LogFile)) {
    Write-Error "Expected log file not found at $LogFile"
    Pop-Location
    exit 1
}

$summaryMatches = @(Select-String -Path $LogFile -Pattern "MAIN3D_ZFIGHT_SUMMARY|MAIN3D_COLLISION_SUMMARY|MAIN3D_ANIM_AUDIT_PASS|MAIN3D_FOLIAGE_SUMMARY|MAIN3D_INTERIOR_PASS|MAIN3D_SANDBOX_PASS|MAIN3D_CLOCK_PASS|MAIN3D_FARM_PASS|MAIN3D_CAPER_PASS|BRABANT_ZFIGHT_SUMMARY|BRABANT_COLLISION_SUMMARY|BRABANT_SYSTEMS_PASS|BRABANT_POLISH_PASS|GHENT_ZFIGHT_SUMMARY|GHENT_COLLISION_SUMMARY|GHENT_SYSTEMS_PASS|BRUGES_ZFIGHT_SUMMARY|BRUGES_COLLISION_SUMMARY|PORTAL_TRANSITION_PASS")
foreach ($sm in $summaryMatches) { Write-Host $sm.Line -ForegroundColor Cyan }

$errMatches = @(Select-String -Path $LogFile -Pattern "SCRIPT ERROR|Parse Error|MAIN3D_SMOKE_FAIL|Failed to load")
$passMatches = @(Select-String -Path $LogFile -Pattern "MAIN3D_SMOKE_PASS")
Write-Host ("GODOT_EXIT={0} | ERRORS={1} | PASS={2}" -f $exitCode, $errMatches.Count, $passMatches.Count)

foreach ($pm in $passMatches) { Write-Host $pm.Line -ForegroundColor Green }

if ($errMatches.Count -gt 0 -or $passMatches.Count -eq 0 -or $exitCode -ne 0) {
    Write-Host "Smoke test failed! Relevant log lines:" -ForegroundColor Red
    foreach ($em in ($errMatches | Select-Object -First 40)) {
        Write-Host ("  " + $em.Line) -ForegroundColor Red
    }
    Pop-Location
    exit 1
}

if (-not $KeepLog -and (Test-Path $LogFile)) {
    Remove-Item $LogFile -Force
}

if ($Capture) {
    $LogCap = "tools\main3d_capture.log"
    if (Test-Path $LogCap) { Remove-Item $LogCap -Force }
    Write-Host "Capturing Full-3D Main Game screenshots (Forward+)..." -ForegroundColor Cyan
    $capProc = Start-Process -FilePath $GodotGui `
        -ArgumentList @("--rendering-method", "forward_plus", "--path", ".", "--quit-after", "620", "--log-file", $LogCap, "--", "--capture-main-3d") `
        -Wait -PassThru -NoNewWindow
    Start-Sleep -Milliseconds 300
    if (Test-Path $LogCap) {
        $capLines = @(Select-String -Path $LogCap -Pattern "CAPTURED:")
        foreach ($cl in $capLines) { Write-Host $cl.Line -ForegroundColor Green }
        Remove-Item $LogCap -Force -ErrorAction SilentlyContinue
    }
}

Pop-Location
exit 0
