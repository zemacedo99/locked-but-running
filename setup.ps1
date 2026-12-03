<#
.SYNOPSIS
  Keep AI agents (Claude Code, Codex, scripts...) running on Windows while the PC is locked or the lid is closed.

.DESCRIPTION
  Interactive menu by default. Every change backs up the original values first and can be undone with -Restore.
  Changes only the active power plan of this PC. No admin rights needed on a standard Windows install.

.EXAMPLE
  .\setup.ps1                       # menu
  .\setup.ps1 -Diagnose             # read-only report
  .\setup.ps1 -Preset PluggedIn     # stay awake when plugged in (locked, screen off)
  .\setup.ps1 -Preset Desk          # + lid closed while plugged in
  .\setup.ps1 -Preset Anywhere      # + lid closed on battery
  .\setup.ps1 -Restore              # put the original values back
#>
[CmdletBinding()]
param(
    [ValidateSet('PluggedIn', 'Desk', 'Anywhere')][string]$Preset,
    [switch]$Diagnose,
    [switch]$Restore,
    [switch]$Status
)

$ErrorActionPreference = 'Stop'
$BackupDir  = Join-Path $env:LOCALAPPDATA 'locked-but-running'
$BackupFile = Join-Path $BackupDir 'original-settings.json'

# The three settings this tool can change. Value 0 = Never (sleep) / Do nothing (lid).
$Settings = [ordered]@{
    SleepAC = @{ Sub = 'SUB_SLEEP';   Set = 'STANDBYIDLE'; Mode = 'AC'; Label = 'Sleep after, plugged in' }
    LidAC   = @{ Sub = 'SUB_BUTTONS'; Set = 'LIDACTION';   Mode = 'AC'; Label = 'Lid close, plugged in' }
    LidDC   = @{ Sub = 'SUB_BUTTONS'; Set = 'LIDACTION';   Mode = 'DC'; Label = 'Lid close, on battery' }
}
$Presets = @{
    PluggedIn = @('SleepAC')
    Desk      = @('SleepAC', 'LidAC')
    Anywhere  = @('SleepAC', 'LidAC', 'LidDC')
}
$LidNames = @{ 0 = 'Do nothing'; 1 = 'Sleep'; 2 = 'Hibernate'; 3 = 'Shut down' }

# ---------- helpers ----------

function Get-PowerValue([string]$Key) {
    $s = $Settings[$Key]
    # The last two hex values printed are always "current AC" then "current DC" (works in any Windows language).
    $hex = @(powercfg /qh SCHEME_CURRENT $s.Sub $s.Set | Select-String '0x([0-9a-fA-F]{8})\s*$' |
        ForEach-Object { [Convert]::ToInt64($_.Matches[0].Groups[1].Value, 16) })
    if ($hex.Count -lt 2) { throw "Could not read $($s.Label) from powercfg." }
    if ($s.Mode -eq 'AC') { $hex[-2] } else { $hex[-1] }
}

function Set-PowerValue([string]$Key, [long]$Value) {
    $s = $Settings[$Key]
    $verb = if ($s.Mode -eq 'AC') { '/setacvalueindex' } else { '/setdcvalueindex' }
    powercfg $verb SCHEME_CURRENT $s.Sub $s.Set $Value
    if ($LASTEXITCODE -ne 0) { throw "powercfg could not change $($s.Label). A managed policy may block it." }
}

function Format-Value([string]$Key, [long]$v) {
    if ($Key -like 'Lid*') { if ($LidNames.ContainsKey([int]$v)) { $LidNames[[int]$v] } else { "$v" } }
    elseif ($v -eq 0) { 'Never' }
    elseif ($v % 60 -eq 0) { "$($v / 60) min" }
    else { "$v s" }
}

function Get-OnAC {
    $b = Get-CimInstance -Namespace root/wmi -ClassName BatteryStatus -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $b) { return $true }   # desktop PC, no battery
    [bool]$b.PowerOnline
}

function Test-ModernStandby {
    # The first paragraph of "powercfg /a" lists the available states (any language).
    $available = @(); foreach ($l in powercfg /a) { if (-not $l.Trim() -and $available) { break }; $available += $l }
    [bool]($available -match 'S0')
}

function Test-ManagedPolicy {
    foreach ($p in 'HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings', 'HKCU:\SOFTWARE\Policies\Microsoft\Power\PowerSettings') {
        if (Test-Path $p) { return $true }
    }
    $false
}

function Save-Backup {
    if (Test-Path $BackupFile) { return }   # keep the very first originals, never overwrite them
    New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
    $data = [ordered]@{ saved = (Get-Date).ToString('s'); computer = $env:COMPUTERNAME; scheme = (powercfg /getactivescheme) -join ' ' }
    foreach ($k in $Settings.Keys) { $data[$k] = Get-PowerValue $k }
    $data | ConvertTo-Json | Set-Content -Path $BackupFile -Encoding UTF8
    Write-Host "  Original values saved to $BackupFile" -ForegroundColor DarkGray
}

