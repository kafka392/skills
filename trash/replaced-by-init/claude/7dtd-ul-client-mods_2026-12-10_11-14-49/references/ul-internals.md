# Undead Legacy internals that matter to client mods

Verified on game V2.6 (b14) + UL 2.7.40 (2026-10-05) from the decompiled `UndeadLegacy.dll` and a headless smoke test. UL changes between releases, so re-check names with `scripts/find-ul-patches.ps1` / `scripts/decompile.ps1 -UL` after an update.

## Start-up chain

```
7DaysToDie.exe
 └ winhttp.dll (Unity Doorstop, game root) reads doorstop_config.ini  [General] enabled = true
    └ BepInEx 5.4.23.5 preloader (BepInEx\core)
       ├ BepInEx.MultiFolderLoader (BepInEx\patchers): every Mods\<X>\ with ModInfo.xml is a plugin + patcher folder
       │   ([MultiFolderLoader] baseDir = Mods/ in doorstop_config.ini; also reads plugins\ and patchers\ subfolders)
       ├ UL Cecil patcher (class Patcher in UndeadLegacy.dll) rewrites Assembly-CSharp IN MEMORY (see below)
       └ Chainloader: UL BaseUnityPlugin H_UndeadLegacy.Awake
            - new Harmony("H_UndeadLegacy").PatchAll()   (~424 [HarmonyPatch] classes)
            - registers UL's 48 NetPackages, redirects the worlds search path
          + plugin "com.shinei.ul.packageidfix" (NetPackage id fallback, Harmony id of the same name)
 └ game ModManager.LoadMods  -- REPLACED by UL (H_ModManager), see "Mod loading"
    └ IModApi.InitMod for each mod in folder order (UL's own InitMod only applies render settings)
 └ localization (UL loader), XUi, startup XML (events, rwgmixer, archetypes, loadingscreen, subtitles, videos)
 └ the rest of the XML loads when a world starts / server configs arrive
```

Consequences:
- **Every UL Harmony patch is in place before any IModApi mod runs.** Your patches stack on top of UL's; to run after UL on the same method use `[HarmonyAfter("H_UndeadLegacy")]`.
- **The Harmony that runs is BepInEx's HarmonyX 2.9.0.0 (`BepInEx\core\0Harmony.dll`)**, not the 2.13 in `Mods\0_TFP_Harmony` (UL skips that mod). Compile against 2.9 (`build-mod.ps1` does) or APIs newer than 2.9 throw `MissingMethodException` at runtime.
- To play an EAC server (none run UL), set `enabled = false` in `doorstop_config.ini`; BepInEx and all of UL's code then stop loading.

## The Cecil patcher (why you compile against a dumped assembly)

`Patcher.Patch` (UndeadLegacy.dll) adds to `Assembly-CSharp` before it loads:
- Enum values: `PassiveEffects` (+43, e.g. `CargoCapacity`, `Resist*`, `Stat*Max`), `EnumGamePrefs` (+20 world settings), `GameInfoInt` (+19), `GameInfoBool` (+3), `GameInfoString.UndeadLegacyVersion`, `TileEntityType` (+21), `MinEventTypes` (`onSelfPreview`, `onSelfEquipmentChanged`, `onSelfViewChanged`, `ULM_onSelfOpenWindow`, `ULM_onSelfCloseWindow`), `ChallengeObjectiveType` (+5), `EquipmentSlots.Eyes` (12) and `Face` (13), inserted before `Count`.
- Fields: `PlayerActionsLocal.InventorySlot11/12`, `PlayerActionsGUI.LockSelectedSlot/GuiKeyboardSpace`, `PlayerActionsVehicle.ToggleTopLight/ToggleSiren/ChangeSeatPrev/ChangeSeatNext`, `DisplayInfoEntry.{StatForStack, StatDisplayEmpty, ShowInvertedFill, IgnorePlayer, StatMaxValue, StatIcon, StatIconColor, Suffix, StringFormat}`, `TileEntitySecure.isLockpicked`, `TileEntityLootContainer.variantHelperPrimary/Secondary`, `Recipe.outputs`.
- Makes `ItemActionAttack.canShowOverlay/isShowOverlay` public.

