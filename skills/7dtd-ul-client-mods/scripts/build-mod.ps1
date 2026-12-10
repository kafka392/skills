<#
.SYNOPSIS
  Compiles a 7 Days to Die Harmony mod for a game running Undead Legacy: every *.cs in -ModDir into
  <ModDir>\<folder name>.dll.
  References, in this order of preference:
    Assembly-CSharp  <cache>\ref\Assembly-CSharp.dll (UL-patched, from dump-patched-assembly.ps1), else the on-disk one
    Harmony          BepInEx\core\0Harmony.dll (HarmonyX 2.9, the one actually loaded under UL), else Mods\0_TFP_Harmony
  -BepInEx adds BepInEx.dll (for BaseUnityPlugin / BepInEx logging). -UL adds UndeadLegacy.dll (to call UL types).
.EXAMPLE
  .\build-mod.ps1 -ModDir "C:\...\7 Days To Die\Mods\MyMod"
  .\build-mod.ps1 -ModDir .\MyMod -UL -Extra "C:\...\UnityEngine.IMGUIModule.dll" -Out $env:TEMP\test.dll
#>
param(
    [Parameter(Mandatory = $true)][string]$ModDir,
    [string]$GamePath,
    [string[]]$Extra = @(),
    [string]$Out,
    [switch]$BepInEx,
    [switch]$UL
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$ModDir = (Resolve-Path $ModDir).Path
$game = Find-GamePath $GamePath
$managed = Join-Path $game '7DaysToDie_Data\Managed'
$csc = Find-Csc
if (-not $Out) { $Out = Join-Path $ModDir ((Split-Path $ModDir -Leaf) + '.dll') }

$sources = @(Get-ChildItem $ModDir -Filter *.cs -File -Recurse | Where-Object { $_.FullName -notmatch '\\(obj|bin)\\' } | ForEach-Object FullName)
if ($sources.Count -eq 0) { throw "No .cs files in $ModDir" }

$ulVersion = Get-ULVersion $game
$acs = Join-Path $managed 'Assembly-CSharp.dll'
$patched = Join-Path (Get-CacheDir $game) 'ref\Assembly-CSharp.dll'
if ($ulVersion) {
    if (Test-Path $patched) { $acs = $patched; Write-Host "Using UL-patched Assembly-CSharp ($patched)" }
    else { Write-Warning "UL $ulVersion is installed but no patched assembly is cached; UL-added enum values/fields won't compile. Run dump-patched-assembly.ps1." }
}

$refs = @("-r:$acs")
$refNames = 'mscorlib', 'netstandard', 'System', 'System.Core', 'System.Xml', 'System.Xml.Linq', 'System.Data',
    'Assembly-CSharp-firstpass', 'LogLibrary', 'NGUI', 'InControl',
    'UnityEngine', 'UnityEngine.CoreModule', 'UnityEngine.UIModule', 'UnityEngine.PhysicsModule',
    'UnityEngine.InputLegacyModule', 'UnityEngine.AudioModule', 'UnityEngine.AnimationModule',
    'UnityEngine.IMGUIModule', 'UnityEngine.TextRenderingModule', 'UnityEngine.ParticleSystemModule',
    'Unity.Addressables', 'Unity.ResourceManager'
foreach ($name in $refNames) {
    $path = Join-Path $managed "$name.dll"
    if (Test-Path $path) { $refs += "-r:$path" }
}
$harmony = Join-Path $game 'BepInEx\core\0Harmony.dll'
if (-not (Test-Path $harmony)) { $harmony = Join-Path $game 'Mods\0_TFP_Harmony\0Harmony.dll' }
if (-not (Test-Path $harmony)) { throw 'No 0Harmony.dll found (BepInEx\core or Mods\0_TFP_Harmony).' }
$refs += "-r:$harmony"
if ($BepInEx) { $refs += "-r:$(Join-Path $game 'BepInEx\core\BepInEx.dll')" }
if ($UL) { $refs += "-r:$(Join-Path $game 'Mods\UndeadLegacy\UndeadLegacy.dll')" }
foreach ($e in $Extra) { $refs += "-r:$((Resolve-Path $e).Path)" }

$cscArgs = @('-nologo', '-target:library', '-optimize', '-nostdlib', '-langversion:latest', '-nowarn:1701,1702', "-out:$Out") + $refs + $sources
& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "Build failed (csc exit $LASTEXITCODE)." }
Write-Host "Built $Out"