function Apply-Keys([string[]]$Keys) {
    if (Test-ManagedPolicy) { Write-Host '  Note: your organisation manages some power settings. If a change does not stick, ask IT.' -ForegroundColor Yellow }
    Save-Backup
    foreach ($k in $Keys) {
        $before = Get-PowerValue $k
        Set-PowerValue $k 0
        Write-Host ("  {0,-26} {1} -> {2}" -f $Settings[$k].Label, (Format-Value $k $before), (Format-Value $k 0)) -ForegroundColor Green
    }
    powercfg /setactive SCHEME_CURRENT
    Write-Host '  Done. Screen lock, display timeout and battery sleep are unchanged.' -ForegroundColor Green
    if ($Keys -contains 'LidDC') {
        Write-Host '  Careful: a closed laptop on battery can now keep running in a bag (heat, drain).' -ForegroundColor Yellow
        Write-Host '  Use Start > Power > Sleep before you pack it.' -ForegroundColor Yellow
    }
}

function Invoke-Restore {
    if (-not (Test-Path $BackupFile)) { Write-Host '  No backup found: nothing was changed by this tool on this PC.' -ForegroundColor Yellow; return }
    $b = Get-Content $BackupFile -Raw | ConvertFrom-Json
    foreach ($k in $Settings.Keys) {
        Set-PowerValue $k ([long]$b.$k)
        Write-Host ("  {0,-26} restored to {1}" -f $Settings[$k].Label, (Format-Value $k ([long]$b.$k))) -ForegroundColor Green
    }
    powercfg /setactive SCHEME_CURRENT
    Remove-Item $BackupFile
    Write-Host '  Original settings are back.' -ForegroundColor Green
}

function Show-Status {
    $ms = Test-ModernStandby
    Write-Host ("  Modern Standby: {0}   Power: {1}   Plan: {2}" -f $(if ($ms) { 'yes' } else { 'no' }),
        $(if (Get-OnAC) { 'plugged in' } else { 'battery' }),
        ((powercfg /getactivescheme) -replace '.*\((.*)\).*', '$1'))
    foreach ($k in $Settings.Keys) {
        Write-Host ("    {0,-26} {1}" -f $Settings[$k].Label, (Format-Value $k (Get-PowerValue $k)))
    }
    if (Test-Path $BackupFile) { Write-Host '    (originals backed up, restore available)' -ForegroundColor DarkGray }
}

# ---------- diagnose ----------

$Reasons = @{ 1 = 'power button'; 4 = 'user input'; 12 = 'idle timeout'; 15 = 'lid closed'; 28 = 'plugged/unplugged'; 31 = 'keyboard'; 32 = 'mouse' }

function Get-StandbySessions([datetime]$Since) {
    $events = Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 506, 507; StartTime = $Since } -ErrorAction SilentlyContinue | Sort-Object TimeCreated
    $open = $null
    foreach ($e in $events) {
        $d = @{}; ([xml]$e.ToXml()).Event.EventData.Data | ForEach-Object { $d[$_.Name] = $_.'#text' }
        if ($e.Id -eq 506) { $open = @{ Start = $e.TimeCreated; Reason = [int64]$d.Reason; Lid = $d.LidOpenState } }
        elseif ($open) {
            [pscustomobject]@{
                Start = $open.Start; End = $e.TimeCreated
                Why   = $(if ($Reasons.ContainsKey([int]($open.Reason -band 0xFFFF))) { $Reasons[[int]($open.Reason -band 0xFFFF)] } else { "code $($open.Reason)" })
                Lid   = $(if ($open.Lid -eq 'true') { 'open' } else { 'closed' })
                Power = $(if ($d.PowerStateAc -eq 'true') { 'AC' } else { 'battery' })
                Slept = ($d.SleepEntered -eq 'true') -and ([double]$d.SleepDurationInUs -gt 0)
                Min   = [math]::Round(($e.TimeCreated - $open.Start).TotalMinutes, 1)
            }
            $open = $null
        }
    }
}

function Get-ClaudeStalls([datetime]$Since, [int]$MinGap = 8) {
    $root = Join-Path $env:USERPROFILE '.claude\projects'
    if (-not (Test-Path $root)) { return }
    Get-ChildItem $root -Recurse -Filter *.jsonl -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $Since -and $_.Length -lt 60MB } | ForEach-Object {
        $prev = $null; $midTask = $false
        $path = $_.FullName; if ($path.Length -ge 250 -and -not $path.StartsWith('\\')) { $path = '\\?\' + $path }   # long paths on PowerShell 5.1
        try { $lines = [IO.File]::ReadLines($path) } catch { return }
        foreach ($line in $lines) {
            if ($line -notmatch '"timestamp":"([^"]+)"') { continue }
            $ts = ([datetime]$matches[1]).ToLocalTime()
            if ($prev -and $midTask -and $ts -gt $Since -and ($ts - $prev).TotalMinutes -ge $MinGap) {
                [pscustomobject]@{ Project = $_.Directory.Name; From = $prev; To = $ts; Min = [math]::Round(($ts - $prev).TotalMinutes, 1) }
            }
            $prev = $ts; $midTask = $line -match '"tool_use"|"tool_result"'
        }
    }
}

