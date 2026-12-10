<#
.SYNOPSIS
  Compiles a 7 Days to Die Harmony mod: every *.cs in -ModDir into <ModDir>\<folder name>.dll.
.EXAMPLE
  .\build-mod.ps1 -ModDir "C:\...\7 Days To Die\Mods\MyMod"
  .\build-mod.ps1 -ModDir .\MyMod -Extra "C:\...\Mods\OtherMod\OtherMod.dll" -Out $env:TEMP\test.dll
#>
param(
    [Parameter(Mandatory = $true)][string]$ModDir,
    [string]$GamePath,
    [string[]]$Extra = @(),
    [string]$Out
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$ModDir = (Resolve-Path $ModDir).Path
$game = Find-GamePath $GamePath
$managed = Join-Path $game '7DaysToDie_Data\Managed'
$csc = Find-Csc
if (-not $Out) { $Out = Join-Path $ModDir ((Split-Path $ModDir -Leaf) + '.dll') }

$sources = @(Get-ChildItem $ModDir -Filter *.cs -File | ForEach-Object FullName)
if ($sources.Count -eq 0) { throw "No .cs files in $ModDir" }

$refNames = 'mscorlib', 'netstandard', 'System', 'System.Core', 'System.Xml', 'System.Xml.Linq',
    'Assembly-CSharp', 'Assembly-CSharp-firstpass', 'LogLibrary', 'NGUI', 'InControl',
    'UnityEngine', 'UnityEngine.CoreModule', 'UnityEngine.UIModule', 'UnityEngine.PhysicsModule',
    'UnityEngine.InputLegacyModule', 'UnityEngine.AudioModule', 'UnityEngine.AnimationModule'
$refs = @()
foreach ($name in $refNames) {
    $path = Join-Path $managed "$name.dll"
    if (Test-Path $path) { $refs += "-r:$path" }
}
$harmony = Join-Path $game 'Mods\0_TFP_Harmony\0Harmony.dll'
if (-not (Test-Path $harmony)) { throw "Harmony not found at $harmony" }
$refs += "-r:$harmony"
foreach ($e in $Extra) { $refs += "-r:$((Resolve-Path $e).Path)" }

$cscArgs = @('-nologo', '-target:library', '-optimize', '-nostdlib', '-langversion:latest', "-out:$Out") + $refs + $sources
& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "Build failed (csc exit $LASTEXITCODE)." }
Write-Host "Built $Out"
