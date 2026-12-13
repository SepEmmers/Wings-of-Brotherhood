param(
    [string]$Filter = "",
    [ValidateSet("", "openworld", "ghent", "core", "rage")]
    [string]$Group = "",
    [switch]$Clean,
    [switch]$Aerial,
    [switch]$NoFog,
    [double]$AerialPitch = 66,
    [double]$AerialDist = 0,
    [double]$AerialYaw = 0,
    [double]$AerialFov = 42,
    [switch]$KeepLog
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

. (Join-Path $PSScriptRoot "resolve_godot.ps1")
$Godot = Resolve-WotbGodot -RepoRoot $RepoRoot
$Log = "tools\audit_run.log"

if ([string]::IsNullOrWhiteSpace($Godot)) {
    Write-Error "Godot executable not found (checked local tools\godot, git common worktree, and WOTB_GODOT_EXE). Run setup.bat first."
    Pop-Location
    exit 2
}
Ensure-WotbGodotCache -GodotExe $Godot -RepoRoot $RepoRoot

Remove-Item $Log -ErrorAction SilentlyContinue

$GroupPresets = @{
    "openworld" = "ow_02_bruges_cobble_square,ow_04_terrain_relief_hills,ow_05_ghent_brabant_seam,ow_07_meuse_terraced_village"
    "ghent"     = "ghent_korenlei_quays_hd2d,ghent_three_towers_hd2d,ghent_gravensteen_hd2d"
    "core"      = "hd2d_bruges_bakery_square,hd2d_bruges_city_markt,hd2d_brabant_camp_close"
    "rage"      = "rage_01_horse_mounted,rage_02_wagon_hit,rage_03_ragdoll_impact"
}

if (-not [string]::IsNullOrWhiteSpace($Group)) {
    $presetFilter = $GroupPresets[$Group]
    if ([string]::IsNullOrWhiteSpace($Filter)) {
        $Filter = $presetFilter
    } else {
        $Filter = "$Filter,$presetFilter"
    }
}

$OutDir = if ($Aerial) { "tools\audit_shots\aerial" } else { "tools\audit_shots" }
if ($Clean) {
    Remove-Item "$OutDir\*.png" -ErrorAction SilentlyContinue
}

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$ArgsList = @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--log-file", $Log, "--", "--visual-audit")
if (-not [string]::IsNullOrWhiteSpace($Filter)) {
    $ArgsList += "--audit-filter=$Filter"
}
if ($Aerial) {
    $ArgsList += "--audit-aerial"
    $ArgsList += ("--aerial-pitch=" + $AerialPitch.ToString($inv))
    $ArgsList += ("--aerial-yaw=" + $AerialYaw.ToString($inv))
    $ArgsList += ("--aerial-fov=" + $AerialFov.ToString($inv))
    if ($AerialDist -gt 0) {
        $ArgsList += ("--aerial-dist=" + $AerialDist.ToString($inv))
    }
} elseif ($NoFog) {
    $ArgsList += "--audit-no-fog"
}

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$RunStart = (Get-Date).AddSeconds(-1)
if ($Aerial) {
    Write-Host "Capturing fog-free aerial GL Compatibility screenshots..." -ForegroundColor Cyan
} else {
    Write-Host "Capturing real GL Compatibility screenshots..."
}
$p = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru
$sw.Stop()
Start-Sleep -Milliseconds 200

if (Test-Path $Log) {
    $errLines = @(Select-String -Path $Log -Pattern "SCRIPT ERROR|Parse Error|Failed to load|VISUAL_AUDIT_FAIL")
    if ($errLines.Count -gt 0) {
        Write-Host "Errors/invariant failures during visual capture:" -ForegroundColor Red
        foreach ($el in ($errLines | Select-Object -First 20)) {
            Write-Host ("  " + $el.Line) -ForegroundColor Red
        }
    }
    if (-not $KeepLog) {
        Remove-Item $Log -Force -ErrorAction SilentlyContinue
    }
}

$Captured = @(Get-ChildItem "$OutDir\*.png" -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -ge $RunStart } |
    Sort-Object Name)

foreach ($shot in $Captured) {
    Write-Host "CAPTURED: $($shot.FullName) ($($shot.Length) bytes)"
}
Write-Host ("CAPTURED_COUNT={0} | ELAPSED={1:F1}s" -f $Captured.Count, $sw.Elapsed.TotalSeconds)
Pop-Location
exit $p.ExitCode
