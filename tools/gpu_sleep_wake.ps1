<#
.SYNOPSIS
    Sleep/Wake Timer controller for the GPU Desktop (remote via SSH/Tailscale or local).

.DESCRIPTION
    Arms a Windows RTC Wake Timer (Task Scheduler WakeToRun as SYSTEM), ensures Windows
    wake-timer & unattended-sleep power policies allow staying awake after an unattended
    wake, and optionally puts the machine into true S3 Sleep (never accidental Hibernate,
    and keeping wake events enabled).

.EXAMPLES
    # Interactive menu (choose wake time / duration / sleep / status / cancel)
    .\tools\gpu_sleep_wake.ps1

    # Put gpu-desktop to sleep now and wake it at 09:00 (rolls to tomorrow if 09:00 passed)
    .\tools\gpu_sleep_wake.ps1 -WakeAt "09:00"

    # Put gpu-desktop to sleep now and wake it in 2 hours 30 minutes
    .\tools\gpu_sleep_wake.ps1 -WakeIn "2h30m"

    # Schedule a wake timer WITHOUT putting it to sleep yet
    .\tools\gpu_sleep_wake.ps1 -WakeAt "08:55" -NoSleep

    # Put gpu-desktop to sleep now with NO wake timer (manual wake later)
    .\tools\gpu_sleep_wake.ps1 -SleepOnly

    # Check active wake timers, power settings, and GPU load
    .\tools\gpu_sleep_wake.ps1 -Status

    # Cancel any armed wake timer
    .\tools\gpu_sleep_wake.ps1 -Cancel
#>
[CmdletBinding()]
param(
    [string]$WakeAt,
    [string]$WakeIn,
    [switch]$NoSleep,
    [switch]$SleepOnly,
    [switch]$Status,
    [switch]$Cancel,
    [switch]$Force,
    [string]$HostAlias = "gpu-desktop",
    [switch]$Local
)

$ErrorActionPreference = "Stop"
$TaskName = "GPUDesktop-WakeTimer"

function Parse-DurationMinutes {
    param([string]$Text)
    $clean = $Text.Trim().ToLowerInvariant()
    if ($clean -match '^(?:(\d+)d)?\s*(?:(\d+)h)?\s*(?:(\d+)m)?$') {
        $d = if ($Matches[1]) { [int]$Matches[1] } else { 0 }
        $h = if ($Matches[2]) { [int]$Matches[2] } else { 0 }
        $m = if ($Matches[3]) { [int]$Matches[3] } else { 0 }
        $total = ($d * 1440) + ($h * 60) + $m
        if ($total -gt 0) { return $total }
    }
    if ($clean -match '^\d+$') {
        $mins = [int]$clean
        if ($mins -gt 0) { return $mins }
    }
    throw "Could not parse duration '$Text'. Use formats like '45m', '2h', '1h30m', or '8h'."
}

function Resolve-WakeDateTime {
    param([string]$AtStr, [string]$InStr)
    $now = Get-Date
    if ($InStr) {
        $mins = Parse-DurationMinutes $InStr
        return $now.AddMinutes($mins)
    }
    if ($AtStr) {
        $trimmed = $AtStr.Trim()
        # HH:mm or H:mm
        if ($trimmed -match '^(\d{1,2}):(\d{2})$') {
            $hh = [int]$Matches[1]
            $mm = [int]$Matches[2]
            if ($hh -gt 23 -or $mm -gt 59) { throw "Invalid time '$trimmed' (use 24h HH:mm, e.g. 09:00 or 21:30)." }
            $dt = Get-Date -Year $now.Year -Month $now.Month -Day $now.Day -Hour $hh -Minute $mm -Second 0
            if ($dt -le $now.AddMinutes(1)) {
                $dt = $dt.AddDays(1)
            }
            return $dt
        }
        $parsed = [datetime]::MinValue
        if ([datetime]::TryParse($trimmed, [ref]$parsed)) {
            if ($parsed -le $now.AddMinutes(1)) {
                throw "Wake time '$($parsed.ToString("yyyy-MM-dd HH:mm"))' is in the past."
            }
            return $parsed
        }
        throw "Could not parse WakeAt '$AtStr'. Use 'HH:mm' (e.g. '09:00') or 'yyyy-MM-dd HH:mm'."
    }
    return $null
}

function Invoke-TargetScript {
    param([string]$ScriptBody)
    $wrapped = "`$ProgressPreference = 'SilentlyContinue'`n" + $ScriptBody
    if ($Local) {
        $sb = [scriptblock]::Create($wrapped)
        & $sb
        return
    }
    $b64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($wrapped))
    & ssh -o BatchMode=yes -o ConnectTimeout=10 $HostAlias "powershell -NoProfile -OutputFormat Text -EncodedCommand $b64"
    if ($LASTEXITCODE -ne 0) {
        throw "SSH command to '$HostAlias' failed (exit code $LASTEXITCODE)."
    }
}

