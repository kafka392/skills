---
name: 7dtd-modding
description: Build, debug and review mods for 7 Days to Die (7DTD / 7D2D) - ModInfo.xml, XML/XPath config patches, XUi UI windows, Localization, and C# Harmony DLL mods compiled against the game's assemblies. Use whenever the user wants to create, fix, audit or extend a 7 Days to Die mod, make a client-side-only or server-side mod, decompile game code to find a hook, add keybinds or UI to the game, investigate item loss/duplication or multiplayer desync in a mod, or test mods on a local dedicated server - even if they only say "7 days", "7d2d", "the zombie game mod" or point at a Mods folder.
---

# 7 Days to Die modding

> **V2.x install with Undead Legacy (BepInEx `winhttp.dll` in the game root, `Mods\UndeadLegacy`)?** Use the `7dtd-ul-client-mods` skill. Its loader, Harmony version, UI and many V2.6 API names differ from these V3.x notes (see its `references/v26-api.md`).

Field notes from real 7DTD V3.x mod work: what the game actually does, not what old forum posts say. Game internals change between releases, so treat member names here as starting points and **confirm them against the decompiled build installed on the machine** before relying on them.

## First five minutes on any task

1. **Find the install and version.** Default Steam path: `C:\Program Files (x86)\Steam\steamapps\common\7 Days To Die`. Version: newest `%APPDATA%\7DaysToDie\logs\output_log_client__*.txt`, line `INF Version: V x.y (bNN)`.
2. **Ask where it will run** if it is not obvious: single player, player-hosted, or dedicated server; EAC on or off; which side the user can install on. This decides everything below (see *Where code runs*).
3. **Inventory existing mods** (`Mods/*/ModInfo.xml`) so you do not duplicate a feature or fight another mod's Harmony patches.
4. **Decompile before writing code.** Never guess a method name or signature. See `references/toolchain.md`; `scripts/decompile.ps1` does it in one step.
5. **Read the newest log** after every test run. `[MODS]` lines show what loaded; exceptions name the patch that failed.

## Mod anatomy

```
Mods/<ModName>/
  ModInfo.xml            required
  Config/*.xml           XPath patches applied to the game's Data/Config files of the same name
  Config/XUi_*/...       XPath patches for UI (XUi_Common, XUi_InGame, XUi_Menu)
  Config/Localization.csv  extra text keys (header: Key,File,Type,UsedInMainMenu,NoTranslate,english)
  <ModName>.dll          optional C# code; any class implementing IModApi gets InitMod(Mod) called
  <ModName>.cs           keep the source next to the DLL so the next person can rebuild it
```

ModInfo.xml (V1+ format):
```xml
<?xml version="1.0" encoding="UTF-8" ?>
<xml>
	<Name value="MyMod" />            <!-- unique, no spaces -->
	<DisplayName value="My Mod" />
	<Version value="1.0.0" />
	<Description value="Client-side: what it does. Server install needed? say so." />
	<Author value="" />
	<Website value="" />
</xml>
```

- Mods load **alphabetically by folder name**, from `%APPDATA%\7DaysToDie\Mods` (user data dir) and from `<game>\Mods`. A companion mod that must initialise after `FooMod` can simply be named `FooModSomething`.
- DLL mods need `0_TFP_Harmony` (ships with the game) and **EAC off**. XML-only mods work with EAC on.
- The game's `Assembly-CSharp.dll` is **publicized**: members marked `[PublicizedFrom(...)]` in decompiled code are public in the real DLL, so private fields/methods can be used directly. Overriding a publicized `protected` member still needs `public override`.

## Where code runs (the rule that breaks most "client-side" mods)

When a client joins a server, the server sends its own copies of the config files and **they replace the client's patched ones**. Confirmed via the client log line `Received config file '<name>' from server`: items, blocks, loot, recipes, progression, buffs, entityclasses, entitygroups, traders, quests, sounds, vehicles, ... **and `XUi_Common/*`, `XUi_InGame/*`**.