The `Assembly-CSharp.dll` on disk lacks all of that. `scripts/dump-patched-assembly.ps1` gets the in-memory version (BepInEx `DumpAssemblies`, restored afterwards) into `%LOCALAPPDATA%\7dtd-modding\<game>-UL<ver>\ref\`, and `build-mod.ps1` / `decompile.ps1` prefer it. It is still publicized. Smoke-tested: a mod compiled against it reads `PlayerActionsLocal.InventorySlot11` and `EquipmentSlots.Eyes` at runtime. **Equipment slot indexes differ from vanilla** (`Count` moved up by 2): never hard-code enum numbers.

## Mod loading (UL replaces `ModManager.LoadMods`)

- It loads **one** folder: `%APPDATA%\7DaysToDie\Mods` (the user data dir) **if that folder exists**, otherwise `<game>\Mods`. Vanilla loads both. **Never create `%APPDATA%\7DaysToDie\Mods`**: the game Mods folder (UL's ModInfo, XML, localization, XUi) would stop loading, while BepInEx would still run UL's code from `<game>\Mods`, leaving a half-loaded UL. Put client mods in `<game>\Mods\<Name>`.
- Folders load in `Array.Sort` order of full paths (case-insensitive culture order in practice). `0_TFP_Harmony` is skipped.
- ModInfo V2 (`<xml><Name value=.../>...`) and V1 (`<ModInfo>`) both parse. UL forces its own version string to 2.7.40.
- Because MultiFolderLoader also scans every mod folder, a mod DLL can be a **BepInEx plugin** (`[BepInPlugin]` + `BaseUnityPlugin`, reference `BepInEx.dll` with `build-mod.ps1 -BepInEx`). That runs before ModManager and before most game init: useful only if you must patch something that runs before `InitMod` (mod loading, localization loader, early statics) or ship a Cecil patcher. The smoke test showed a plain IModApi DLL in a mod folder is loaded once (no duplicate assembly). Default to IModApi.

## Localization (UL replaces `Localization.LoadPatchDictionaries`)

Per mod it loads `<mod>\Config\Localization.txt` and then `<mod>\Config\Localization\<Language>.txt` (English, Brazilian, SChinese, TChinese, French, German, Italian, Japanese, Korean, Polish, Russian, Spanish, Turkish). Format is the vanilla CSV with a header line (`Key,File,Type,UsedInMainMenu,NoTranslate,english,...`). A `.csv` file is ignored. Log line: `[MODS] Loading localization from mod: <Name>`. Mod localization loads at startup only (not when entering a game). On join the server also pushes its own patched localization (`NetPackageLocalization` → `Localization.LoadServerPatchDictionary`), merged **on top of** the client's: your keys survive unless the server defines the same key, so prefix keys with your mod name.

## Paths UL moves

| What | Where under UL |
|---|---|
| Saves | `%APPDATA%\7DaysToDie\UndeadLegacy\Saves` (+ `SavesLocal`); serveradmin.xml lives there too |
| Generated worlds | `%APPDATA%\7DaysToDie\UndeadLegacy\GeneratedWorlds` |
| XML cache | `%APPDATA%\7DaysToDie\UndeadLegacy\XmlCache`. Only used when `EnableXmlCache = True` in ModSettings.ini; keyed by a hash over the mod files, so editing a mod's XML invalidates it. If XML changes "don't apply" in single player, check this first, and clear the cache with UL's xmlcache console command |
| UL settings | `<game>\Mods\UndeadLegacy\ModSettings.ini` (`[UI] [General] [Video] [System]`) |
| Logs | unchanged: `%APPDATA%\7DaysToDie\logs\output_log_client__*.txt`; BepInEx also writes `<game>\BepInEx\LogOutput.log` (mirrors the game log with `[Info : Console]` prefixes, plus preloader lines) |

`DataLoader` path prefix `#Mods/...?asset` resolves to `<game>\Mods\...` bundles (UL's `.ulm` files are Unity asset bundles), and `@:` means Addressables.

## Multiplayer handshake and networking

- The server publishes `GameInfoString.UndeadLegacyVersion`; the server browser colours a mismatch red. UL's join-time check (`H_ConnectionManager`, method named `Prefix2`) is **not** a Harmony prefix, so it never runs. Nothing checks client-only mods.
- `NetPackageManager`'s static ctor scans for `NetPackage` subclasses while UL's BepInEx plugin loads, **before any IModApi mod**. UL injects its own 48 packages by reflection. A client mod's own `NetPackage` class would be unknown on both sides. **A client-only mod must never send a custom NetPackage** (the server would not know it); use vanilla or UL packages the server already has, or stay local.
- On join the server sends all gameplay XML plus `XUi_Common/{styles,controls}` and `XUi/{styles,controls,windows,xui}` (log: `Received config file '...' from server`). Not sent: `rwgmixer`, `gamestages`, `spawning`, `loadingscreen`, `subtitles`, `videos`, `XUi_Menu/*`, code. (Localization is sent but merged, see above.) So under UL the in-game UI a player sees is the **server's** UL XUi.

## Reading UL settings and state from a client mod

- Settings: public static fields on `ULM_Settings` (e.g. `ShowRangedCrosshair`, `ShowMeleeCrosshair`, `MovementFOVEffects`, `ShowFloatingDamageNumbers`, `UIScale`, `EnableXmlCache`), or `ULM_Settings.GetValue/GetInt/GetFloat/GetBool(section, key)`. Don't write your settings into ModSettings.ini: a UL update overwrites it, the parser stops at the first blank line, and a duplicate key name wins across sections. Keep your own file (for example next to your DLL, or under `%APPDATA%\7DaysToDie\<YourMod>`).
- Logging helpers: `ULM.Message/Warning/Error` (prefix `[Undead Legacy]`). Use your own `Log.Out("[MyMod] ...")` instead so log greps stay clear.
- Soft dependency (mod works with and without UL): `AccessTools.TypeByName("ULM_Settings")`, then read fields by reflection (see `patterns.md`). Hard dependency: `build-mod.ps1 -UL` and reference UL types directly; the mod then fails to load without UL.

## Finding what UL already patches

`scripts/find-ul-patches.ps1 <VanillaType> [-Method <name>] [-Raw]` lists UL patches on that type, which kinds (Prefix/Postfix/Transpiler/ReversePatch), and flags prefixes that can skip vanilla. UL's usual pattern for a full replacement is a `bool Prefix` that returns false plus a `Postfix` that sets `__result`. If you patch the same method:
- a vanilla-bound prefix of yours may never matter, because UL's prefix skips the original (your prefix still runs unless UL's runs first and you lack `[HarmonyBefore]`; HarmonyX runs all prefixes, but a skipped original means only postfixes see the result);
- to change the final result, postfix with `[HarmonyAfter("H_UndeadLegacy")]`;
- read UL's replacement code before deciding, since it often does what vanilla did plus extras.
