# V2.6 game API: what changed from the V3.2 notes

The general skill `7dtd-modding` (references `multiplayer.md`, `xui-and-input.md`, `toolchain.md`, `testing.md`) was written for V3.2. This file lists every point checked against V2.6 (b14) on 2026-10-05. **Anything not listed here was checked and holds.** Line numbers refer to the decompile in `%LOCALAPPDATA%\7dtd-modding\V2.6-b14-UL2.7.40\src\Assembly-CSharp` (3,992 files).

## Files and folders

| V3.2 notes say | V2.6 reality |
|---|---|
| `Config/XUi_InGame/{styles,templates,windows,xui}.xml` | `Config/XUi/{styles,controls,windows,xui}.xml` (WorldStaticData.cs:126-131) |
| `templates.xml` | `controls.xml` in XUi_Common, XUi and XUi_Menu |
| `Config/Localization.csv`, `Data/Config/Localization.csv` | `Config/Localization.txt`, `Data/Config/Localization.txt`, same CSV header. Under UL also `Config/Localization/<Language>.txt` |
| Localization never sent by the server | sent and merged over the client's (`NetPackageLocalization`) |
| Mods from `%APPDATA%` and `<game>` merged alphabetically | vanilla: two passes (user dir sorted, then game dir sorted), TFP_Harmony moved first (ModManager.cs:48-96). **UL: only one folder, see ul-internals.md** |
| ModInfo V1 or V2 | use V2. `Name` must match `^[0-9a-zA-Z_\-]+$`; `DisplayName` required and non-empty or the mod is rejected; duplicate `Name` ignored (Mod.cs:334-421) |

Holds: IModApi `void InitMod(Mod _modInstance)`; `Mod.Path/Name/FolderName/DisplayName/VersionString`; publicized assembly (`[PublicizedFrom]` everywhere, including protected abstracts); DLL mods blocked with EAC on.

## Multiplayer

- **No `LockManager` in V2.6.** Containers lock through `GameManager.TELockServer(clrIdx, blockPos, lootEntityId, entityIdThatOpenedIt, customUi)`, sent as `NetPackageTELock(TELockType.LockServer)` (GameManager.cs:5213).
  - Server side: if that entity already holds **any** lock, the request is **silently dropped, with no reply**. If another live player holds this TE, the server sends `DeniedAccess`. Otherwise it records `lockedTileEntities[te] = entityId`, calls `OpenTileEntityUi`, and sends `AccessClient`.
  - Client: `TEAccessClient` → `OpenTileEntityUi` → `lootContainerOpened` (5346, 5376) opens the loot window.
  - Unlock: `TEUnlockServer(clrIdx, pos, lootEntityId, allowContainerDestroy)` (5254). Locks clear on disconnect and chunk unload.
  - There are no keep-alives and no timeout. The lock key is the TileEntity itself (composite or legacy), not a feature.
  - UL replaces `TELockServer`, `TEUnlockServer`, `TEAccessClient` and `OpenTileEntityUi`, but only diverts when `customUi` contains `ULM_LOCK=`. Everything else follows the vanilla path above.
  - A background ("no window") lock means intercepting `GameManager.OpenTileEntityUi` / `lootContainerOpened` for your own request. Because a second request is dropped silently, you need your own timeout. In practice, avoid client mods that write containers.
- Tile entities: `TileEntityComposite` / `TEFeatureStorage` exist, but **most secure loot is still the legacy `TileEntitySecureLootContainer`** (13 blocks versus 6 using TEFeatureStorage). Handle both: `te as ITileEntityLootable` / `GetSelfOrFeature<ITileEntityLootable>()`. `TEFeatureStorage.Read` still discards incoming items while the local user is accessing it. `isJammed` does not exist.
- `ITileEntityLootable`: `TryStackItem(int _startIndex, ItemStack)` returns `(bool anyMoved, bool allMoved)`. `UpdateSlot`, `AddItem`, `HasItem` hold.
- Stacking: `ItemStack.CanStackPartlyWith(ItemStack)` returns bool, plus `CanStackPartly(ref int count)` (ItemStack.cs:194-206). The `out int` overload is gone.
- Quest items: no `CanMoveTo`; use `ItemClass.IsQuestItem` (the slot sets `QuestLock`).
- Land claims: `TileEntityLandClaim` (no `TEFeatureLandClaim`); primary check is static `BlockLandClaim.IsPrimary(BlockValue)`. Allies: `owner.ACL?.Contains(me.PrimaryId)` (no `IsAlly`, World.cs:3770). `IndexedBlocks["lpblock"]`, `GetLandProtectionBlockOwner`, `IsLandProtectionValidForPlayer`, `GetLandClaimOwner`, `persistentLocalPlayer` hold.
- Holds: GameStats vs GamePrefs (`EnumGameStats.LandClaimSize` …), side detection (`GameManager.IsDedicatedServer`, `ConnectionManager.IsServer/IsClient`, `World.IsRemote()`, `LastGameServerInfo`), `Bag.GetSlots/SetSlot`, `WorldStaticData.handleReceivedConfigs`, `XmlPatcher.ApplyConditionalXmlBlocks(string, XmlFile, MicroStopwatch, EEvaluator, Action)` and `PatchXml(XmlFile, XElement, XmlFile, Mod)`.

## XUi

