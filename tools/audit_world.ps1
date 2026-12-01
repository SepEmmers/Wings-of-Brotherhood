param(
    [switch]$Visual,
    [ValidateSet("", "roads", "seams", "portals", "rivers")]
    [string]$Category = "",
    [switch]$Clean,
    [switch]$OpenGallery
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

$Godot = Join-Path $RepoRoot "tools\godot\Godot_v4.3-stable_win64.exe"
$OutDir = Join-Path $RepoRoot "tools\audit_shots\world_audit"
$LogFile = "tools\world_audit.log"

if (-not (Test-Path $Godot)) {
    Write-Error "Godot executable not found at $Godot"
    Pop-Location
    exit 2
}

if ($Clean -and (Test-Path $OutDir)) {
    Remove-Item "$OutDir\*.png" -ErrorAction SilentlyContinue
}
if (Test-Path $LogFile) {
    Remove-Item $LogFile -Force
}

$ArgsList = @()
if ($Visual) {
    $ArgsList += @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--log-file", $LogFile, "--", "--world-audit-visual")
} else {
    $ArgsList += @("--headless", "--audio-driver", "Dummy", "--path", ".", "--quit-after", "300", "--log-file", $LogFile, "--", "--world-audit")
}

if (-not [string]::IsNullOrWhiteSpace($Category)) {
    $ArgsList += "--world-cat=$Category"
}

Write-Host ("Running Gameplay & World Integrity Audit ({0})..." -f ($(if ($Visual) { "with hotspot visual gallery" } else { "fast headless" }))) -ForegroundColor Cyan
$proc = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru
Start-Sleep -Milliseconds 250

if (Test-Path $LogFile) {
    $errLines = @(Select-String -Path $LogFile -Pattern "SCRIPT ERROR|Parse Error|Failed to load")
    $auditLines = @(Select-String -Path $LogFile -Pattern "WORLD_AUDIT_")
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
if ($Visual -and $OpenGallery -and (Test-Path $galleryPath)) {
    Start-Process $galleryPath
}

Pop-Location
exit $proc.ExitCode
