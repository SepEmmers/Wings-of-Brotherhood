param(
    [string]$Script = "build_house_from_recipe.py",
    [string]$Only = "",
    [switch]$Verify,
    [switch]$Capture,
    [switch]$QaRender
)

$ErrorActionPreference = "Stop"
$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
Push-Location $RepoRoot

# 1. Auto-discover Blender executable (prefer 4.5, else local portable tools/blender_bin, else latest installed, else PATH)
$BlenderExe = $null
$Preferred = "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe"
$LocalPortable = Get-ChildItem (Join-Path $RepoRoot "tools\blender_bin\*\blender.exe") -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (Test-Path $Preferred) {
    $BlenderExe = $Preferred
} elseif ($LocalPortable) {
    $BlenderExe = $LocalPortable
} else {
    $Found = Get-ChildItem "C:\Program Files\Blender Foundation\*\blender.exe" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    if ($Found) {
        $BlenderExe = $Found
    } else {
        $Cmd = Get-Command blender -ErrorAction SilentlyContinue
        if ($Cmd) { $BlenderExe = $Cmd.Source }
    }
}
if (-not $BlenderExe) {
    Write-Error "Blender executable not found."
    Pop-Location
    exit 2
}

$ScriptPath = if ([System.IO.Path]::IsPathRooted($Script)) {
    $Script
} elseif (Test-Path (Join-Path "tools\blender" $Script)) {
    Join-Path "tools\blender" $Script
} else {
    $Script
}
if (-not (Test-Path $ScriptPath)) {
    Write-Error "Blender script not found: $ScriptPath"
    Pop-Location
    exit 2
}

# 2. Snapshot pre-run GLB modification times
$GlbDir = "assets\models\village_poc"
$Before = @{}
if (Test-Path $GlbDir) {
    Get-ChildItem $GlbDir -Filter "*.glb" | ForEach-Object {
        $Before[$_.Name] = $_.LastWriteTimeUtc.Ticks
    }
}

# 3. Run Blender headless
$ArgsList = @("--background", "--python", $ScriptPath, "--")
if (-not [string]::IsNullOrWhiteSpace($Only)) {
    $ArgsList += @("--only", $Only)
}
if ($QaRender) {
    $ArgsList += "--qa-render"
}

Write-Host ("Running Blender: {0} {1}" -f (Split-Path $BlenderExe -Leaf), ($ArgsList -join " ")) -ForegroundColor Cyan
& $BlenderExe @ArgsList
if ($LASTEXITCODE -ne 0) {
    Write-Error "Blender exited with code $LASTEXITCODE"
    Pop-Location
    exit $LASTEXITCODE
}

# 4. Flush ONLY changed/new GLBs from .godot/imported/
$Changed = @()
if (Test-Path $GlbDir) {
    Get-ChildItem $GlbDir -Filter "*.glb" | ForEach-Object {
        $oldTick = $Before[$_.Name]
        if ($null -eq $oldTick -or $_.LastWriteTimeUtc.Ticks -gt $oldTick) {
            $Changed += $_.BaseName
        }
    }
}

if ($Changed.Count -gt 0) {
    # 4a. Deduplicate & externalize embedded PBR PNG textures so GLBs stay lean (~0.1-2 MB) and share one texture library
    $OptScript = Join-Path $PSScriptRoot "optimize_architecture_glbs.py"
    if (Test-Path $OptScript) {
        $OnlyArg = ($Changed -join ",")
        Write-Host ("Deduplicating embedded textures for {0} changed GLB(s)..." -f $Changed.Count) -ForegroundColor Cyan
        python $OptScript --only $OnlyArg --clean-extracted
        if ($LASTEXITCODE -ne 0) {
            Write-Error "GLB texture optimizer exited with code $LASTEXITCODE"
            Pop-Location
            exit $LASTEXITCODE
        }
    }
    Write-Host ("Flushing Godot import cache for {0} changed GLB(s): {1}" -f $Changed.Count, ($Changed -join ", ")) -ForegroundColor Yellow
    foreach ($stem in $Changed) {
        Get-ChildItem ".godot\imported" -Filter "$stem*" -ErrorAction SilentlyContinue | Remove-Item -Force
    }
    # 5. Synchronous headless import
    . (Join-Path $PSScriptRoot "resolve_godot.ps1")
    $GodotExe = Resolve-WotbGodot -RepoRoot $RepoRoot
    $ImpProc = Start-Process -FilePath $GodotExe -ArgumentList @("--headless", "--import", "--path", ".") -Wait -PassThru -NoNewWindow
    Write-Host ("GODOT_IMPORT_EXIT={0}" -f $ImpProc.ExitCode) -ForegroundColor Green
    if ($ImpProc.ExitCode -ne 0) {
        Pop-Location
        exit $ImpProc.ExitCode
    }
} else {
    Write-Host "No GLBs changed; skipping Godot cache flush/re-import." -ForegroundColor DarkGray
}

# 6. Optional verification / screenshot capture
if ($Capture) {
    & (Join-Path $PSScriptRoot "verify_village_3d_poc.ps1")
    $vExit = $LASTEXITCODE
    Pop-Location
    exit $vExit
} elseif ($Verify) {
    & (Join-Path $PSScriptRoot "verify_village_3d_poc.ps1") -SkipCapture
    $vExit = $LASTEXITCODE
    Pop-Location
    exit $vExit
}

Pop-Location
exit 0
