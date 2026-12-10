# Multiplayer: who owns what, and how not to lose items

Verified against V3.2. Re-check names in the decompiled build.

## What the server sends to clients

On join, the server streams its patched config files and they **replace** the client's own (log: `Received config file '<name>' from server`). Observed list: events, materials, physicsbodies, painting, shapes, blocks, progression, buffs, misc, items, item_modifiers, entityclasses, qualityinfo, sounds, recipes, blockplaceholders, loot, entitygroups, utilityai, vehicles, weathersurvival, archetypes, challenges, quests, traders, npc, dialogs, ui_display, nav_objects, gameevents, twitch, dmscontent, biomes, worldglobal, sandbox_overrides, **XUi_Common/styles, XUi_Common/templates, XUi_InGame/styles, XUi_InGame/templates, XUi_InGame/windows, XUi_InGame/xui**. Block and item ID mappings are also sent.

Not sent (client-local): `XUi_Menu/*`, `Localization.csv` (mods' `Config/Localization.csv` still load locally), and all code.

So:
| Change | Must be installed on |
|---|---|
| Item/block/loot/recipe/progression/buff/entity XML | server (clients get it automatically) |
| In-game UI XML (`XUi_InGame`, `XUi_Common`) | server (sent to clients); client-only UI must be injected from C# |
| Harmony code that runs on the client (UI, input, local player) | each client that wants it |
| Harmony code that runs on the server (spawning, AI, loot generation, server-side checks) | server |
| Code that runs on both | both, and it must work when only one side has it |

Detect the side at runtime: `GameManager.IsDedicatedServer`, `SingletonMonoBehaviour<ConnectionManager>.Instance.IsServer` / `.IsClient`, `GameManager.Instance.World.IsRemote()`. In single player and on a player host the local game **is** the server, so "works in single player" proves nothing about dedicated servers.

## Settings: GameStats vs GamePrefs

`GamePrefs` are local preferences (on a client, whatever its own menus hold). The server's effective settings reach clients as **`GameStats`** (`GameStats.GetInt(EnumGameStats.LandClaimSize)`, `LandClaimExpiryTime`, `GameModeId`, ...). A client reading `GamePrefs.GetInt(EnumGamePrefs.LandClaimSize)` gets the wrong number on a server with non-default settings. Published server info (what the browser shows) is in `ConnectionManager.Instance.LastGameServerInfo` (`GameInfoInt`, `GameInfoBool`, `GameInfoString`).

## Tile entities (containers, workstations, signs, ...)

- Each client holds a **copy** of every loaded tile entity. `te.SetModified()` on a client sends the **entire** state to the server (`NetPackageTileEntity`), and the server accepts it without checking locks, then rebroadcasts to nearby clients.
- While a player has a container open (`IsUserAccessing()` on *their* client), their client **discards incoming item data** for it (see `TEFeatureStorage.Read`). When they close it, or change any slot, their client sends its own stale copy and overwrites the server's.
- Therefore **writing to a container without holding its lock loses items**: anyone who has it open will wipe your change. Vanilla prevents this by locking; a mod must too.
- Modern storage is `TileEntityComposite` with features. Get the pieces with `te.GetSelfOrFeature<ITileEntityLootable>()`, `GetSelfOrFeature<ILockable>()`, `GetSelfOrFeature<TEFeatureLandClaim>()`. The lock target vanilla uses for storage is the **`TEFeatureStorage` feature itself, channel 0**. Lock the same object, or the server will happily grant two locks at once.
- `ITileEntityLootable` gives `items`, `bPlayerStorage`, `HasSlotLocksSupport`/`SlotLocks` (player-locked slots inside the box), `UpdateSlot(i, stack)`, `TryStackItem`, `AddItem`, `HasItem`. Note `AddItem` stores a clone and does **not** zero the stack you passed in.
- Access checks vanilla applies before opening a box: not jammed (`TEFeatureStorage.isJammed`), and `ILockable` either unlocked or `IsUserAllowed(PlatformManager.InternalLocalUserIdentifier)`. The server does **not** re-check passwords when granting a lock, so a mod must check on the client.
- Iterate tile entities in an area by chunk (`world.GetChunkFromWorldPos(pos) as Chunk`, `chunk.GetTileEntities().list`) rather than calling `GetTileEntity` on every block.

## LockManager (V2+/V3 locking)

```
client: LockManager.Instance.LockRequestLocal(target)            -> NetPackageLockRequest
server: LockRequestServer: refuses if another player holds it; target.CanLockOnServer;
        on success target.OnLockedServer (storage: PopulateTE + SetModified, which sends fresh contents first)
        -> NetPackageLockResponse
client: LockManager.LockResponse -> target.OnLockedLocal(success)  (storage: opens loot window / "in use" tooltip)
... work ...
client: te.SetModified(); then unlock
server: UnlockRequestServer -> target.OnUnlockedServer -> NetPackageLockResponse (unlock)
client: LockManager.UnlockResponse
```
Rules:
- **One lock set per player.** If a player who already holds a lock requests another, the server force-unlocks them and the request fails. Up to 5 targets can be locked in one request, all or nothing.
- `LockRequestLocal` refuses while a previous request is pending (`pendingClientLocks`).
- The client sends keep-alives automatically (`NetPackageInventoryKeepOpen` every 2.5 s). The server force-unlocks after 10 s without one.
- `LockManager.UnlockRequestLocal()` also calls `CloseAllOpenModalWindows()`. To release a lock without closing the player's UI, send `NetPackageManager.GetPackage<NetPackageLockRequest>().Setup()` (the no-argument overload is the unlock request) and wait for `UnlockResponse`.
- To use a lock for background work (no loot window), Harmony-prefix the target's `OnLockedLocal` (e.g. `TEFeatureStorage.OnLockedLocal`) and swallow the call for your own requests. Remember requests that timed out, and if a late grant arrives, unlock it immediately.
- Host / single player: `LockRequestLocal` runs the server path synchronously. For background work there, skip targets with `LockManager.Instance.IsLockedServer(target)` and write directly on the main thread.
- Same order as vanilla when finishing: `SetModified()` first, then unlock.

## Moving items safely

- Work on `stack.Clone()`; never keep using a stack object after it has been placed somewhere.
- Remove from the source (or reduce it to the exact remainder) and add to the target within the same frame; source first.
- Player backpack: `xui.PlayerInventory.Backpack` (`Bag`): `GetSlots()` returns the live array, `SetSlot(i, stack)`.
- UI slot controllers: set `XUiC_ItemStack.ItemStack`, which fires `SlotChangedEvent` so the owning grid updates its backend (backpack, toolbelt, container TE). This is the same path vanilla drag-and-drop uses and is safe for an open container the player already holds the lock for.
- Respect locks: vanilla slot lock `XUiC_ItemStack.UserLockedSlot`, container `SlotLocks`, quest items (`stack.CanMoveTo(StackLocationTypes.LootContainer)`), and any flags other mods keep (e.g. in `XUiController.CustomAttributes`).
- Stacking: `target.CanStackPartlyWith(source, out int count)` honours the max stack size and item compatibility.

## Land claims and allies

- Claim size and expiry: `GameStats` `LandClaimSize`, `LandClaimExpiryTime`. A claim protects a square column: |dx| and |dz| ≤ (size-1)/2, full height.
- Claim blocks per chunk: `chunk.IndexedBlocks["lpblock"]` (local positions, add `chunk.GetWorldPos()`). Only claims whose `TEFeatureLandClaim.IsPrimary()` count.
- Owner: `GameManager.Instance.GetPersistentPlayerList().GetLandProtectionBlockOwner(pos)`, valid while `world.IsLandProtectionValidForPlayer(owner)`.
- Local player: `persistentPlayerList.GetPlayerDataFromEntityID(player.entityId)` (or `GameManager.Instance.persistentLocalPlayer`). Relationship: same object = self, `owner.IsAlly(me)` = ally.
- Vanilla helper: `world.GetLandClaimOwner(pos, me)` returns `EnumLandClaimOwner.Self/Ally/Other/None` (first match, not nearest).

## Client input that is also read by vanilla

If your trigger is a button vanilla also handles (e.g. right mouse = drag half a stack in `XUiC_ItemStack.Update`), clear vanilla's pending state after you act (e.g. `itemStack.lastClicked = false`) so the same press does not also trigger the vanilla action.
