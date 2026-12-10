# Shared helpers for the 7dtd-modding scripts. Dot-source it: . "$PSScriptRoot\_common.ps1"

function Find-GamePath {
    param([string]$GamePath)
    if ($GamePath) {
        if (-not (Test-Path (Join-Path $GamePath '7DaysToDie_Data\Managed\Assembly-CSharp.dll'))) { throw "No 7 Days To Die install at '$GamePath'." }
        return (Resolve-Path $GamePath).Path
    }
    $steamRoots = @()
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam', 'HKCU:\SOFTWARE\Valve\Steam') {
        try {
            $p = (Get-ItemProperty $key -ErrorAction Stop)
            if ($p.InstallPath) { $steamRoots += $p.InstallPath }
            if ($p.SteamPath) { $steamRoots += ($p.SteamPath -replace '/', '\') }
        } catch {}
    }
    $steamRoots += 'C:\Program Files (x86)\Steam'
    $libraries = @()
    foreach ($root in ($steamRoots | Select-Object -Unique)) {
        $libraries += $root
        $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            $libraries += (Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"' | ForEach-Object { $_.Matches[0].Groups[1].Value -replace '\\\\', '\' })
        }
    }
    foreach ($lib in ($libraries | Select-Object -Unique)) {
        $candidate = Join-Path $lib 'steamapps\common\7 Days To Die'
        if (Test-Path (Join-Path $candidate '7DaysToDie_Data\Managed\Assembly-CSharp.dll')) { return $candidate }
    }
    throw 'Could not find the 7 Days To Die install. Pass -GamePath.'
}

function Find-Csc {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) {
        $found = & $vswhere -latest -products * -find 'MSBuild\**\Bin\Roslyn\csc.exe' 2>$null | Select-Object -First 1
        if ($found -and (Test-Path $found)) { return $found }
    }
    foreach ($base in $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        $hit = Get-ChildItem (Join-Path $base 'Microsoft Visual Studio') -Recurse -Depth 7 -Filter csc.exe -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -match '\\Roslyn\\csc\.exe$' } | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    throw 'No Roslyn csc.exe found. Install Visual Studio or "Build Tools for Visual Studio" (C# compiler workload).'
}
