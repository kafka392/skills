---
name: 7dtd-ul-client-mods
description: Build client-side-only C#/Harmony mods for 7 Days to Die V2.x running the Undead Legacy (UL) overhaul with BepInEx - mods a player installs in their own Mods folder to join UL servers they don't control. Covers UL's load chain and replaced mod loader, compiling against UL's Cecil-patched Assembly-CSharp and BepInEx HarmonyX, finding which vanilla methods UL already patches, UL's rebuilt UI (backpack, toolbelt, crosshair, FOV, options, keybinds), V2.6 API differences from V3.x, and a headless load check. Use whenever the user wants a QoL, UI, input, camera, audio or HUD mod for "UL", "Undead Legacy", a V2.6 install that has BepInEx/winhttp.dll in the game root, or a UL server, or asks why a mod doesn't load or behave under UL - even if they only say "7 days mod" and the install turns out to have UL.
---

# Client-side mods for 7 Days to Die V2.6 + Undead Legacy

Verified on game **V2.6 (b14)** with **UL 2.7.40** (BepInEx 5.4.23.5) on 2026-10-05. The general skill **`7dtd-modding`** (written for V3.2) still holds for most of the method: workflow, house style, multiplayer reasoning, testing. Its references are useful background, but **this skill overrides it** wherever they disagree, and `references/v26-api.md` lists every V3.2 claim that changed.

## First five minutes

