# Testing mods, including on a local dedicated server

Single player and player-hosted games run client and server in one process, which hides the bugs that matter most (config override, tile-entity sync, locks, GameStats vs GamePrefs). Test anything multiplayer-relevant against a dedicated server.

## Option A: dedicated server from the game install (quickest)

The client install can run headless as a server. `<game>\startdedicated.bat` sets the Steam app id and runs:
```
7DaysToDie.exe -logfile "<game>\output_log__<ts>.txt" -quit -batchmode -nographics -configfile=serverconfig.xml -dedicated
```
(`-dedicated` must be last.) Steps:
1. Copy `serverconfig.xml` to e.g. `serverconfig.local.xml` and edit it:
   - `EACEnabled` = `false` (DLL mods)
   - `ServerVisibility` = `0` (not listed), `ServerPort` `26900`
   - `UserDataFolder` = an absolute path such as `D:\7dtd-testserver` so the server's saves (and its `Mods` in user data) stay apart from your own
   - `GameWorld` = `Navezgane` (no world generation wait), `GameName` = something disposable
   - `TelnetEnabled` `true`, `TelnetPort` `8081` for console commands (`telnet 127.0.0.1 8081`), or the web dashboard (`WebDashboardEnabled`)
2. Start it by running the command line above with `-configfile=serverconfig.local.xml` (the batch file hard-codes `serverconfig.xml`, so either edit a copy of it or launch the exe directly). Follow the server log until it reports the game has started and stops scrolling; the process has no window.
3. Start the game normally and join with **Connect to IP** → `127.0.0.1`, port `26900`.

Caveat: server and client share `<game>\Mods`. That is fine for mods meant for both sides, but it **cannot prove a mod is client-only**, and client-only UI code will also load on the server. Guard server-irrelevant code with `GameManager.IsDedicatedServer`. Mods can also live in the user data folder (`%APPDATA%\7DaysToDie\Mods` for the client, `<UserDataFolder>\Mods` for a server started with a custom `UserDataFolder`), which lets you give the server extra mods the client doesn't have, but not the reverse.

## Option B: separate dedicated server install (faithful)

Install the "7 Days to Die Dedicated Server" tool (Steam Library → Tools, or SteamCMD app **294420**) into its own folder. It has its own `Mods`, `serverconfig.xml`, a start script and `7DaysToDieServer.exe` (the game's `startdedicated.bat` already prefers that exe when present). Put only server-side mods there and client-only mods only in the game's `Mods`. This reproduces a real hosted server: the client log will show `Received config file ...` for everything the server overrides. Keep the server's game version equal to the client's (same Steam branch).

## Two-player scenarios

Many multiplayer bugs need a second player (box open by someone else, allied claims, shared containers). Options: a friend joining your local server over LAN or VPN (forward/allow UDP/TCP 26900-26903), or a second PC. Two copies of the client on one Steam account are not practical. When a second player isn't available, say so and list the scenarios that stay untested.

## What to check after each run

1. Client log: `[MODS] Loaded Mod: <name>` for yours; `Loading Patch: ...`; no `Exception` mentioning your types; `[XUi]` errors if you inject UI.
2. Server log (for server-side code): the same, plus any warnings from `[LockManager]`, `NetPackage...`, `Block type changed`.
3. Functional checklist written for the user in plain steps: what to click and what should happen, including the "should not happen" cases (nothing duplicated, nothing lost, vanilla behaviour unchanged when your trigger isn't used).
4. Rejoin, or restart the server, and re-check persistent data (containers, keybinds, saved prefs).

## Useful console commands (F1, or telnet on a server)

`help` lists everything on the running build. Commonly used: `dm` (debug menu), `cm` (creative menu), `giveself <item> [qty]`, `settime`, `lp` (list players), `le` (list entities), `kick`, `shutdown`, `version`. Admin rights on a server come from the admin file (`AdminFileName` in serverconfig, stored in the server's user data folder).
