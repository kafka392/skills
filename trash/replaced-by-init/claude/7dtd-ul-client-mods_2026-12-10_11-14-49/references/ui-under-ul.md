# UI, input, HUD and camera under Undead Legacy

Checked against UL 2.7.40 on V2.6 b14 (2026-10-05). Paths: `C` = `Mods\UndeadLegacy\Config`, `D` = decompiled UL source (`decompile.ps1 -UL`). On a UL server the in-game XUi a client renders is the **server's** copy of these files. A public UL server normally runs stock UL, so this is what players see.

## Windows UL rebuilds

UL removes and re-adds these windows under the same names with its own controllers (C\XUi\windows.xml:10-91 removes, definitions below):

| Window | Window controller | Grid / slot |
|---|---|---|
| `windowBackpack` (:2583) | `ULM_BackpackWindow` | grid `inventory` 50×6, controller `ULM_BackpackGrid`, template `ulmStackBackpack`, stack controller `ULM_ItemStackInventory`, `stack_type="Backpack"` |
| `windowLooting` (:2529) | `ULM_LootWindow` | grid `inventory` 64×8, `ULM_LootContainer`, `ulmStackLooting` |
| `windowVehicleStorage` (:2474) | `ULM_VehicleContainer` | grid named `queue` |
| `windowToolbelt` (:1225) | `ULM_HUD_Toolbelt` | inner rect keeps `controller="Toolbelt"`; 12-wide grids `inventory` and `inventory2`, `ulmStackToolbelt` |
| `windowCompass` (:1607) | `ULM_CompassWindow` | |
| `windowTacticalHud` (:1276) | `ULM_HUD_Central` | UL crosshair + hit marker |
| `CharacterFrameWindow` (:117) | `ULM_CharacterFrameWindow` | |

Also rebuilt: item info panel, crafting, quest, skills (group recreated), trader, tooltip, `junkDrone`, `powerspotlight`.

Class hierarchy (what your patches will actually hit):
- `XUiC_ULM_BackpackGrid : XUiC_ItemStackGrid`. It is **not** `XUiC_Backpack`. Patches on `XUiC_Backpack` never fire, and `GetChildByType<XUiC_Backpack>()` returns null.
- `ULM_ItemStack : XUiC_ItemStack`. Patches on `XUiC_ItemStack` members still apply (unless UL overrides that virtual).
- `ULM_LootWindow`, `ULM_LootContainer`, `ULM_VehicleContainer`, `ULM_CompassWindow` and `ULM_ItemInfoWindow` subclass the vanilla controllers.
- `ULM_HUD_Toolbelt` and `ULM_BackpackWindow` are plain `XUiController`.
- The stash buttons still use vanilla `ContainerStandardControls`, but UL replaces `XUiM_LootContainer.StashItems` with its own logic.

Window groups keep their names (`backpack`, `looting`, `vehicleStorage`, `radial` → `ULM_Radial`, `toolbelt`). The `toolbelt` HUD group drops vanilla `HUDLeftStatBars`, `HUDRightStatBars`, `windowLocation` and `windowRecipeTracker`, and adds `windowHudLeft`, `windowHudRight`, `windowTacticalHud`, `windowFloatingDamageNumbers`, `windowToolbeltTooltip` and others. Add your own HUD window to the `toolbelt` group (from code), not next to vanilla stat bars.

Global UI hooks:
- XUi `scale` 1.05 (vanilla 1.255); `H_XUi` records it in `ULM_Settings.UIScale`.
- `H_BackgroundOpacityModifier` adds up to +0.35 background opacity.
- `H_XUiView.ParseAttribute` lets `sound` / `sound_play_on_hover` load `#bundle?asset` / `@file:` audio.
- `H_XUi_FallThrough.Update` returns false when no UI object is hovered.

## Matching UL's look

From C\XUi_Common\styles.xml and controls.xml:
- Labels are not upper-cased (:2).
- Colours:
  - `[ulmWindowBackground]` 43,51,47 (:56)
  - `[bgDefault]` 255,255,255,40 and `[bgStrong]` 255,255,255,50 (:96-97)
  - `[labelColor2]` beige 222,206,163 (:32)
  - `[hoverColor]` 0,255,135 and `[selectedColor]` 100,255,135 (:36-37)
  - tier colours at :59-64