1. **Confirm the setup.** The newest `%APPDATA%\7DaysToDie\logs\output_log_client__*.txt` has `INF Version: V 2.6 (bNN)` and `Loading [Undead Legacy x.y.z]`. The UL version is also in `Mods\UndeadLegacy\ModSettings.ini` (`ModVersion`). If either differs from the versions above, re-run step 3 and treat member names here as hints.
2. **Confirm it is client-only.** The user plays on a UL server they don't control (EAC off). So the mod lives in `<game>\Mods\<Name>` on their PC only, must be harmless if the server doesn't have it, and must not need anything on the server.
3. **Prepare references** (once per game or UL version, cached in `%LOCALAPPDATA%\7dtd-modding\<V>-<b>-UL<ver>\`; the game must be closed):
   - `scripts/dump-patched-assembly.ps1` saves UL's in-memory patched `Assembly-CSharp` (about 20 s, headless).
   - `scripts/decompile.ps1` decompiles that patched game assembly (about 2 min).
   - `scripts/decompile.ps1 -UL` decompiles UndeadLegacy.dll.
4. **Check the user's existing mods** (`<game>\Mods\*\ModInfo.xml`) and their memory notes, so you don't duplicate work or fight another mod's patches.
5. **Before patching any vanilla method**, run `scripts/find-ul-patches.ps1 <Type> [-Method m]`. UL has about 424 patches, many of them full replacements.

## How the stack loads (details: `references/ul-internals.md`)

`winhttp.dll` (Doorstop) → BepInEx preloader → **UL's Cecil patcher rewrites Assembly-CSharp in memory** (adds enum values and fields) → BepInEx chainloader → **UL's plugin applies all its Harmony patches (`H_UndeadLegacy`)** → the game's ModManager, **replaced by UL** → your `IModApi.InitMod` → localization (UL's loader) → XUi and XML.

## Rules that are different under UL

- **Mods go in `<game>\Mods`.** UL's loader scans `%APPDATA%\7DaysToDie\Mods` *instead of* the game folder whenever that folder exists. Never create it; it would half-break UL.
- **Compile against HarmonyX 2.9 (`BepInEx\core\0Harmony.dll`)**, which is what runs. UL skips `Mods\0_TFP_Harmony` (2.13). `scripts/build-mod.ps1` picks the right one.
- **Compile against the dumped, patched assembly** when you touch anything UL adds (`EquipmentSlots.Eyes/Face`, `PassiveEffects.CargoCapacity`…, `PlayerActionsLocal.InventorySlot11`…). Never hard-code enum numbers: UL shifts some (`EquipmentSlots.Count`).
- **UL's patches are already in place when your mod starts.** If UL replaces a method (prefix returns false), vanilla's body doesn't run. Put your logic in a postfix with `[HarmonyAfter("H_UndeadLegacy")]`, or patch UL's replacement method itself.
- **UL rebuilt most of the in-game UI** with its own controllers (`ULM_BackpackGrid : XUiC_ItemStackGrid`, not `XUiC_Backpack`; 12-slot toolbelt; own crosshair, hit marker, compass, HUD). It also **fully replaces `EntityPlayerLocal.LateUpdate`** (FOV every frame) and `EntityAlive.ProcessDamageResponseLocal`. Read `references/ui-under-ul.md` before any UI, HUD, camera or combat-feel work.
- **The server's config wins.** On join the server sends all gameplay XML plus `XUi_Common/*` and `XUi/*`, replacing the client's patched copies. So a client mod changes the in-game UI from code, or re-applies presentation-only XML with the received-config hook (`references/patterns.md` §2). `XUi_Menu` (options, main menu) is local, but UL replaced parts of it, so XPath patches must target UL's elements.
- **Never send a custom NetPackage** from a client-only mod, and don't write containers or shared state from the client. V2.6 has no `LockManager`; it uses the `TELockServer` flow (`v26-api.md`).
- **Settings:** read UL's options through `ULM_Settings` static fields. Keep your own settings file; never write into UL's `ModSettings.ini`.
- **Keybinds:** use your own action set and save key. Avoid UL's defaults (`-`, `=`, `L`, middle mouse; vehicle `Q`, `R`, `1`, `2`). Controls tabs hold 24 cells and UL already fills them.
- **Localization:** `Config/Localization.txt` (V2.6 uses `.txt`, not `.csv`), optionally `Config/Localization/<Language>.txt`. The server's localization is merged on top, so prefix keys with the mod name.
- **V2.6 names differ from V3.x** in many places: `Config/XUi` not `XUi_InGame`, `controls.xml` not `templates.xml`, window groups inside `<ruleset>`, `actionSet`, `mainXuiXml`, `xui.dragAndDrop`, `GameOptionsManager.SaveControls`, no `headerbg`. Check `references/v26-api.md` before reusing V3.2 code, including the user's earlier V3.2 mods.

## Workflow

1. Find the hook in the decompiled patched game (`...\src\Assembly-CSharp`). Search the UI text, localization key, or controller name. For UI, start from **UL's** XML (`Mods\UndeadLegacy\Config\XUi*\`) and UL's controller (`...\src\UndeadLegacy\XUiC_ULM_*.cs`), not vanilla.
2. Run `find-ul-patches.ps1` on every type you plan to patch, and read UL's patch code for it.
3. Write the mod: start from the entry point in `references/patterns.md` §1, one `[HarmonyPatch]` class per hook, and a header comment on each saying why. Gate everything on `!GameManager.IsDedicatedServer`.
4. Build: `scripts/build-mod.ps1 -ModDir <game>\Mods\<Name>`. Add `-UL` to reference UL types directly (hard dependency), `-BepInEx` for a BepInEx plugin, and `-Extra <dll>` for anything else.
5. Load check: `scripts/headless-check.ps1 -Match '\[MyMod\]'`. It starts the game headless with BepInEx and UL, waits for the startup XML, and prints `[MODS]` lines, exceptions, `did not apply` warnings and your log lines. This proves loading and patching only. Gameplay, UI and multiplayer need the user in game.
6. Hand off to the user with: install path, "client-only, server needs nothing", exactly what was verified (build, headless load) and what wasn't (in-game look, behaviour on the server), and a short in-game test checklist.

## Quick facts

| | |
|---|---|
| UL Harmony id | `H_UndeadLegacy` (plus `com.shinei.ul.packageidfix`) |
| UL log prefix | `[Undead Legacy]`; patch report lines `[Patch OK]` |
| Logs | `%APPDATA%\7DaysToDie\logs\output_log_client__*.txt`, `<game>\BepInEx\LogOutput.log` |
| Saves / worlds | `%APPDATA%\7DaysToDie\UndeadLegacy\{Saves,SavesLocal,GeneratedWorlds}` |
| UL XML cache | `%APPDATA%\7DaysToDie\UndeadLegacy\XmlCache` (only if `EnableXmlCache = True`) |
| XUi scale | UL 1.05 (vanilla 1.255) |
| Toolbelt | 12 slots (UL) |
| Disable BepInEx/UL code | `doorstop_config.ini` → `enabled = false` |
| Startup-loaded XML | events, rwgmixer, archetypes, loadingscreen, subtitles, videos; the rest loads with a world |

## References

| File | Read when |
|---|---|
| `references/ul-internals.md` | load chain, Cecil patcher additions, mod loader, localization, paths, networking, reading UL state |
| `references/ui-under-ul.md` | anything in UI, HUD, inventory, crosshair, camera, FOV, options, keybinds |
| `references/v26-api.md` | reusing V3.x knowledge or code; container locks; XUi injection names; keybind saving |
| `references/patterns.md` | entry point, client-side XML re-apply, soft UL dependency, run-after-UL, window injection, do-nots |
| `7dtd-modding` skill | general method, house style, dedicated-server testing (with the V2.6 corrections above) |

Scripts (Windows PowerShell 5.1 or 7; all locate the game via Steam):
- `scripts/dump-patched-assembly.ps1`: UL-patched Assembly-CSharp → cache `ref\`.
- `scripts/decompile.ps1 [-UL] [-Type T] [-Assembly dll] [-Force]`: decompile to cache `src\`. `-Type` prints one type.
- `scripts/find-ul-patches.ps1 <Type> [-Method m] [-Raw]`: UL patches on a vanilla type.
- `scripts/build-mod.ps1 -ModDir <dir> [-UL] [-BepInEx] [-Extra dll,...] [-Out file]`: compile all `*.cs` under the mod folder.
- `scripts/headless-check.ps1 [-Match regex] [-Seconds n]`: headless load check, prints relevant log lines.
- `scripts/devrun.ps1 [-ModDir dir [-UL] [-BepInEx]] [-Restart] [-Menu]`: game running + `Mods/HotReload` installed → build and swap the DLL, HotReload reloads it live (~0.1-0.6 s; console `hr`; limits in HotReload.cs header). Else close game, build, relaunch with `-skipintro -quick-continue` (vanilla flags: skip intro, auto-load last save). Measured Navezgane+UL load ~2 min.