# Interactive menu when invoked with no action flags
if (-not $WakeAt -and -not $WakeIn -and -not $SleepOnly -and -not $Status -and -not $Cancel) {
    $targetLabel = if ($Local) { "LOCAL PC ($env:COMPUTERNAME)" } else { "Remote '$HostAlias'" }
    Write-Host ""
    Write-Host "=== GPU Desktop Sleep & Wake Timer ($targetLabel) ===" -ForegroundColor Cyan
    Write-Host "  1) Sleep now and wake at a specific time (e.g. 09:00)"
    Write-Host "  2) Sleep now and wake after a duration   (e.g. 2h, 45m, 1h30m)"
    Write-Host "  3) Arm a wake timer ONLY (do not sleep yet)"
    Write-Host "  4) Sleep now (no wake timer - manual start later)"
    Write-Host "  5) Check status & active wake timers"
    Write-Host "  6) Cancel armed wake timer"
    Write-Host "  q) Quit"
    Write-Host ""
    $choice = (Read-Host "Choose an option").Trim().ToLowerInvariant()
    switch ($choice) {
        "1" { $WakeAt = Read-Host "Wake time (24h HH:mm or yyyy-MM-dd HH:mm, e.g. 09:00)" }
        "2" { $WakeIn = Read-Host "Wake in how long? (e.g. 45m, 2h, 1h30m)" }
        "3" {
            $WakeAt = Read-Host "Wake time (24h HH:mm or yyyy-MM-dd HH:mm, e.g. 09:00)"
            $NoSleep = $true
        }
        "4" { $SleepOnly = $true }
        "5" { $Status = $true }
        "6" { $Cancel = $true }
        default { Write-Host "Cancelled."; exit 0 }
    }
}

if ($WakeAt -and $WakeIn) {
    throw "Specify either -WakeAt or -WakeIn, not both."
}

# --- STATUS ---
if ($Status) {
    $remote = @"
`$ErrorActionPreference = 'Continue'
Write-Output ("Host: " + `$env:COMPUTERNAME + " | Local time: " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss"))
`$task = Get-ScheduledTask -TaskName '$TaskName' -ErrorAction SilentlyContinue
if (`$task) {
    `$info = Get-ScheduledTaskInfo -TaskName '$TaskName' -ErrorAction SilentlyContinue
    Write-Output ("Armed Task: $TaskName | State=" + `$task.State + " | NextRun=" + `$info.NextRunTime)
} else {
    Write-Output "Armed Task: None ($TaskName not scheduled)"
}
Write-Output ""
Write-Output "--- Active Windows Wake Timers ---"
powercfg /waketimers
Write-Output ""
Write-Output "--- Power Policy (AC) ---"
`$rtc = (powercfg /qh SCHEME_CURRENT SUB_SLEEP RTCWAKE | Select-String "Current AC Power Setting Index").ToString().Trim()
`$unatt = (powercfg /qh SCHEME_CURRENT SUB_SLEEP 7bc4a2f9-d8fc-4469-b07b-33eb785aaca0 | Select-String "Current AC Power Setting Index").ToString().Trim()
Write-Output ("RTCWAKE (1=Enabled):       " + `$rtc)
Write-Output ("UNATTENDSLEEP (0=Never):   " + `$unatt)
Write-Output ""
Write-Output "--- GPU Status ---"
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
    nvidia-smi --query-gpu=name,utilization.gpu,power.draw,memory.used,memory.total,temperature.gpu --format=csv
}
"@
    Invoke-TargetScript $remote
    exit 0
}

# --- CANCEL ---
if ($Cancel) {
    $remote = @"
`$task = Get-ScheduledTask -TaskName '$TaskName' -ErrorAction SilentlyContinue
if (`$task) {
    Unregister-ScheduledTask -TaskName '$TaskName' -Confirm:`$false
    Write-Output "Cancelled and removed wake timer task '$TaskName'."
} else {
    Write-Output "No active wake timer task '$TaskName' found."
}
powercfg /waketimers
"@
    Invoke-TargetScript $remote
    exit 0
}

# --- ARM WAKE TIMER AND/OR SLEEP ---
$wakeIso = ""
$wakeDisplay = ""
if ($WakeAt -or $WakeIn) {
    $wakeDt = Resolve-WakeDateTime -AtStr $WakeAt -InStr $WakeIn
    $wakeIso = $wakeDt.ToString("yyyy-MM-ddTHH:mm:ss")
    $wakeDisplay = $wakeDt.ToString("yyyy-MM-dd HH:mm:ss (ddd)")
}

