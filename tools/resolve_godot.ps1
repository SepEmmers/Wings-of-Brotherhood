<#
.SYNOPSIS
    Resolves the Godot 4.3 executable path and ensures the .godot/ class_name cache
    is initialized (critical for fresh clones and git worktrees).
    Resolution order:
      1. $env:WOTB_GODOT_EXE (explicit override)
      2. <RepoRoot>\tools\godot\Godot_v4.3-stable_win64.exe
      3. Git worktree common-dir parent's tools\godot\Godot_v4.3-stable_win64.exe
#>
function Resolve-WotbGodot {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot
    )

    if (-not [string]::IsNullOrWhiteSpace($env:WOTB_GODOT_EXE) -and (Test-Path $env:WOTB_GODOT_EXE)) {
        return (Resolve-Path $env:WOTB_GODOT_EXE).Path
    }

    $relExe = "tools\godot\Godot_v4.3-stable_win64.exe"
    $localExe = Join-Path $RepoRoot $relExe
    if (Test-Path $localExe) {
        return (Resolve-Path $localExe).Path
    }

    try {
        $commonDir = (& git -C $RepoRoot rev-parse --git-common-dir 2>$null)
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($commonDir)) {
            $commonStr = $commonDir.Trim()
            $commonFull = if ([System.IO.Path]::IsPathRooted($commonStr)) {
                $commonStr
            } else {
                Join-Path $RepoRoot $commonStr
            }
            if (Test-Path $commonFull) {
                $mainRepo = Split-Path -Parent (Resolve-Path $commonFull).Path
                $mainExe = Join-Path $mainRepo $relExe
                if (Test-Path $mainExe) {
                    return (Resolve-Path $mainExe).Path
                }
            }
        }
    } catch {
        # Fall through to empty result
    }

    return ""
}

function Ensure-WotbGodotCache {
    param(
        [Parameter(Mandatory = $true)]
        [string]$GodotExe,
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot
    )

    $godotDir = Join-Path $RepoRoot ".godot"
    $cacheFile = Join-Path $godotDir "global_script_class_cache.cfg"
    if (Test-Path $cacheFile) {
        return
    }

    # Fast path for git worktrees: copy class_name & extension cache from main worktree (instant, avoids 1000+ untracked .import files)
    try {
        $commonDir = (& git -C $RepoRoot rev-parse --git-common-dir 2>$null)
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($commonDir)) {
            $commonStr = $commonDir.Trim()
            $commonFull = if ([System.IO.Path]::IsPathRooted($commonStr)) { $commonStr } else { Join-Path $RepoRoot $commonStr }
            if (Test-Path $commonFull) {
                $mainRepo = Split-Path -Parent (Resolve-Path $commonFull).Path
                $mainGodot = Join-Path $mainRepo ".godot"
                $mainCache = Join-Path $mainGodot "global_script_class_cache.cfg"
                if (Test-Path $mainCache) {
                    New-Item -ItemType Directory -Path $godotDir -Force | Out-Null
                    Copy-Item $mainCache $cacheFile -Force
                    $mainExt = Join-Path $mainGodot "extension_list.cfg"
                    if (Test-Path $mainExt) {
                        Copy-Item $mainExt (Join-Path $godotDir "extension_list.cfg") -Force
                    }
                    return
                }
            }
        }
    } catch {
        # Fall through to full --import below
    }

    Write-Host "Initializing Godot .godot/ class cache (one-time per fresh clone)..." -ForegroundColor DarkCyan
    $p = Start-Process -FilePath $GodotExe `
        -ArgumentList @("--headless", "--import", "--path", $RepoRoot) `
        -Wait -PassThru -NoNewWindow
    if ($p.ExitCode -ne 0 -and -not (Test-Path $cacheFile)) {
        Write-Warning "Godot --import exited with code $($p.ExitCode); continuing anyway."
    }
}