Consequences:
- **Stats, stack sizes, bag size, loot, recipes, new items/blocks** can only be changed by installing on the server.
- **Client-only mods must be C# (Harmony).** A client's `Config/XUi_InGame` patches are ignored on a modded server. To add in-game UI from a client-only mod, inject the window XML from code (pattern in `references/xui-and-input.md`).
- Local-only on the client: `XUi_Menu`, `Localization.csv`, graphics, audio, input, camera, the local player's movement and inventory handling.
- The server trusts clients a lot (inventory, tile-entity contents, movement). That makes cheats easy; do not write them. Also: **a client that writes shared state without the server's lock will corrupt it for everyone.**

Full details, including tile-entity locking, land claims and settings sync: `references/multiplayer.md`. Read it before touching containers, workstations, vehicles or anything another player can see.

## Workflow for a C# mod

1. Decompile (`scripts/decompile.ps1`), then search the output for the UI text, localization key, class or packet involved. Read the whole method you will patch, plus its callers.
2. Pick the narrowest hook: a postfix on a controller's `Update`/`OnOpen`, a prefix that replaces one method, a binding value. Prefer changing values over re-implementing logic. When you must re-implement (e.g. a list builder), copy vanilla's logic faithfully and say so in a comment.
3. Write the mod in the house style: an `IModApi` init class calling `new Harmony(id).PatchAll()`, one `[HarmonyPatch]` class per hook, and a header comment explaining **why** each hook exists. For patches on another mod's types, resolve them at runtime with `AccessTools.TypeByName` and log a warning when missing.
4. Build with `scripts/build-mod.ps1 -ModDir <path>`.
5. Test on a local dedicated server as well as single player (`references/testing.md`). Single player hides most multiplayer bugs because the client *is* the server.
6. Tell the user exactly what was and was not verified, and which players/servers need the mod installed.

## Hard-won rules

- **Never modify a container, workstation or other tile entity from a client without holding its lock** via `LockManager` (V2+/V3). V3 allows one lock per player; requesting a second force-unlocks them. See `references/multiplayer.md`.
- **Moving items: shrink the source first, then add to the target**, working on `Clone()`s and writing back exact remainders. A loop that keeps using a stack after it was placed duplicates it.
- **Read server-authoritative settings from `GameStats`, not `GamePrefs`.** On a client, `GamePrefs` are the local menu values (e.g. `EnumGamePrefs.LandClaimSize`); `GameStats.GetInt(EnumGameStats.LandClaimSize)` is what the server uses.
- **Adding actions to a vanilla `PlayerActionSet` is unsafe.** Its save blob is parsed by action name; removing the mod later can make InControl reset every binding in that set. Give mod keybinds their own action set and pref key.
- **Controls menu tabs have a fixed number of rows** (22 in V3.2). Adding entries to a full tab overflows it; put mod bindings in a tab with room (e.g. "Other").
- **Harmony parameter names differ between builds.** Where that bites, use positional `__0`, `__1`.
- **Match the in-game look**: `headerbg` template, `[darkGrey]` body, `[black]` borders. Add `globalopacitymod="0"` to backgrounds that must stay opaque when the player lowers UI opacity. Main-menu styling looks wrong in game.

## References

| File | Read when |
|---|---|
| `references/toolchain.md` | compiling, decompiling, reflection without tools, logs, publicized assembly |
| `references/multiplayer.md` | anything touching shared world state, containers, land claims, locks, what the server sends |
| `references/xui-and-input.md` | UI windows, controllers, bindings, styling, popups, item-slot input, keybinds, localization |
| `references/testing.md` | running a local dedicated server, two-client tests, what to check in logs |

Scripts (PowerShell 7 or Windows PowerShell):
- `scripts/decompile.ps1 [-Out <dir>] [-Assembly <dll>] [-Type <FullTypeName>]` downloads `ilspycmd` from NuGet if needed and decompiles the game (or another mod's DLL).
- `scripts/build-mod.ps1 -ModDir <mod folder> [-Extra <dll>,...]` compiles `<ModDir>\*.cs` into `<ModDir>\<folder name>.dll` against the game's assemblies.