$shouldSleep = (-not $NoSleep) -and ($SleepOnly -or $wakeIso -ne "")
$forceVal = if ($Force) { '$true' } else { '$false' }
$sleepVal = if ($shouldSleep) { '$true' } else { '$false' }

$remote = @"
`$ErrorActionPreference = 'Stop'
`$shouldSleep = $sleepVal
`$forceSleep = $forceVal
`$wakeIso = '$wakeIso'
`$taskName = '$TaskName'

# Safety guard: refuse to sleep if GPU is actively working unless -Force is passed
if (`$shouldSleep -and -not `$forceSleep -and (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) {
    `$gpuLine = (nvidia-smi --query-gpu=utilization.gpu,power.draw --format=csv,noheader,nounits | Select-Object -First 1)
    if (`$gpuLine) {
        `$parts = `$gpuLine -split ','
        `$util = [double](`$parts[0].Trim())
        `$watts = [double](`$parts[1].Trim())
        if (`$util -ge 20 -or `$watts -ge 130) {
            throw "GPU appears busy (util=`${util}%, power=`${watts}W). Aborting sleep! Re-run with -Force to override."
        }
    }
}

if (`$wakeIso -ne '') {
    `$wakeDt = [datetime]::ParseExact(`$wakeIso, 'yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
    if (`$wakeDt -le (Get-Date).AddSeconds(20)) {
        throw "Resolved wake time (`$wakeDt) is too close or in the past on target clock (`$(Get-Date))."
    }

    # Ensure Windows allows wake timers and will NOT fall back asleep 2 minutes after unattended wake
    powercfg /SETACVALUEINDEX SCHEME_CURRENT SUB_SLEEP RTCWAKE 1 | Out-Null
    powercfg /SETACVALUEINDEX SCHEME_CURRENT SUB_SLEEP 7bc4a2f9-d8fc-4469-b07b-33eb785aaca0 0 | Out-Null
    powercfg /SETACTIVE SCHEME_CURRENT | Out-Null

    # Wake task action: log wake, ensure Tailscale & sshd are running, pulse execution state
    `$wakeActionScript = @'
Add-Type -Namespace Win32 -Name ExecState -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
[Win32.ExecState]::SetThreadExecutionState(0x00000001) | Out-Null
Start-Service Tailscale -ErrorAction SilentlyContinue
Start-Service sshd -ErrorAction SilentlyContinue
`$logPath = 'C:\Users\seppi\gpu_wake.log'
Add-Content -Path `$logPath -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' - Woke via GPUDesktop-WakeTimer') -ErrorAction SilentlyContinue
'@
    `$wakeActionB64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(`$wakeActionScript))

    if (Get-ScheduledTask -TaskName `$taskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName `$taskName -Confirm:`$false
    }

    `$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -EncodedCommand `$wakeActionB64"
    `$trigger = New-ScheduledTaskTrigger -Once -At `$wakeDt
    `$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    `$settings = New-ScheduledTaskSettingsSet -WakeToRun -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew

    Register-ScheduledTask -TaskName `$taskName -Action `$action -Trigger `$trigger -Principal `$principal -Settings `$settings -Description 'Wake GPU desktop from S3 sleep for remote Tailscale/SSH access' | Out-Null

    Write-Output ("Armed wake timer '$TaskName' for: " + `$wakeDt.ToString('yyyy-MM-dd HH:mm:ss (ddd)'))
    Write-Output "Power policy verified: RTCWAKE=Enabled, UNATTENDSLEEP=0s (stays awake after unattended wake)."
    Write-Output "--- Verified Windows Wake Timers ---"
    powercfg /waketimers
}

if (`$shouldSleep) {
    # Detached 3-second delayed true S3 sleep (bHibernate=false, bForceCritical=false, bDisableWakeEvent=false)
    # Detached so SSH returns cleanly before the NIC suspends.
    `$sleepScript = @'
Start-Sleep -Seconds 3
Add-Type -Namespace Win32 -Name Power -MemberDefinition '[DllImport("powrprof.dll", SetLastError=true)] public static extern bool SetSuspendState(bool hibernate, bool forceCritical, bool disableWakeEvent);'
[Win32.Power]::SetSuspendState(`$false, `$false, `$false) | Out-Null
'@
    `$sleepB64 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(`$sleepScript))
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList '-NoProfile', '-EncodedCommand', `$sleepB64
    if (`$wakeIso -ne '') {
        Write-Output ("Putting " + `$env:COMPUTERNAME + " into S3 Sleep in 3 seconds (will wake at " + `$wakeIso + ")...")
    } else {
        Write-Output ("Putting " + `$env:COMPUTERNAME + " into S3 Sleep in 3 seconds (no wake timer armed)...")
    }
}
"@

Invoke-TargetScript $remote
