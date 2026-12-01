param(
    [string]$Filter = "",
    [switch]$Clean,
    [switch]$Aerial,
    [switch]$NoFog,
    [double]$AerialPitch = 66,
    [double]$AerialDist = 0,
    [double]$AerialYaw = 0,
    [double]$AerialFov = 42
)

$ErrorActionPreference = "Stop"
$Godot = ".\tools\godot\Godot_v4.3-stable_win64.exe"
$Log = "tools\audit_run.log"
Remove-Item $Log -ErrorAction SilentlyContinue

$OutDir = if ($Aerial) { "tools\audit_shots\aerial" } else { "tools\audit_shots" }
if ($Clean) {
    Remove-Item "$OutDir\*.png" -ErrorAction SilentlyContinue
}

$inv = [System.Globalization.CultureInfo]::InvariantCulture
$ArgsList = @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--", "--visual-audit")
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

$RunStart = (Get-Date).AddSeconds(-1)
if ($Aerial) {
    Write-Host "Capturing fog-free aerial GL Compatibility screenshots..." -ForegroundColor Cyan
} else {
    Write-Host "Capturing real GL Compatibility screenshots..."
}
$p = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru

$Captured = @(Get-ChildItem "$OutDir\*.png" -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -ge $RunStart } |
    Sort-Object Name)

foreach ($shot in $Captured) {
    Write-Host "CAPTURED: $($shot.FullName) ($($shot.Length) bytes)"
}
Write-Host "CAPTURED_COUNT=$($Captured.Count)"
exit $p.ExitCode
