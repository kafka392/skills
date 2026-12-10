<#
.SYNOPSIS
  One-command mod test loop.
  Game running + Mods\HotReload installed + -ModDir given: build the mod and swap the DLL in place; HotReload notices
  the new file within ~2 s and reloads the mod in the running game (no restart). Use -Restart to restart anyway
  (needed for XML / XUi / localization / keybind-menu changes, see Mods\HotReload\HotReload.cs).
  Otherwise: close the game, build, relaunch straight into the last save with the game's own launch flags
  -skipintro (no intro videos) and -quick-continue (main menu auto-loads the last savegame, single player), plus
  the normal Steam flags (-force-d3d11 -nogs -noeac). The game is asked to close first and only killed if it is
  still running after -CloseWait seconds.
.EXAMPLE
  .\devrun.ps1 -ModDir "...\Mods\QualityOfLife"           # hot reload if the game runs, else build + launch
  .\devrun.ps1 -ModDir "...\Mods\DriveFeel" -UL -Restart  # always restart
  .\devrun.ps1                                            # just (re)launch into the last save
  .\devrun.ps1 -Menu                                      # stop at the main menu (e.g. to join the server)
#>
param(
    [string]$ModDir,
    [switch]$UL,
    [switch]$BepInEx,
    [string[]]$Extra = @(),
    [switch]$Restart,
    [switch]$Menu,
    [int]$CloseWait = 20,
    [string]$GamePath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"
$game = Find-GamePath $GamePath

$buildArgs = @{ GamePath = $game }
if ($ModDir) { $ModDir = (Resolve-Path $ModDir).Path; $buildArgs.ModDir = $ModDir }
if ($UL) { $buildArgs.UL = $true }
if ($BepInEx) { $buildArgs.BepInEx = $true }
if ($Extra.Count) { $buildArgs.Extra = @($Extra | ForEach-Object { (Resolve-Path $_).Path }) }

$proc = Get-Process 7DaysToDie -ErrorAction SilentlyContinue
$hotReload = Test-Path (Join-Path $game 'Mods\HotReload\HotReload.dll')

# Hot path: build next to the mod, then swap. The loaded DLL is renamed (Windows allows it while the game has it
# loaded) rather than overwritten, so the running game never sees a half-written file.
if ($proc -and $hotReload -and $ModDir -and -not $Restart) {
    $name = Split-Path $ModDir -Leaf
    $dll = Join-Path $ModDir "$name.dll"
    $tmp = Join-Path $ModDir "$name.dll.hrnew"
    $buildArgs.Out = $tmp
    & "$PSScriptRoot\build-mod.ps1" @buildArgs
    if (-not $?) { throw "Build failed; the game keeps the old code." }
    # The DLL the game loaded at startup can be renamed but not deleted while it runs: give it a unique name.
    # HotReload deletes every *.dll.hr* file at the next game start.
    Get-ChildItem $ModDir -Filter "$name.dll.hrold*" | ForEach-Object { try { Remove-Item $_.FullName -Force -ErrorAction Stop } catch { } }
    if (Test-Path $dll) { Rename-Item $dll ("$name.dll.hrold{0:HHmmssfff}" -f (Get-Date)) }
    Rename-Item $tmp "$name.dll"
    Write-Host "Swapped $name.dll; HotReload reloads it in ~2 s (console: hr)."
    return
}

# 1. Close the running game.
if ($proc) {
    Write-Host "Closing the game..."
    $proc | ForEach-Object { [void]$_.CloseMainWindow() }
    $proc | Wait-Process -Timeout $CloseWait -ErrorAction SilentlyContinue
    $still = Get-Process 7DaysToDie -ErrorAction SilentlyContinue
    if ($still) {
        Write-Host "Still running after $CloseWait s, killing it."
        $still | Stop-Process -Force
        $still | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue
    }
}

# 2. Build.
if ($ModDir) {
    & "$PSScriptRoot\build-mod.ps1" @buildArgs
    if (-not $?) { throw "Build failed, game not launched." }
}

# 3. Launch.
$logDir = Join-Path $env:APPDATA '7DaysToDie\logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir ("output_log_client__{0:yyyy-MM-dd__HH-mm-ss}.txt" -f (Get-Date))
$launch = @('-force-d3d11', '-nogs', '-noeac', '-skipintro')
if (-not $Menu) { $launch += '-quick-continue' }
$launch += @('-logfile', "`"$log`"")
Start-Process (Join-Path $game '7DaysToDie.exe') -ArgumentList $launch -WorkingDirectory $game | Out-Null
Write-Host "Launched ($($launch -join ' '))"
Write-Host "Log: $log"
