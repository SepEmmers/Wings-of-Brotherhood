param(
    [switch]$SkipCapture,
    [switch]$AnimShots
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$GodotGui = Resolve-WotbGodot -RepoRoot $RepoRoot
if ([string]::IsNullOrWhiteSpace($GodotGui)) {
    Write-Error "Godot executable not found."
    Pop-Location
    exit 2
}
Ensure-WotbGodotCache -GodotExe $GodotGui -RepoRoot $RepoRoot

$LogSmoke = "tools\village3d_smoke.log"
if (Test-Path $LogSmoke) { Remove-Item $LogSmoke -Force }

Write-Host "Running headless Full-3D Village PoC smoke check..." -ForegroundColor Cyan
$proc = Start-Process -FilePath $GodotGui `
    -ArgumentList @("--headless", "--verbose", "--path", ".", "--quit-after", "180", "--log-file", $LogSmoke, "res://scenes/Village3DPoC.tscn", "--", "--smoke-village-poc") `
    -Wait -PassThru -NoNewWindow

$exitCode = $proc.ExitCode
Start-Sleep -Milliseconds 250
if (-not (Test-Path $LogSmoke)) {
    Write-Error "Smoke log not found at $LogSmoke"
    Pop-Location
    exit 1
}

$zfSumMatches = @(Select-String -Path $LogSmoke -Pattern "VILLAGE3D_ZFIGHT_SUMMARY")
$zfHitMatches = @(Select-String -Path $LogSmoke -Pattern "ZFIGHT_HIT")
$colSumMatches = @(Select-String -Path $LogSmoke -Pattern "VILLAGE3D_COLLISION_SUMMARY|VILLAGE3D_COLLISION_MISSING")
$animSumMatches = @(Select-String -Path $LogSmoke -Pattern "VILLAGE3D_ANIM_AUDIT_PASS")
$folSumMatches = @(Select-String -Path $LogSmoke -Pattern "VILLAGE3D_FOLIAGE_SUMMARY")
foreach ($zm in $zfSumMatches) { Write-Host $zm.Line -ForegroundColor Cyan }
foreach ($cm in $colSumMatches) { Write-Host $cm.Line -ForegroundColor Cyan }
foreach ($fm in $folSumMatches) { Write-Host $fm.Line -ForegroundColor Green }
foreach ($am in $animSumMatches) { Write-Host $am.Line -ForegroundColor Green }
foreach ($zh in $zfHitMatches) { Write-Host ("  " + $zh.Line) -ForegroundColor Yellow }

$errMatches = @(Select-String -Path $LogSmoke -Pattern "SCRIPT ERROR|Parse Error|VILLAGE3D_SMOKE_FAIL|VILLAGE3D_ZFIGHT_FAIL|VILLAGE3D_COLLISION_FAIL|VILLAGE3D_ANIM_AUDIT_FAIL|Failed to load")
$passMatches = @(Select-String -Path $LogSmoke -Pattern "VILLAGE3D_SMOKE_PASS")
Write-Host ("VILLAGE3D_EXIT={0} | ERRORS={1} | PASS={2}" -f $exitCode, $errMatches.Count, $passMatches.Count)
foreach ($pm in $passMatches) { Write-Host $pm.Line -ForegroundColor Green }
if ($errMatches.Count -gt 0 -or $passMatches.Count -eq 0 -or $exitCode -ne 0) {
    foreach ($em in $errMatches) { Write-Host ("  " + $em.Line) -ForegroundColor Red }
    Pop-Location
    exit 1
}
Remove-Item $LogSmoke -Force -ErrorAction SilentlyContinue

if (-not $SkipCapture) {
    $LogCap = "tools\village3d_capture.log"
    if (Test-Path $LogCap) { Remove-Item $LogCap -Force }
    $capArg = if ($AnimShots) { "--capture-anim-audit" } else { "--capture-village-poc" }
    Write-Host ("Capturing in-Godot 3D Village PoC screenshots ($capArg)...") -ForegroundColor Cyan
    $capProc = Start-Process -FilePath $GodotGui `
        -ArgumentList @("--rendering-method", "forward_plus", "--path", ".", "--quit-after", "300", "--log-file", $LogCap, "res://scenes/Village3DPoC.tscn", "--", $capArg) `
        -Wait -PassThru -NoNewWindow
    Start-Sleep -Milliseconds 300
    if (Test-Path $LogCap) {
        $capLines = @(Select-String -Path $LogCap -Pattern "CAPTURED:")
        foreach ($cl in $capLines) { Write-Host $cl.Line -ForegroundColor Green }
        $capErrs = @(Select-String -Path $LogCap -Pattern "SCRIPT ERROR|Parse Error|Failed to load")
        if ($capErrs.Count -gt 0) {
            foreach ($ce in $capErrs) { Write-Host ("  " + $ce.Line) -ForegroundColor Red }
            Pop-Location
            exit 1
        }
        Remove-Item $LogCap -Force -ErrorAction SilentlyContinue
    }
    if ($capProc.ExitCode -ne 0) {
        Write-Error "Capture exited with code $($capProc.ExitCode)"
        Pop-Location
        exit 1
    }
}

Pop-Location
exit 0
