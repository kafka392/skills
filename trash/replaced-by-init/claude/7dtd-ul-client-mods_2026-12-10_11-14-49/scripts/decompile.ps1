<#
.SYNOPSIS
  Decompiles the game (UL-patched Assembly-CSharp when cached, else the on-disk one), UndeadLegacy.dll, or any other
  DLL with ilspycmd, downloading it from NuGet on first use. Needs a .NET runtime (dotnet.exe); no SDK required.
  Default output: %LOCALAPPDATA%\7dtd-modding\<game>-UL<ver>\src\<AssemblyName>  (kept between sessions; skipped
  when it already exists unless -Force).
.EXAMPLE
  .\decompile.ps1                          # game -> ...\src\Assembly-CSharp
  .\decompile.ps1 -UL                      # Undead Legacy -> ...\src\UndeadLegacy
  .\decompile.ps1 -Type XUiC_ItemStack     # one type to stdout
  .\decompile.ps1 -UL -Type H_KeyBindings
  .\decompile.ps1 -Assembly "C:\...\Mods\SomeMod\SomeMod.dll"
#>
param(
    [string]$Out,
    [string]$Assembly,
    [string]$Type,
    [switch]$UL,
    [switch]$Force,
    [string]$GamePath,
    [string]$ToolDir = (Join-Path $env:LOCALAPPDATA '7dtd-modding\ilspycmd')
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$game = Find-GamePath $GamePath
$managed = Join-Path $game '7DaysToDie_Data\Managed'
$cache = Get-CacheDir $game
if ($UL) { $Assembly = Join-Path $game 'Mods\UndeadLegacy\UndeadLegacy.dll' }
if (-not $Assembly) {
    $Assembly = Join-Path $cache 'ref\Assembly-CSharp.dll'
    if (-not (Test-Path $Assembly)) { $Assembly = Join-Path $managed 'Assembly-CSharp.dll' }
}
$Assembly = (Resolve-Path $Assembly).Path
Write-Host "Decompiling $Assembly"

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { throw 'dotnet.exe not found. Install a .NET runtime (8 or newer).' }

$tool = Get-ChildItem $ToolDir -Recurse -Filter ilspycmd.dll -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $tool) {
    Write-Host 'Downloading ilspycmd from NuGet...'
    $version = (Invoke-RestMethod 'https://api.nuget.org/v3-flatcontainer/ilspycmd/index.json').versions | Where-Object { $_ -notmatch '-' } | Select-Object -Last 1
    New-Item -ItemType Directory -Force $ToolDir | Out-Null
    $zip = Join-Path $ToolDir "ilspycmd.$version.zip"
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/ilspycmd/$version/ilspycmd.$version.nupkg" -OutFile $zip
    Expand-Archive $zip -DestinationPath $ToolDir -Force
    $tool = Get-ChildItem $ToolDir -Recurse -Filter ilspycmd.dll | Select-Object -First 1
}

# The package targets one runtime (tools\net<N>.0\any). Warn when that runtime is missing.
$tfm = Split-Path (Split-Path $tool.DirectoryName -Parent) -Leaf
if ($tfm -match '^net(\d+)') {
    $need = [int]$Matches[1]
    $have = @(dotnet --list-runtimes | Select-String '^Microsoft\.NETCore\.App (\d+)\.' | ForEach-Object { [int]$_.Matches[0].Groups[1].Value })
    if (-not ($have | Where-Object { $_ -ge $need })) { Write-Warning "ilspycmd targets $tfm but no .NET $need+ runtime is installed; it may not start." }
}

$refDirs = @('-r', $managed)
foreach ($d in 'BepInEx\core', 'Mods\UndeadLegacy', 'Mods\0_TFP_Harmony') {
    $p = Join-Path $game $d
    if (Test-Path $p) { $refDirs += @('-r', $p) }
}
$asmDir = Split-Path $Assembly -Parent
if ($asmDir -ne $managed) { $refDirs += @('-r', $asmDir) }

if ($Type) {
    & dotnet $tool.FullName -t $Type @refDirs $Assembly
} else {
    if (-not $Out) { $Out = Join-Path $cache ('src\' + [IO.Path]::GetFileNameWithoutExtension($Assembly)) }
    if ((Test-Path $Out) -and -not $Force -and (Get-ChildItem $Out -Filter *.cs -Recurse | Select-Object -First 1)) {
        Write-Host "Already decompiled: $Out (use -Force to redo)"; return
    }
    New-Item -ItemType Directory -Force $Out | Out-Null
    & dotnet $tool.FullName -p -o $Out @refDirs $Assembly
    if ($LASTEXITCODE -eq 0) { Write-Host "Decompiled to $Out ($((Get-ChildItem $Out -Recurse -Filter *.cs).Count) files)" }
}
if ($LASTEXITCODE -ne 0) { throw "ilspycmd failed (exit $LASTEXITCODE)." }
