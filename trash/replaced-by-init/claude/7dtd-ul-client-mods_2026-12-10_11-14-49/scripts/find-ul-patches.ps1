<#
.SYNOPSIS
  Lists Undead Legacy's Harmony patches on a vanilla type (and optionally one method): the patch class, the target
  method, and which patch methods it has (Prefix / Postfix / Transpiler / Finalizer). Prefixes that can return false
  (= may skip vanilla) are flagged. Reads the decompiled UL source made by `decompile.ps1 -UL`.
  Note: UL also patches some methods by hand (harmony.Patch(...)) and by name strings; -Raw greps for those too.
.EXAMPLE
  .\find-ul-patches.ps1 XUiC_ItemStack
  .\find-ul-patches.ps1 XUiC_ItemStack -Method Update
  .\find-ul-patches.ps1 EntityPlayerLocal -Raw
#>
param(
    [Parameter(Mandatory = $true, Position = 0)][string]$Type,
    [string]$Method,
    [switch]$Raw,
    [string]$GamePath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_common.ps1"

$game = Find-GamePath $GamePath
$src = Join-Path (Get-CacheDir $game) 'src\UndeadLegacy'
if (-not (Test-Path $src)) { throw "No decompiled UL source at $src. Run: decompile.ps1 -UL" }

$files = Get-ChildItem $src -Recurse -Filter *.cs
$attr = "HarmonyPatch\(typeof\($([regex]::Escape($Type))\)"
foreach ($f in $files) {
    $lines = Get-Content $f.FullName
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch $attr) { continue }
        $target = if ($lines[$i] -match ',\s*"([^"]+)"') { $Matches[1] } elseif ($lines[$i] -match 'MethodType\.(\w+)') { $Matches[1] } else { '(see class)' }
        if ($Method -and $target -ne $Method) { continue }
        # Patch class body: from the attribute to the next [HarmonyPatch at the same or lower indent.
        $end = [Math]::Min($lines.Count - 1, $i + 400)
        for ($j = $i + 1; $j -le $end; $j++) { if ($lines[$j] -match '^\s*\[HarmonyPatch\(typeof') { $end = $j - 1; break } }
        # Method-level form: [HarmonyPatch(typeof(T), "M")] [HarmonyPrefix] static void Foo(...) - only look at that method.
        $methodLevel = ($i + 1 -le $end) -and ($lines[$i + 1] -match '^\s*\[Harmony(Prefix|Postfix|Transpiler|Finalizer)\]')
        if ($methodLevel) { $end = [Math]::Min($end, $i + 40) }
        $body = $lines[($i + 1)..$end] -join "`n"
        $kinds = @()
        foreach ($k in 'Prefix', 'Postfix', 'Transpiler', 'Finalizer', 'ReversePatch') {
            if ($body -match "(\bstatic\s+\w+\s+$k\s*\(|\[Harmony$k[\]\(])") { $kinds += $k }
        }
        if ($methodLevel) { $kinds = @($Matches = $null; [regex]::Match($lines[$i + 1], 'Harmony(\w+)').Groups[1].Value) }
        $skips = (($body -match 'static\s+bool\s+Prefix') -or ($methodLevel -and $kinds -contains 'Prefix' -and $body -match 'static\s+bool')) -and ($body -match 'return\s+false')
        $cls = if ($methodLevel) { 'method-level' } elseif ($body -match 'class\s+(\w+)') { $Matches[1] } else { '?' }
        $flag = if ($skips) { '  [prefix can SKIP vanilla]' } else { '' }
        "{0}.{1}  <-  {2}:{3} ({4}) {5}{6}" -f $Type, $target, $f.Name, ($i + 1), $cls, ($kinds -join '+'), $flag
    }
}
if ($Raw) {
    Write-Host "`n--- other mentions (manual patches, AccessTools, strings) ---"
    Select-String -Path ($files.FullName) -Pattern "typeof\($([regex]::Escape($Type))\)|`"$([regex]::Escape($Type))`"" |
        Where-Object { $_.Line -notmatch 'HarmonyPatch\(typeof' } |
        ForEach-Object { "{0}:{1}: {2}" -f $_.Filename, $_.LineNumber, $_.Line.Trim() } | Select-Object -First 60
}