- Window frame: sprite `ulmWindowBG` plus textures `ulmWindowTL/TM/TR/BL/BM/BR` from `#Mods/UndeadLegacy/Resources/Subquake_UserInterface.ulm` (:183-219).
- Headers: `ulmHeaderNoIcon` / `ulmHeaderLabel`. 90 px slot: `ulmStack90`.
- Button sounds: `[sfx_btn_*]` (:82-93).
- Common controls (XUi_Common): `background` and `ulmBackground` (controller `ULM_DynamicBG`, :49/:83); `pager` → `ULM_Paging`; a replaced `togglebutton`.
- XUi controls: `ulmSort` (:1061), `ulmMoveToStorage` / `ulmMoveToBackpack` (:910/:919), `ulmSearchInventory` (:1037), `ulmButton*`, stack templates `ulmStackBackpack` (:1473), `ulmStackToolbelt` (:1493), `ulmStack90` (:1533), `ulmStackLooting` (:1455), `ulmStackVehicle` (:1436), `ulmEquipmentStack` (:1390). Vanilla `item_stack` is unused; `drag_item_stack` uses `ULM_ItemStack` (controls.xml:287).
- XUi_Menu controls: `ulmComboBox` (:233), `ulmKeyboardBindingEntry` (:217), `optionVideo` (:194), `ulmButtonTab` (:37).
- Atlases: ItemIconAtlas, ItemIconAtlasGrey, UIActiveItems, UIAltAtlas, UIAtlas, UIBackground, UIScrollTab, UISkills, UIStack.

These styles come from the server's XUi_Common, so a client-injected window can use them on a UL server. Vanilla main-menu styling looks out of place in game.

## Options menu

- `optionsGeneral` → `ULM_OptionsGeneral` (XUi_Menu\windows.xml:1104).
- `optionsVideo` → `ULM_OptionsVideo` (:1162), with a scrolling `headerUI` tab (:1267). It binds a hard-coded list of child ids (XUiC_ULM_OptionsVideo.cs:77-96), so a row you add there is ignored by UL's controller.
- `optionsControls` and `optionsAudio` keep vanilla controllers.
- XUi_Menu is not server-sent, so client XML patches to it work. Any patch must target UL's element names: for example, the video options use `<optionVideo>` rows and the tab key `headerDisplay`. See the memory note about the Frame Forge fix: use `<conditional><if cond="mod_loaded('UndeadLegacy')">`.
- For a mod settings page: add a new tab to optionsVideo's `TabSelector` (5 columns, UL uses 4) with your own controller, or ship a separate window. Store settings in your own file, never in ModSettings.ini.
- `H_Options` is **not** about client options. It adds 20 world GamePrefs, grows the GamePrefs array to 512, and sets the FOV combo max to 120.

## Keybinds

UL actions (fields added by the Cecil patcher, defaults set in D\H_KeyBindings.cs):

| Action | Set / group | Default |
|---|---|---|
| `Inventory11`, `Inventory12` | PlayerActionsLocal, Toolbelt group (also appended to `InventoryActions`) | `-`, `=` |
| `GUILockSlot` | PlayerActionsGUI, UI group | `L` |
| `GUIKeyboardSpace` | PlayerActionsGUI | `Space` |
| `ToggleTopLight`, `ToggleSiren` | PlayerActionsVehicle | `Q`, `R` |
| `ChangeSeatPrev`, `ChangeSeatNext` | PlayerActionsVehicle | `1`, `2` |

Other inputs UL uses:
- `FocusCopyBlock` (middle mouse) moved to the Toolbelt group and used in normal play (H_PlayerMoveController.cs:150).
- Jump, for double jump.
- Run + Reload on tanks.
- Raw `KeyCode`s only in the lockpick and cipher minigames.

Avoid these in defaults: `-`, `=`, `L` and `Space` in GUI, **middle mouse**, and in vehicles `Q`, `R`, `1`, `2`.

