param(
    [switch]$ForceDownload,
    [switch]$ForceRebuild
)

$ErrorActionPreference = "Stop"

$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
$GodotExe = Join-Path $RepoRoot "tools\godot\Godot_v4.3-stable_win64.exe"
$RageSrcDir = Join-Path $RepoRoot "src\rage"
$IncludeDir = Join-Path $RageSrcDir "include"
$HeaderPath = Join-Path $IncludeDir "gdextension_interface.h"
$BinDir = Join-Path $RepoRoot "bin\win64"
$OutDll = Join-Path $BinDir "libwotb_rage.windows.x86_64.dll"
$DevkitDir = Join-Path $RepoRoot "tools\w64devkit"
$ExtensionCfgDir = Join-Path $RepoRoot ".godot"
$ExtensionCfgPath = Join-Path $ExtensionCfgDir "extension_list.cfg"

New-Item -ItemType Directory -Path $IncludeDir -Force | Out-Null
New-Item -ItemType Directory -Path $BinDir -Force | Out-Null
New-Item -ItemType Directory -Path $ExtensionCfgDir -Force | Out-Null

# 1. Ensure gdextension_interface.h is dumped from local Godot 4.3-stable
if (-not (Test-Path -LiteralPath $HeaderPath -PathType Leaf)) {
    if (-not (Test-Path -LiteralPath $GodotExe -PathType Leaf)) {
        throw "Godot 4.3 executable not found at $GodotExe. Run setup.bat first."
    }
    Write-Host "[RAGE] Dumping gdextension_interface.h from Godot 4.3..." -ForegroundColor Cyan
    $pDump = Start-Process -FilePath $GodotExe -WorkingDirectory $IncludeDir -ArgumentList @("--headless", "--dump-gdextension-interface") -Wait -PassThru
    if ($pDump.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $HeaderPath -PathType Leaf)) {
        throw "Failed to dump gdextension_interface.h (ExitCode=$($pDump.ExitCode))."
    }
}

# 2. Ensure .godot/extension_list.cfg lists res://wotb_rage.gdextension
$extLine = "res://wotb_rage.gdextension"
if (-not (Test-Path -LiteralPath $ExtensionCfgPath -PathType Leaf)) {
    Set-Content -LiteralPath $ExtensionCfgPath -Value $extLine -Encoding UTF8
} else {
    $existingLines = Get-Content -LiteralPath $ExtensionCfgPath -ErrorAction SilentlyContinue
    if ($null -eq $existingLines -or ($existingLines -notcontains $extLine)) {
        Add-Content -LiteralPath $ExtensionCfgPath -Value $extLine -Encoding UTF8
    }
}

function Find-CppCompiler {
    $localGxx = Join-Path $DevkitDir "w64devkit\bin\g++.exe"
    if (Test-Path -LiteralPath $localGxx -PathType Leaf) {
        return @{ Kind = "gcc"; Path = $localGxx }
    }
    $localLlvm = Join-Path $DevkitDir "bin\clang++.exe"
    if (Test-Path -LiteralPath $localLlvm -PathType Leaf) {
        return @{ Kind = "gcc"; Path = $localLlvm }
    }
    foreach ($name in @("g++.exe", "x86_64-w64-mingw32-g++.exe")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($null -ne $cmd) {
            return @{ Kind = "gcc"; Path = $cmd.Source }
        }
    }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null
        if (-not [string]::IsNullOrWhiteSpace($vsPath)) {
            $clFound = Get-ChildItem (Join-Path $vsPath "VC\Tools\MSVC") -Recurse -Filter "cl.exe" -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -match "Hostx64\\x64\\cl\.exe$" } |
                Select-Object -First 1
            if ($null -ne $clFound) {
                return @{ Kind = "msvc"; Path = $clFound.FullName; VsPath = $vsPath }
            }
        }
    }
    return $null
}

