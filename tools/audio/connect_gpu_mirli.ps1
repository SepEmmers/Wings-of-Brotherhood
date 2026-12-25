<#
.SYNOPSIS
    Connects this laptop to Mirli running on the GPU desktop (192.168.68.63)
    via an encrypted SSH local port-forward (127.0.0.1:17494 -> gpu-desktop:127.0.0.1:17494).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\audio\connect_gpu_mirli.ps1
    powershell -ExecutionPolicy Bypass -File tools\audio\connect_gpu_mirli.ps1 -CheckOnly
    powershell -ExecutionPolicy Bypass -File tools\audio\connect_gpu_mirli.ps1 -StopTunnel
#>
[CmdletBinding()]
param(
    [string]$SshHost = "gpu-desktop",
    [string]$TunnelHost = "gpu-mirli-tunnel",
    [int]$LocalPort = 17494,
    [switch]$StartMirli,
    [switch]$CheckOnly,
    [switch]$StopTunnel
)

$ErrorActionPreference = "Stop"

function Test-LocalPortOpen([int]$Port) {
    $c = New-Object System.Net.Sockets.TcpClient
    try {
        $ar = $c.BeginConnect("127.0.0.1", $Port, $null, $null)
        $ok = $ar.AsyncWaitHandle.WaitOne(500, $false) -and $c.Connected
        return $ok
    } catch {
        return $false
    } finally {
        $c.Close()
    }
}

if ($StopTunnel) {
    $procs = Get-CimInstance Win32_Process | Where-Object {
        $_.Name -eq "ssh.exe" -and $_.CommandLine -match $TunnelHost
    }
    if ($procs) {
        $procs | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
        Write-Host "Stopped Mirli SSH tunnel." -ForegroundColor Yellow
    } else {
        Write-Host "No active Mirli SSH tunnel found." -ForegroundColor Gray
    }
    exit 0
}

Write-Host "[1/3] Testing SSH connectivity to $SshHost..." -ForegroundColor Cyan
$sshCheck = ssh -o BatchMode=yes -o ConnectTimeout=5 $SshHost "echo SSH_OK; hostname" 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "SSH connection to $SshHost failed:" -ForegroundColor Red
    Write-Host $sshCheck -ForegroundColor Red
    Write-Host ""
    Write-Host "Run tools\audio\setup_gpu_desktop.ps1 in an Administrator PowerShell on the GPU desktop first." -ForegroundColor Yellow
    exit 1
}
Write-Host "      Connected: $($sshCheck -join ' ')" -ForegroundColor Green

Write-Host "[2/3] Ensuring SSH tunnel 127.0.0.1:$LocalPort -> ${SshHost}:127.0.0.1:$LocalPort..." -ForegroundColor Cyan
if (-not (Test-LocalPortOpen $LocalPort)) {
    if ($CheckOnly) {
        Write-Host "      Tunnel is NOT running (CheckOnly mode)." -ForegroundColor Yellow
        exit 2
    }
    Start-Process -FilePath "ssh" -ArgumentList @("-N", "-o", "BatchMode=yes", $TunnelHost) -WindowStyle Hidden
    $deadline = (Get-Date).AddSeconds(8)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 300
        if (Test-LocalPortOpen $LocalPort) { break }
    }
    if (-not (Test-LocalPortOpen $LocalPort)) {
        Write-Host "      Failed to establish local port forward on $LocalPort." -ForegroundColor Red
        exit 1
    }
    Write-Host "      SSH tunnel established in background." -ForegroundColor Green
} else {
    Write-Host "      Local port $LocalPort already forwarded." -ForegroundColor Green
}

Write-Host "[3/3] Checking Mirli API health at http://127.0.0.1:$LocalPort..." -ForegroundColor Cyan
$mirliReady = $false
try {
    $null = Invoke-RestMethod -Uri "http://127.0.0.1:$LocalPort/api/health" -TimeoutSec 3
    $mirliReady = $true
} catch {
    $mirliReady = $false
}

if (-not $mirliReady -and $StartMirli) {
    Write-Host "      Mirli not running on $SshHost; starting detached Mirli server via Win32_Process..." -ForegroundColor Cyan
    ssh -o BatchMode=yes $SshHost "Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = 'cmd.exe /c cd /d C:\Users\seppi\mirli-server && node server\dist\cli.js > C:\Users\seppi\.mirli\server.log 2>&1'; CurrentDirectory = 'C:\Users\seppi\mirli-server' } | Out-Null" | Out-Null
    $deadline = (Get-Date).AddSeconds(20)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 700
        try {
            $null = Invoke-RestMethod -Uri "http://127.0.0.1:$LocalPort/api/health" -TimeoutSec 2
            $mirliReady = $true
            break
        } catch {}
    }
}

try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:$LocalPort/api/health" -TimeoutSec 5
    $models = Invoke-RestMethod -Uri "http://127.0.0.1:$LocalPort/api/models" -TimeoutSec 5
    $sfxModels = $models | Where-Object { $_.category -eq "sfx" -or $_.id -match "stable-audio" }
    Write-Host "      Mirli API is ONLINE! (device=$($health.device), $($models.Count) catalog models)" -ForegroundColor Green
    $sfxModels | Select-Object id, status, vram_estimate_mb | Format-Table -AutoSize
} catch {
    Write-Host "      SSH tunnel is UP, but Mirli is not responding on port $LocalPort on $SshHost yet." -ForegroundColor Yellow
    Write-Host "      Re-run with -StartMirli to launch Mirli remotely on the GPU desktop." -ForegroundColor Yellow
    exit 3
}
