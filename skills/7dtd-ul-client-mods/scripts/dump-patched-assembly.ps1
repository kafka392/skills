<#
.SYNOPSIS
  Saves the Assembly-CSharp.dll that Undead Legacy's BepInEx preloader patcher builds in memory (extra enum values,
  extra fields such as PlayerActionsLocal.InventorySlot11) so mods can compile against it.
  Briefly sets DumpAssemblies = true in BepInEx.cfg, starts the game headless until the dump appears, kills it, and
  restores the config. Output: <cache>\ref\Assembly-CSharp.dll (cache = %LOCALAPPDATA%\7dtd-modding\<game>-UL<ver>).
.EXAMPLE
  .\dump-patched-assembly.ps1
#>
param(
    [string]$GamePath,
    [int]$TimeoutSeconds = 90
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$game = Find-GamePath $GamePath
if (Get-Process 7DaysToDie -ErrorAction SilentlyContinue) { throw 'The game is running. Close it first.' }
$cfg = Join-Path $game 'BepInEx\config\BepInEx.cfg'
if (-not (Test-Path $cfg)) { throw "No BepInEx config at $cfg (is Undead Legacy / BepInEx installed?)" }

$cache = Get-CacheDir $game
$refDir = Join-Path $cache 'ref'
New-Item -ItemType Directory -Force $refDir | Out-Null
$dumpDir = Join-Path $game 'BepInEx\DumpedAssemblies'
$original = Get-Content $cfg -Raw
$log = Join-Path $cache 'dump-run.log'
$proc = $null
try {
    if (Test-Path $dumpDir) { Remove-Item $dumpDir -Recurse -Force }
    Set-Content $cfg ($original -replace '(?m)^DumpAssemblies\s*=\s*\w+', 'DumpAssemblies = true') -NoNewline
    $proc = Start-Process (Join-Path $game '7DaysToDie.exe') -ArgumentList '-logfile', "`"$log`"", '-batchmode', '-nographics', '-noeac' -WorkingDirectory $game -PassThru
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $dumped = $null
    while ((Get-Date) -lt $deadline -and -not $proc.HasExited) {
        Start-Sleep -Milliseconds 500
        $dumped = Get-ChildItem $dumpDir -Recurse -Filter 'Assembly-CSharp.dll' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($dumped) { Start-Sleep -Seconds 2; break }   # let the write finish
    }
    if (-not $dumped) { throw "No dump appeared within $TimeoutSeconds s. See $log and $game\BepInEx\LogOutput.log." }
    Copy-Item $dumped.FullName (Join-Path $refDir 'Assembly-CSharp.dll') -Force
    Write-Host "Patched assembly saved to $refDir\Assembly-CSharp.dll"
} finally {
    if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force; $proc.WaitForExit(10000) | Out-Null }
    Set-Content $cfg $original -NoNewline
    if (Test-Path $dumpDir) { Remove-Item $dumpDir -Recurse -Force -ErrorAction SilentlyContinue }
}
