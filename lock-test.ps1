<#
.SYNOPSIS
  Proves your PC keeps working while locked. Logs a tick every 20 s, checks the network,
  and every 2 min runs a real Claude Code call (if the claude CLI is installed).
  At the end it reads the Windows power log to confirm the PC never slept.

.EXAMPLE
  .\lock-test.ps1                 # 25 minutes, then press Win+L and walk away
  .\lock-test.ps1 -Minutes 40 -NoAI
#>
param(
    [int]$Minutes = 25,
    [switch]$NoAI,
    [string]$Url = 'https://api.anthropic.com/',
    [string]$Log = (Join-Path $PSScriptRoot ("lock-test-{0:yyyyMMdd-HHmm}.log" -f (Get-Date)))
)

function Write-Log($msg, $color = 'Gray') {
    $line = "{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $msg
    Add-Content -Path $Log -Value $line; Write-Host $line -ForegroundColor $color
}

function Test-Net {
    try { $r = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec 15 -UseBasicParsing; "net=ok($($r.StatusCode))" }
    catch {
        $resp = $_.Exception.Response
        if ($resp) { "net=ok($([int]$resp.StatusCode))" }   # any HTTP answer means the network works
        else { "net=FAIL" }
    }
}

$claude = if ($NoAI) { $null } else { Get-Command claude.cmd, claude.exe, claude -ErrorAction SilentlyContinue | Select-Object -First 1 }
$start = Get-Date; $end = $start.AddMinutes($Minutes); $last = $start; $nextAi = $start
$tick = 0; $gaps = 0; $netFail = 0; $aiOk = 0; $aiFail = 0; $lockedTicks = 0

Write-Host "`n  Lock test for $Minutes min. Log: $Log" -ForegroundColor Cyan
Write-Host '  Plug in the charger (unless you are testing battery), then press Win+L and leave the PC alone.' -ForegroundColor Cyan
if (-not $claude -and -not $NoAI) { Write-Host '  claude CLI not found: running ticks and network checks only.' -ForegroundColor Yellow }
Write-Log "START minutes=$Minutes ai=$([bool]$claude)"

while ((Get-Date) -lt $end) {
    $tick++
    $now = Get-Date; $gap = [math]::Round(($now - $last).TotalSeconds, 1); $last = $now
    $locked = [bool](Get-Process LogonUI -ErrorAction SilentlyContinue); if ($locked) { $lockedTicks++ }
    $b = Get-CimInstance -Namespace root/wmi -ClassName BatteryStatus -ErrorAction SilentlyContinue | Select-Object -First 1
    $ac = if ($b) { [bool]$b.PowerOnline } else { $true }
    $net = Test-Net; if ($net -like '*FAIL*') { $netFail++ }
    $flag = ''; if ($gap -gt 45) { $gaps++; $flag = '  <<< GAP: the PC was not running' }
    Write-Log ("tick={0} gap={1}s locked={2} plugged={3} {4}{5}" -f $tick, $gap, $locked, $ac, $net, $flag) $(if ($flag) { 'Red' } else { 'Gray' })

    if ($claude -and $now -ge $nextAi) {
        $nextAi = $now.AddMinutes(2); $t0 = Get-Date
        $job = Start-Job { param($exe, $n) & $exe -p "Reply with exactly: progress $n" --model haiku 2>&1 | Out-String } -ArgumentList $claude.Source, $tick
        if (Wait-Job $job -Timeout 150) { $out = ((Receive-Job $job) -join ' ').Trim() -replace '\s+', ' ' } else { Stop-Job $job; $out = 'TIMEOUT' }
        Remove-Job $job -Force
        if ($out -match "progress $tick") { $aiOk++ } else { $aiFail++ }
        Write-Log ("AI step={0} took={1}s answer='{2}'" -f $tick, [math]::Round(((Get-Date) - $t0).TotalSeconds, 1), $out)
        $last = Get-Date
    }
    Start-Sleep -Seconds 20
}
Write-Log 'END'

# Did Windows actually sleep? Modern Standby logs 506 (enter) / 507 (exit, with SleepEntered).
$slept = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 507; StartTime = $start } -ErrorAction SilentlyContinue |
    Where-Object { $d = @{}; ([xml]$_.ToXml()).Event.EventData.Data | ForEach-Object { $d[$_.Name] = $_.'#text' }; $d.SleepEntered -eq 'true' -and [double]$d.SleepDurationInUs -gt 0 })

$pass = ($gaps -eq 0) -and ($netFail -eq 0) -and ($aiFail -eq 0) -and ($slept.Count -eq 0) -and ($lockedTicks -gt 0)
Write-Host ''
Write-Log ("RESULT {0}: locked for {1} of {2} ticks, gaps={3}, network failures={4}, AI ok={5} failed={6}, sleeps in power log={7}" -f `
    $(if ($pass) { 'PASS' } else { 'FAIL' }), $lockedTicks, $tick, $gaps, $netFail, $aiOk, $aiFail, $slept.Count) $(if ($pass) { 'Green' } else { 'Red' })
if ($lockedTicks -eq 0) { Write-Host '  The PC was never locked during the test. Press Win+L next time.' -ForegroundColor Yellow }
if ($slept.Count) { Write-Host '  Windows slept while the test ran (a sleep still running when the test ended shows up only after you wake the PC).' -ForegroundColor Yellow }