function Download-PortableCompiler {
    if ($ForceDownload -and (Test-Path -LiteralPath $DevkitDir)) {
        Remove-Item -LiteralPath $DevkitDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $DevkitDir -Force | Out-Null

    $mirrors = @(
        @{
            Name = "llvm-mingw-20240619"
            Url = "https://github.com/mstorsjo/llvm-mingw/releases/download/20240619/llvm-mingw-20240619-ucrt-x86_64.zip"
            Zip = Join-Path $env:TEMP "llvm-mingw-20240619-ucrt-x86_64.zip"
        },
        @{
            Name = "w64devkit-1.23.0"
            Url = "https://github.com/skeeto/w64devkit/releases/download/v1.23.0/w64devkit-1.23.0.zip"
            Zip = Join-Path $env:TEMP "w64devkit-1.23.0.zip"
        }
    )

    foreach ($m in $mirrors) {
        Write-Host "[RAGE] Bootstrapping portable C++20 compiler ($($m.Name))..." -ForegroundColor Cyan
        if (Test-Path -LiteralPath $m.Zip) {
            Remove-Item -LiteralPath $m.Zip -Force -ErrorAction SilentlyContinue
        }
        $curl = Get-Command "curl.exe" -ErrorAction SilentlyContinue
        $dlOk = $false
        if ($null -ne $curl) {
            $pCurl = Start-Process -FilePath $curl.Source -ArgumentList "-L --fail --retry 2 --connect-timeout 25 -o `"$($m.Zip)`" `"$($m.Url)`"" -Wait -PassThru -NoNewWindow
            if ($pCurl.ExitCode -eq 0 -and (Test-Path -LiteralPath $m.Zip) -and ((Get-Item -LiteralPath $m.Zip).Length -gt 20000000)) {
                $dlOk = $true
            }
        }
        if (-not $dlOk) {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
                $wc = New-Object System.Net.WebClient
                $wc.Headers.Add("User-Agent", "WotB-RAGE-Builder/1.0")
                $wc.DownloadFile($m.Url, $m.Zip)
                $wc.Dispose()
                if ((Test-Path -LiteralPath $m.Zip) -and ((Get-Item -LiteralPath $m.Zip).Length -gt 20000000)) {
                    $dlOk = $true
                }
            } catch {
                Write-Host "[WARN] Download failed for $($m.Name): $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
        if ($dlOk) {
            try {
                Write-Host "[RAGE] Extracting $($m.Name) into tools\w64devkit..." -ForegroundColor Cyan
                if (Test-Path -LiteralPath $DevkitDir) {
                    Remove-Item -LiteralPath $DevkitDir -Recurse -Force -ErrorAction SilentlyContinue
                }
                New-Item -ItemType Directory -Path $DevkitDir -Force | Out-Null
                Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
                [System.IO.Compression.ZipFile]::ExtractToDirectory($m.Zip, $DevkitDir)
                Remove-Item -LiteralPath $m.Zip -Force -ErrorAction SilentlyContinue
                $nested = Get-ChildItem -LiteralPath $DevkitDir -Directory | Where-Object { $_.Name -like "llvm-mingw-*" } | Select-Object -First 1
                if ($null -ne $nested) {
                    Get-ChildItem -LiteralPath $nested.FullName | Move-Item -Destination $DevkitDir -Force
                    Remove-Item -LiteralPath $nested.FullName -Force -ErrorAction SilentlyContinue
                }
                $found = Find-CppCompiler
                if ($null -ne $found) {
                    return $found
                }
            } catch {
                Write-Host "[WARN] Extraction failed for $($m.Name): $($_.Exception.Message)" -ForegroundColor Yellow
                Remove-Item -LiteralPath $m.Zip -Force -ErrorAction SilentlyContinue
            }
        }
    }
    throw "Could not find or download a C++20 compiler (w64devkit / llvm-mingw / MSVC)."
}

$compiler = Find-CppCompiler
if ($null -eq $compiler) {
    $compiler = Download-PortableCompiler
}

$cppFiles = @(
    (Join-Path $RageSrcDir "rage_euphoria.cpp"),
    (Join-Path $RageSrcDir "rage_vehicles.cpp"),
    (Join-Path $RageSrcDir "rage_destruction.cpp"),
    (Join-Path $RageSrcDir "rage_world_brain.cpp"),
    (Join-Path $RageSrcDir "rage3d_engine.cpp"),
    (Join-Path $RageSrcDir "rage_gdextension.cpp")
)

$missingSrc = $cppFiles | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) }
if ($missingSrc.Count -gt 0) {
    Write-Host "[RAGE] Toolchain ready ($($compiler.Path)). C++ source files not present yet; skipping DLL compile." -ForegroundColor Yellow
    exit 0
}

Write-Host "[RAGE] Compiling libwotb_rage.windows.x86_64.dll via $($compiler.Kind) ($($compiler.Path))..." -ForegroundColor Cyan
if ($compiler.Kind -eq "gcc") {
    $binFolder = Split-Path -Parent $compiler.Path
    $env:PATH = "$binFolder;$env:PATH"
    $gccArgs = @(
        "-std=c++20", "-O3", "-Wall", "-Wextra", "-Wno-unused-parameter",
        "-shared", "-static", "-static-libgcc", "-static-libstdc++",
        "-I`"$IncludeDir`"", "-I`"$RageSrcDir`""
    ) + ($cppFiles | ForEach-Object { "`"$_`"" }) + @("-o", "`"$OutDll`"")
    $pBuild = Start-Process -FilePath $compiler.Path -ArgumentList ($gccArgs -join " ") -Wait -PassThru -NoNewWindow
    if ($pBuild.ExitCode -ne 0) {
        throw "C++ build failed with exit code $($pBuild.ExitCode)."
    }
} else {
    $vcvars = Join-Path $compiler.VsPath "VC\Auxiliary\Build\vcvars64.bat"
    if (-not (Test-Path -LiteralPath $vcvars -PathType Leaf)) {
        throw "vcvars64.bat not found at $vcvars"
    }
    $objDir = Join-Path $RageSrcDir "build"
    New-Item -ItemType Directory -Path $objDir -Force | Out-Null
    $srcStr = ($cppFiles | ForEach-Object { "`"$_`"" }) -join " "
    $cmdLine = "`"`"$vcvars`" && cl.exe /nologo /std:c++20 /O2 /LD /EHsc /I`"$IncludeDir`" /I`"$RageSrcDir`" /Fo`"$objDir\\`" $srcStr /Fe`"$OutDll`"`""
    $pBuild = Start-Process -FilePath "cmd.exe" -ArgumentList "/c $cmdLine" -Wait -PassThru -NoNewWindow
    if ($pBuild.ExitCode -ne 0) {
        throw "MSVC build failed with exit code $($pBuild.ExitCode)."
    }
}

if (-not (Test-Path -LiteralPath $OutDll -PathType Leaf)) {
    throw "Expected output DLL missing: $OutDll"
}
$dllSize = (Get-Item -LiteralPath $OutDll).Length
Write-Host "[RAGE] Built $OutDll ($dllSize bytes)" -ForegroundColor Green
exit 0