function Invoke-Diagnose {
    $since = (Get-Date).AddDays(-7)
    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host "`n  $($os.Caption) build $($os.BuildNumber)"
    Show-Status
    Write-Host "`n  Sleep states available:" -ForegroundColor Cyan
    $n = 0; foreach ($l in powercfg /a) { if (-not $l.Trim()) { if ($n) { break } else { continue } }; $n++; Write-Host "    $($l.Trim())" }

    Write-Host "`n  Standby periods in the last 7 days (Slept = programs were frozen):" -ForegroundColor Cyan
    $sessions = @(Get-StandbySessions $since | Where-Object { $_.Min -ge 2 })
    if ($sessions) { $sessions | Format-Table Start, End, Min, Why, Lid, Power, Slept -AutoSize | Out-String -Width 160 | Write-Host }
    else { Write-Host '    none found' }

    Write-Host '  Claude Code sessions that went silent in the middle of a task:' -ForegroundColor Cyan
    $stalls = @(Get-ClaudeStalls $since)
    if (-not $stalls) { Write-Host '    none found (or Claude Code is not used on this PC)'; return }
    $hits = 0
    foreach ($s in $stalls | Sort-Object From) {
        $m = $sessions | Where-Object { $_.Slept -and $_.Start -le $s.From.AddMinutes(10) -and $_.End -ge $s.To.AddMinutes(-2) } | Select-Object -First 1
        if ($m) { $hits++ }
        $why = if (-not $m) { 'no sleep found: check for a permission prompt or a long tool run' }
               elseif ($m.Why -eq 'lid closed') { "PC slept: lid closed, $($m.Power)" }
               else { "PC slept: $($m.Why), lid $($m.Lid), $($m.Power)" }
        $proj = if ($s.Project.Length -gt 32) { '...' + $s.Project.Substring($s.Project.Length - 29) } else { $s.Project }
        Write-Host ("    {0:MM-dd HH:mm} -> {1:MM-dd HH:mm} {2,6} min  {3,-32}  {4}" -f $s.From, $s.To, $s.Min, $proj, $why)
    }
    Write-Host ("`n  {0} of {1} stalls match a sleep period." -f $hits, $stalls.Count) -ForegroundColor Cyan
}

# ---------- menu ----------

function Read-Custom {
    $chosen = @()
    foreach ($k in $Settings.Keys) {
        $a = Read-Host ("  Keep running: {0}? (y/N)" -f ($Settings[$k].Label -replace 'Sleep after, ', 'idle '))
        if ($a -match '^[yY]') { $chosen += $k }
    }
    $chosen
}

function Show-Menu {
    while ($true) {
        Write-Host "`n  locked-but-running" -ForegroundColor Cyan
        Write-Host '  Keep your AI working while Windows is locked or the lid is closed.' -ForegroundColor DarkGray
        Write-Host ''
        Show-Status
        Write-Host @'

  1  Diagnose: why did my AI stop?           (read-only)
  2  Plugged in: keep running while locked     (recommended)
  3  Desk: 2 + keep running with the lid closed while plugged in
  4  Anywhere: 3 + keep running with the lid closed on battery
  5  Custom: pick each setting
  6  Run the lock test
  7  Restore original settings
  Q  Quit
'@
        switch ((Read-Host '  Choose').Trim().ToUpper()) {
            '1' { Invoke-Diagnose }
            '2' { Apply-Keys $Presets.PluggedIn }
            '3' { Apply-Keys $Presets.Desk }
            '4' { Apply-Keys $Presets.Anywhere }
            '5' { $k = @(Read-Custom); if ($k) { Apply-Keys $k } else { Write-Host '  Nothing selected.' } }
            '6' { $m = Read-Host '  Minutes to run (default 25)'; if (-not $m) { $m = 25 }; & (Join-Path $PSScriptRoot 'lock-test.ps1') -Minutes ([int]$m) }
            '7' { Invoke-Restore }
            'Q' { return }
            default { Write-Host '  Pick 1-7 or Q.' -ForegroundColor Yellow }
        }
    }
}

if ($Diagnose) { Invoke-Diagnose }
elseif ($Restore) { Invoke-Restore }
elseif ($Status) { Show-Status }
elseif ($Preset) { Apply-Keys $Presets[$Preset] }
else { Show-Menu }
