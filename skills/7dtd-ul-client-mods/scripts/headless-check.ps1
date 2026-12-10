<#
.SYNOPSIS
  Starts the game headless (-batchmode -nographics -noeac) long enough for BepInEx, Undead Legacy and every mod to
  initialise, apply Harmony patches and load the startup XML, then kills it and prints the interesting log lines.
  Proves a mod loads and patches without errors; it does NOT prove in-game behaviour (no world, no UI, no server).
.EXAMPLE
  .\headless-check.ps1 -Match 'MyMod'
  .\headless-check.ps1 -Seconds 60 -Match 'MyMod|SomeOtherTag'
#>
param(
    [string]$Match = '',
    [int]$Seconds = 45,
    [string]$GamePath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$game = Find-GamePath $GamePath
if (Get-Process 7DaysToDie -ErrorAction SilentlyContinue) { throw 'The game is running. Close it first.' }
$cache = Get-CacheDir $game
New-Item -ItemType Directory -Force $cache | Out-Null
$log = Join-Path $cache ("headless_{0:yyyy-MM-dd__HH-mm-ss}.txt" -f (Get-Date))

$proc = Start-Process (Join-Path $game '7DaysToDie.exe') -ArgumentList '-logfile', "`"$log`"", '-batchmode', '-nographics', '-noeac' -WorkingDirectory $game -PassThru
try {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline -and -not $proc.HasExited) {
        Start-Sleep -Seconds 1
        # Startup XML finished loading: nothing more will happen without a world.
        if ((Test-Path $log) -and (Select-String -Path $log -Pattern 'WorldStaticData\.Init\(\) needed' -Quiet)) { Start-Sleep -Seconds 3; break }
    }
} finally {
    if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force; $proc.WaitForExit(10000) | Out-Null }
}

Write-Host "Log: $log`n"
$pattern = '\[MODS\]|Exception|ERR |did not apply|Harmony|XML patch|' + $(if ($Match) { $Match } else { 'zzNoMatchzz' })
Select-String -Path $log -Pattern $pattern | ForEach-Object { $_.Line } |
    Where-Object { $_ -notmatch 'Creating new atlas' } | Select-Object -First 200
$bep = Join-Path $game 'BepInEx\LogOutput.log'
if ($Match -and (Test-Path $bep)) {
    Write-Host "`n--- BepInEx\LogOutput.log matches ---"
    Select-String -Path $bep -Pattern "$Match|Error|Exception" | ForEach-Object { $_.Line } | Select-Object -First 50
}
