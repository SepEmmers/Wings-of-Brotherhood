<#
.SYNOPSIS
    One-time bootstrap script to run on the Windows GPU Desktop (192.168.68.63).
    Enables Windows OpenSSH Server (LAN-only), authorizes the laptop's ed25519 key,
    and reports GPU / VRAM info so the laptop can tunnel to Mirli securely.

.NOTES
    Run in an Elevated (Administrator) PowerShell window on the GPU desktop.
#>
[CmdletBinding()]
param(
    [string]$AuthorizedPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKHtVO9ZL+cvf5vAjN69RDesBq2Q/uoWIf1tpAJl1tDE cyber101",
    [string]$LanSubnet = "192.168.68.0/22"
)

$ErrorActionPreference = "Stop"

# Verify Administrator
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "Please run this script in an Administrator PowerShell window."
    exit 1
}

Write-Host "[1/5] Ensuring Windows OpenSSH Server is installed..." -ForegroundColor Cyan
$cap = Get-WindowsCapability -Online | Where-Object Name -like 'OpenSSH.Server*'
if ($cap.State -ne 'Installed') {
    Add-WindowsCapability -Online -Name $cap.Name | Out-Null
    Write-Host "      Installed $($cap.Name)" -ForegroundColor Green
} else {
    Write-Host "      OpenSSH Server already installed." -ForegroundColor Green
}

Write-Host "[2/5] Starting sshd service and setting PowerShell as default SSH shell..." -ForegroundColor Cyan
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
New-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name DefaultShell `
    -Value "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" `
    -PropertyType String -Force | Out-Null

Write-Host "[3/5] Configuring LAN-scoped Windows Firewall rule (TCP 22 for $LanSubnet)..." -ForegroundColor Cyan
$ruleName = "OpenSSH-Server-In-LAN-GPU"
$existingRule = Get-NetFirewallRule -Name $ruleName -ErrorAction SilentlyContinue
if ($existingRule) {
    Remove-NetFirewallRule -Name $ruleName
}
New-NetFirewallRule -Name $ruleName -DisplayName "OpenSSH Server (LAN GPU Tunnel)" `
    -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 `
    -Profile Any -RemoteAddress LocalSubnet,$LanSubnet | Out-Null

Write-Host "[4/5] Authorizing laptop SSH public key..." -ForegroundColor Cyan
# Standard user authorized_keys
$userSshDir = Join-Path $env:USERPROFILE ".ssh"
if (-not (Test-Path $userSshDir)) {
    New-Item -ItemType Directory -Path $userSshDir -Force | Out-Null
}
$userAuthKeys = Join-Path $userSshDir "authorized_keys"
$existingUserKeys = if (Test-Path $userAuthKeys) { Get-Content $userAuthKeys -Raw } else { "" }
if ($existingUserKeys -notmatch [regex]::Escape($AuthorizedPublicKey)) {
    Add-Content -Path $userAuthKeys -Value $AuthorizedPublicKey -Encoding utf8
}

# Administrators authorized_keys (required by Windows OpenSSH for admin users!)
$adminAuthKeys = "C:\ProgramData\ssh\administrators_authorized_keys"
if (-not (Test-Path "C:\ProgramData\ssh")) {
    New-Item -ItemType Directory -Path "C:\ProgramData\ssh" -Force | Out-Null
}
$existingAdminKeys = if (Test-Path $adminAuthKeys) { Get-Content $adminAuthKeys -Raw } else { "" }
if ($existingAdminKeys -notmatch [regex]::Escape($AuthorizedPublicKey)) {
    Add-Content -Path $adminAuthKeys -Value $AuthorizedPublicKey -Encoding utf8
}
# Strict ACLs required by Windows OpenSSH for administrators_authorized_keys
icacls.exe $adminAuthKeys /inheritance:r /grant "Administrators:F" /grant "SYSTEM:F" | Out-Null

Restart-Service sshd

Write-Host "[5/5] Checking GPU and system summary..." -ForegroundColor Cyan
$userName = $env:USERNAME
$ipList = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -like "192.168.*" }).IPAddress -join ", "
Write-Host ""
Write-Host "=====================================================" -ForegroundColor Green
Write-Host "  GPU DESKTOP SSH READY!" -ForegroundColor Green
Write-Host "  User : $userName" -ForegroundColor White
Write-Host "  IP   : $ipList" -ForegroundColor White
Write-Host "  Port : 22 (LAN $LanSubnet only)" -ForegroundColor White
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
    $gpuInfo = nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>$null
    Write-Host "  GPU  : $gpuInfo" -ForegroundColor Yellow
} else {
    $gpus = (Get-CimInstance Win32_VideoController | Select-Object -ExpandProperty Name) -join " | "
    Write-Host "  GPU  : $gpus" -ForegroundColor Yellow
}
Write-Host "=====================================================" -ForegroundColor Green
Write-Host "You can now return to your laptop — Antigravity will connect via 'ssh gpu-desktop', install/launch Mirli, and run the audio overhaul." -ForegroundColor Cyan