Controls menu (UL's XUi_Menu, :781): each tab is 2×12 = 24 cells. UL's extra actions already fill tabs; rough count: Movement about 22/24, Toolbelt about 15, Vehicle about 16. Count at runtime before adding a group, or put your actions in "Other". Use your own action set and save key (v26-api.md).

## Inventory hooks UL takes over

"Taken" = UL prefix returns false (vanilla body skipped; usually a UL postfix supplies the result).

- `XUiC_ItemStack`:
  - postfixes on `set_ItemStack`, `LockStack`, `UnlockStack`, `updateLockTypeIcon`
  - `HandleMoveToPreferredLocation` is taken only for an empty or locked stack, or with UL's recycler open
- Toolbelt is **12 slots**: `Inventory.PUBLIC_SLOTS_PLAYMODE` and `SHIFT_KEY_SLOT_OFFSET` return 12; `get_PUBLIC_SLOTS` is transpiled 10→12 / 20→24. Never hard-code 10.
- UL has its own slot-lock system (`GUILockSlot`, `LockStack`/`UnlockStack` postfixes). Respect `XUiC_ItemStack.StackLock`/`IsLocked`/`UserLockedSlot` before moving anything.
- Loot:
  - taken: `TileEntityLootContainer.read/write`, `XUiM_LootContainer.StashItems`, `XUiC_LootContainer.HandleLootSlotChangedEvent/SetSlots`, `XUiC_LootWindow.Update/SetTileEntityChest`, `LootManager.LootContainerOpened`, `EntityPlayer.GetLootStage`
  - postfixes: copy constructor, `CopyLootContainerDataFromOther`, `UpgradeDowngradeFrom`, `OpenContainer`, `UpdateSlot`, `Reset`
- Vehicle storage: `XUiC_VehicleContainer.Update` taken, `SetSlots` replaced via reverse patch, `Init` postfix.
- `XUiC_CollectedItemList` (pickup notifications): `AddIconNotification`, `AddItemStack`, `RemoveItemStack`, `updateEntries`, `removeLastEntry` all taken.
- `EntityPlayerLocal.callInventoryChanged` prefix recalculates UL's weight (carry weight is a UL system, `PassiveEffects.StatWeightMax` etc.).
- `TileEntity` saving: UL replaces `TileEntity.Instantiate` with its own TE classes (`TileEntityULM_*`).

## Crosshair, HUD, camera, combat feedback

- **Crosshair:** `GetCrosshairType` is taken on `ItemClass`, `ItemActionMelee`, `ItemActionDynamic` and `ItemActionDynamicMelee`. The melee `Plus` becomes `None`, and UL draws its own crosshair in `XUiC_ULM_HUD_Central`. The ranged crosshair depends on `ULM_Settings.ShowRangedCrosshair` (0 off, 1 hidden while aiming). UL also replaces the soft cursor (`SoftCursor.SetCursorVisible`).
- **Hit marker:** UL shows `symbol_target_hit` while the player has buff `ulmBuffTargetHit` (windows.xml:1277). Don't add a second one.
- **Camera shake:** `EntityPlayerLocal.DamageEntity` is taken. UL calls the original, then `shakeCamera(dir, 0.5, strength*4)`.
- **FOV:** `EntityPlayerLocal.LateUpdate` is **fully replaced** (H_FOVRunPatch). Outside ADS it sets `playerCamera.fieldOfView` from the FOV option every frame; run-FOV only applies if `MovementFOVEffects` is on. Any FOV or camera change you make earlier in the frame is overwritten. Apply yours in a `LateUpdate` postfix with `[HarmonyAfter("H_UndeadLegacy")]`, or in a component that runs later.
- **Damage response:** `EntityAlive.ProcessDamageResponseLocal` is fully replaced (H_Equipment.cs:274-283), with UL's hit reactions and notifications. Floating damage numbers are UL's (`ShowFloatingDamageNumbers`), via prefixes that return true on `Block.OnBlockDamaged` and `ProcessDamageResponseLocal`.
- **Movement:**
  - `EntityPlayerLocal.OnUpdateLive` prefix sets the `_running`/`_walking` cvars
  - `EndJump` fires `onSelfLandJump`
  - `GetSpeedModifier` is taken
  - `PlayerMoveController.Update` postfix handles vehicle keys and double jump
- **View:** FPV legs (`SetFirstPersonView`, `switchModelView`, `SetCameraAttachedToPlayer`, `AfterPlayerRespawn`, `SetAlive`, `Kill`), vehicle FPV camera (`MoveByInput`, `AttachToEntity`), `Camera.ScreenToViewportPoint` clamped to 0-1, `isShowOverlay` taken (block health).
- **Compass:** `XUiC_CompassWindow.Init/Update/GetBindingValueInternal` are taken when the window is UL's.