- **Injecting a window from code** (V3.2 pattern in `7dtd-modding/references/xui-and-input.md`):
  - The root is `XUiFromXml.mainXuiXml.XmlDoc.Root` (an `XmlFile`, :107), not `mainXuiXmlRoot`.
  - `<window_group>` elements sit **inside `<ruleset>`** elements. `GetWindowGroupNames(out List<string>)` (:280) and `LoadXui` (:299) only read `root.Elements("ruleset")`, so add your group to the ruleset that contains the `backpack` group.
  - The attribute is camelCase **`actionSet`** (:336); lowercase `actionset` is ignored.
  - `windowData` and `usedWindows` hold.
- Under UL the ruleset `default` has `scale="1.05"` (vanilla 1.255): UL UI pixels are smaller. Size things relative to UL windows, not vanilla.
- Holds: controller name resolution (incl. assembly-qualified), binding walk-up, `GetBindingValueInternal(ref string, string)`, `RefreshBindings`, `GetChildById` (case-insensitive), `GetChildByType`, `GetParentByType`, event styles (press, hover, scroll, drag, held), `EHoldType.HoldTimed`, templates `simplebutton`, `textfield`, `combobox`, `popupMenu`, TextInput events/attributes, `globalopacitymod`, `foregroundlayer`, colour styles `[black] [darkGrey] [mediumGrey] [lightGrey] [white]`.
- Gone or renamed:
  - `headerbg` template: none. Headers are `<panel name="header" height="43" backgroundspritename="ui_game_panel_header">`. XUi_Common has a `boxbg` template (darkGrey, menu_empty3px, black border, `globalopacitymod=0`). **Under UL use UL's styles instead** (ui-under-ul.md).
  - `tooltip` template: none.
  - Popup menu: `xui.currentPopupMenu.Setup(Vector2i offset, XUiView origin)` (no title), then `AddItem(new XUiC_PopupMenuItem.Entry(text, icon, ...))`; slider entries via the double overload.
  - `xui.GetMouseXUiPosition()` and `view.GetXUiRect()` don't exist. `GetXUiScreenSize`, `GetWindow`, `Position`, `TryUpdatePosition` exist.
  - Cursor stack: `xui.dragAndDrop.CurrentStack` / `.PickUpType` (XUi.cs:364), not `DragAndDropWindow`.
- Item slots (`XUiC_ItemStack`):
  - Hover test is `UICamera.hoveredObject == ViewComponent.UiTransform.gameObject && EventOnPress` (:803), not `UiTransformIsHovered`.
  - `ItemStack` setter fires the change event only when the value differs.
  - The enum is nested: `XUiC_ItemStack.StackLocationTypes { Backpack, ToolBelt, LootContainer, Equipment, Creative, Vehicle, Workstation, Merge, DewCollector, Cosmetics, Part }`.
  - No `XUiC_BagContainer`; vehicles use `XUiC_VehicleContainer`.
  - No "GUI Middle Click" action.
  - Members that hold: `StackLocation`, `IsLocked`, `StackLock`, `UserLockedSlot`, `AllowDropping`, `isDragAndDrop`, `lastClicked`, `isOver`, `CustomAttributes`.

## Input / keybinds

- `PlayerActionsBase` (`CreateActions`, `CreateDefaultKeyboardBindings`, `CreateDefaultJoystickBindings`), InControl `CreatePlayerAction`, `PlayerActionData.ActionUserData(nameKey, descKey, ActionGroup, EAppliesToInputType = Both, allowRebind = true, allowMultiple = false, doNotDisplay = false, defaultOnStartup = true)`, `ActionGroup(nameKey, descKey, priority, ActionTab)`, `PlayerActionData.TabOther`: hold. Desc keys default to `nameKey.Replace("Name","") + "Desc"`.
- Saving: static `GameOptionsManager.SaveControls()` / `LoadControls()`, keys `"ActionSet_" + set.Name` (GameOptionsManager.cs:756-792). `GameOptionsControls` is gone. Patch `SaveControls` to save your own set under your own `SdPlayerPrefs` key.
- Controls menu: `XUiC_OptionsControls.createControlsEntries` uses a fixed array of 5 sets (:318-414). **Each tab is a 2×12 grid = 24 cells** (not 22 rows). Every extra group costs 2 spacer cells, plus 1 pad cell for an odd action count. There is no paging, so overflowing throws.
- Revert-on-cancel: `storeCurrentBindings` (:482) and `OnClose` (:510) are on `XUiC_OptionsControls` (no `...Base` class). `OnClose` restores through `LoadActionSetsFromStrings`, which expects exactly the count of `PlayerInputManager.ActionSets`. A mod set isn't in that array, so snapshot and restore it yourself.
- Under UL the vanilla sets carry extra UL actions; see ui-under-ul.md for UL's default keys.

## Toolchain / testing

- Holds: Managed paths and reference DLLs, Roslyn `csc -nostdlib`, ilspycmd via NuGet, `startdedicated.bat` and serverconfig fields (EACEnabled, UserDataFolder, ServerVisibility, Telnet*, WebDashboardEnabled, AdminFileName), `GameManager.ShowTooltip(EntityPlayerLocal, string, ...)`.
- **Under UL**:
  - Compile against `BepInEx\core\0Harmony.dll` (2.9) and the dumped Assembly-CSharp, not `Mods\0_TFP_Harmony`.
  - A dedicated server started from the client install also loads BepInEx + UL, because `winhttp.dll` sits in the game root.
  - Saves go to `%APPDATA%\7DaysToDie\UndeadLegacy\Saves`, so a test server with a custom `UserDataFolder` still nests `UndeadLegacy\Saves` under it.
