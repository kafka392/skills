# Toolchain: compile, decompile, inspect, log

## Paths

| What | Where |
|---|---|
| Game | `C:\Program Files (x86)\Steam\steamapps\common\7 Days To Die` (check Steam library folders if not there: `steamapps\libraryfolders.vdf`) |
| Game assemblies | `<game>\7DaysToDie_Data\Managed\` |
| Harmony | `<game>\Mods\0_TFP_Harmony\0Harmony.dll` |
| Vanilla configs (patch targets, templates, styles) | `<game>\Data\Config\` incl. `XUi_Common`, `XUi_InGame`, `XUi_Menu`, `Localization.csv` |
| User data, saves, user Mods, logs | `%APPDATA%\7DaysToDie\` (`Mods\`, `Saves\`, `logs\`) |

## Compiling without an IDE

A .NET SDK is not required. The game runs on Mono with .NET Framework 4.x profile assemblies; compile with any **Roslyn** `csc.exe` against the game's own reference assemblies using `-nostdlib`:

- Visual Studio: `C:\Program Files\Microsoft Visual Studio\<ver>\<edition>\MSBuild\Current\Bin\Roslyn\csc.exe`
- Build Tools: `C:\Program Files (x86)\Microsoft Visual Studio\<ver>\BuildTools\MSBuild\Current\Bin\Roslyn\csc.exe`
- The old `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe` only does C# 5; avoid it.

```
csc -nologo -target:library -optimize -nostdlib -langversion:latest -out:MyMod.dll
    -r:<Managed>\mscorlib.dll -r:<Managed>\netstandard.dll -r:<Managed>\System.dll -r:<Managed>\System.Core.dll
    -r:<Managed>\System.Xml.dll -r:<Managed>\System.Xml.Linq.dll
    -r:<Managed>\Assembly-CSharp.dll -r:<Managed>\Assembly-CSharp-firstpass.dll
    -r:<Managed>\LogLibrary.dll -r:<Managed>\UnityEngine.dll -r:<Managed>\UnityEngine.CoreModule.dll
    -r:<Managed>\NGUI.dll        (UICamera, UI types)
    -r:<Managed>\InControl.dll   (PlayerAction, Key, Mouse)
    -r:<game>\Mods\0_TFP_Harmony\0Harmony.dll
    MyMod.cs
```
`scripts/build-mod.ps1` wraps this and finds `csc.exe` automatically. Add more UnityEngine modules (`UnityEngine.UIModule.dll`, `UnityEngine.PhysicsModule.dll`, ...) when the compiler asks for them. To reference another mod's DLL, pass it as an extra reference and make sure that mod loads first (folder name order).

Typical compile errors:
- `CS0507 cannot change access modifiers when overriding 'public' ...`: the member is publicized; use `public override`.
- `type 'X' is defined in an assembly that is not referenced`: add that module DLL.

## Decompiling

`ilspycmd` is a .NET global tool, but you don't need the SDK. Download the nupkg (a zip), unpack it, and run the DLL with any installed .NET runtime (`dotnet --list-runtimes`; the package's `tools/<tfm>/any` folder says which runtime it needs):

```powershell
$v = (Invoke-RestMethod https://api.nuget.org/v3-flatcontainer/ilspycmd/index.json).versions | ? { $_ -notmatch '-' } | select -Last 1
Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/ilspycmd/$v/ilspycmd.$v.nupkg" -OutFile ilspycmd.zip
Expand-Archive ilspycmd.zip ilspycmd
dotnet (Get-ChildItem ilspycmd\tools -Recurse -Filter ilspycmd.dll)[0].FullName -p -o decomp -r <Managed> <Managed>\Assembly-CSharp.dll
```
- `-p -o dir` writes one .cs per type (about 4,500 files for Assembly-CSharp; takes a minute). `-t Full.TypeName` prints a single type to stdout, which is handy for other mods' DLLs and for `InControl.dll` types.
- Keep the output in a scratch/temp folder, not in the Mods folder.
- Searching 4,500 files can time out tools; search specific files (`XUiC_ItemStack.cs`) or narrow globs.

### No network or runtime? Reflection fallback

Windows PowerShell 5.1 can list member names (no bodies):
```powershell
$m = "<Managed>"
[AppDomain]::CurrentDomain.add_ReflectionOnlyAssemblyResolve({ param($s,$e) $n=(New-Object Reflection.AssemblyName $e.Name).Name; if(Test-Path "$m\$n.dll"){[Reflection.Assembly]::ReflectionOnlyLoadFrom("$m\$n.dll")}else{[Reflection.Assembly]::ReflectionOnlyLoad($e.Name)} })
$a = [Reflection.Assembly]::ReflectionOnlyLoadFrom("$m\Assembly-CSharp.dll")
try { $t = $a.GetTypes() } catch { $t = $_.Exception.InnerException.Types | ? { $_ } }
($t | ? Name -eq 'XUiC_ItemStack').GetMethods([Reflection.BindingFlags]'Public,NonPublic,Instance,Static,DeclaredOnly') | % Name
```

## Finding the right hook

- Start from something visible: a localization key (`Data/Config/Localization.csv`), an XUi controller name from `windows.xml` (`controller="Backpack"` → `XUiC_Backpack`), a console command, or a log message.
- Read callers as well as the method. For UI work, read the matching window XML and templates together with the controller.
- Other mods: decompile their DLL with `-p` into its own folder; check which vanilla methods they patch (grep `HarmonyPatch`) before patching the same ones.

## Logs

- Client: `%APPDATA%\7DaysToDie\logs\output_log_client__<date>.txt` (newest = current/last session).
- Dedicated server started with `startdedicated.bat`: `<game>\output_log__<date>.txt` (or `output_log_dedi__*` for the standalone server).
- Useful greps: `[MODS]` (load order, assemblies), `Loading Patch`, `Exception`, `ERR`, `WRN`, `Received config file` (what the server overrode), `[XUi]` (UI parse errors, unknown controllers), plus your own `[MyMod]` prefix.
- Log from code with `Log.Out/Warning/Error("[MyMod] ...")`. For on-screen feedback use `GameManager.ShowTooltip(EntityPlayerLocal, string)`.
