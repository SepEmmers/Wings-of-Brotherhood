param(
    [string]$Filter = "",
    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$Godot = ".\tools\godot\Godot_v4.3-stable_win64.exe"
$Log = "tools\audit_run.log"
Remove-Item $Log -ErrorAction SilentlyContinue

if ($Clean) {
    Remove-Item "tools\audit_shots\*.png" -ErrorAction SilentlyContinue
}

$ArgsList = @("--windowed", "--resolution", "1280x720", "--audio-driver", "Dummy", "--path", ".", "--", "--visual-audit")
if (-not [string]::IsNullOrWhiteSpace($Filter)) {
    $ArgsList += "--audit-filter=$Filter"
}

$RunStart = (Get-Date).AddSeconds(-1)
Write-Host "Capturing real GL Compatibility screenshots..."
$p = Start-Process -FilePath $Godot -ArgumentList $ArgsList -Wait -PassThru

$Captured = @(Get-ChildItem "tools\audit_shots\*.png" -ErrorAction SilentlyContinue |
    Where-Object { $_.LastWriteTime -ge $RunStart } |
    Sort-Object Name)

foreach ($shot in $Captured) {
    Write-Host "CAPTURED: $($shot.FullName) ($($shot.Length) bytes)"
}
Write-Host "CAPTURED_COUNT=$($Captured.Count)"
exit $p.ExitCode
