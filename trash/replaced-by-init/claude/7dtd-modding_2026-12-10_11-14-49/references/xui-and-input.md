# XUi, item slots, keybinds, localization

## XUi basics

- Files: `XUi_Common/{styles,templates}.xml`, `XUi_InGame/{styles,templates,windows,xui}.xml`, `XUi_Menu/...`. `xui.xml` lists `<window_group name=...>` elements, each referencing windows by name; `windows.xml` defines the windows.
- `controller="Foo"` resolves to class `XUiC_Foo` (via `ReflectionHelpers.GetTypeWithPrefix`). For a mod class use an assembly-qualified name: `controller="MyWindow, MyModAssembly"` → `XUiC_MyWindow` in `MyModAssembly.dll`.
- Elements without a controller get a plain `XUiController`. Look children up recursively with `GetChildById("name")` (case-insensitive view ID) and `GetChildByType<T>()`.
- **Bindings** `{name}` resolve by walking up the controller chain from the view's controller until some controller's `GetBindingValueInternal(ref string value, string name)` returns true. A window controller can therefore feed labels nested in plain rects. Call `RefreshBindings()` on the controller that answered after data changes.
- `{# expr}` / `{% expr}` are NCalc expressions; `${param}` are template parameters.
- Templates worth reusing (see `XUi_Common/templates.xml`): `headerbg`, `simplebutton` (controller `SimpleButton`, `OnPressed` event, `Enabled`), `combobox` (`type="ComboBoxInt|ComboBoxFloat|..."`), `textfield` (controller `TextInput`: `Text`, `OnChangeHandler(sender, text, changeFromCode)`, `OnSubmitHandler`, attributes `validation="integer"`, `character_limit`, `focus_on_open`, `on_return="submit"`), `popupMenu`, `tooltip`.
- Event styles on plain rects/buttons: `style="press, hover, scroll, drag, held"` enable `OnPress`, `OnHover`, `OnScroll`, `OnDrag`, `OnHold` on that element's controller. Subscribe from your window controller: `GetChildById("hit").OnDrag += ...`. `OnHold` with `EHoldType.HoldTimed` gives auto-repeat for held arrow buttons.
- Sprites: `sprite`, `type="sliced|filled"`, `filledsprite` with `fill="{0..1}"`, item icons via `atlas="ItemIconAtlas" sprite="{iconname}"` (icon name: `itemValue.GetPropertyOverride("CustomIcon", itemClass.GetIconName())`, tint `itemClass.GetIconTint(itemValue)` formatted with `CachedStringFormatterXuiRgbaColor`). Common UI sprites: `menu_empty`, `menu_empty2px`, `menu_empty3px`, `ui_game_symbol_arrow_left/right`, `ui_game_symbol_*`.
- Colours from styles: `[black]`, `[darkGrey]` (64), `[mediumGrey]` (96), `[lightGrey]` (128), `[white]`. In-game panels are black header bar (`headerbg`) + `[darkGrey]` body + `[black]` `menu_empty3px` border.
- Opacity: image views multiply alpha by the player's UI background/foreground opacity options unless `globalopacitymod="0"`. Use it on popup backgrounds that must stay solid. `foregroundlayer="true"` uses the foreground setting.

## Adding a window from a client-only mod

Server-sent XUi replaces local `Config/XUi_InGame` patches, so ship the window XML outside `Config/` and inject it right before window groups are built:

```csharp
[HarmonyPatch(typeof(XUiFromXml), "GetWindowGroupNames")]
public class Patch_Inject { public static void Prefix() {
    XElement root = XUiFromXml.mainXuiXmlRoot;                       // xui.xml root currently loading
    if (root == null || XUiFromXml.windowData == null) return;
    if (!root.Elements("window_group").Any(g => (string)g.Attribute("name") == "backpack")) return; // in-game UI only, not menu
    if (!XUiFromXml.windowData.ContainsKey("myWindow")) {
        XUiFromXml.windowData["myWindow"] = new XElement(myWindowXml);   // loaded from the mod folder in InitMod
        XUiFromXml.usedWindows["myWindow"] = 0;
    }
    if (!root.Elements("window_group").Any(g => (string)g.Attribute("name") == "myWindow"))
        root.Add(new XElement("window_group", new XAttribute("name", "myWindow"), new XAttribute("actionset", "false"),
                 new XElement("window", new XAttribute("name", "myWindow"))));
}}
```
The UI is rebuilt after server configs arrive; this prefix runs each time. Templates and styles in the injected XML resolve against whatever the server sent (vanilla ones are always there).

Open/close as a non-modal popup over other windows: `xui.playerUI.windowManager.Open(windowGroup, false)` / `.Close(windowGroup)`; `IsOpen` on the controller. Position: `viewComponent.Position = new Vector2i(x, y); viewComponent.TryUpdatePosition();`. XUi coordinates are centred on the screen, y up, window pivot top-left. `xui.GetMouseXUiPosition()`, `xui.GetXUiScreenSize()`, and `view.GetXUiRect()` (screen-space rect, includes stack-panel scaling) share that space, so you can centre on another window with `xui.GetWindow("windowBackpack").GetXUiRect().center`. Close on outside click by checking `cursor.GetMouseButtonDown(...)` against your own rect in `Update`; skip the frame you opened on.

Vanilla also has `xui.PopupMenuWindow` (`XUiC_PopupMenu.Setup(offset, title).AddItem(new XUiC_PopupMenuItem.Entry(...)).Show()`): a cursor popup with button and slider entries that closes on outside click. Good for quick menus; its layout is fixed.

## Moving or changing existing UI from code

When the server owns the XUi, change it at runtime: e.g. postfix `XUiC_BackpackWindow.OnOpen`, find `GetChildById("btnSort").ViewComponent`, set `Position`, call `TryUpdatePosition()`. Override a visibility binding by postfixing the controller's `GetBindingValueInternal` and setting `__0`/`__result` for that binding name.

## Item slots (`XUiC_ItemStack`)

- Input is polled in `XUiC_ItemStack.Update` via `xui.playerUI.CursorController.GetMouseButton[Down|Up](UICamera.MouseButton.Left|Right|Middle)` while `isOver && ViewComponent.UiTransformIsHovered`. Middle click is bound (`GUI Middle Click`) but unused on slots. A postfix on `Update` gated on `isOver` is a cheap way to add a slot action.
- Useful members: `ItemStack` (setter fires `SlotChangedEvent`), `StackLocation` (`Backpack, ToolBelt, LootContainer, Vehicle, Workstation, ...`), `IsLocked`, `StackLock`, `UserLockedSlot`, `AllowDropping`, `isDragAndDrop`, `lastClicked`, `CustomAttributes`.
- Owning grid: `GetParentByType<XUiC_ItemStackGrid>()`; grids expose `GetItemStackControllers()` and `FindFirstEmptySlot()`. Subclasses: `XUiC_Backpack`, `XUiC_Toolbelt`, `XUiC_LootContainer`, `XUiC_BagContainer` (vehicles), workstation grids. `XUiC_RequiredItemStack` = tool/fuel slots.
- Cursor ("held") stack: `xui.DragAndDropWindow.CurrentStack` and `.PickUpType`.

## Keybinds

- Input is InControl. Game action sets derive from `PlayerActionsBase` (`CreateActions`, `CreateDefaultKeyboardBindings`, `CreateDefaultJoystickBindings`, all public overrides). `CreatePlayerAction("Name")`, `action.UserData = new PlayerActionData.ActionUserData(nameKey, descKey, group, EAppliesToInputType.KbdMouseOnly)`, `action.AddDefaultBinding(Mouse.MiddleButton | Key.Alt ...)`. Read with `WasPressed`/`IsPressed`. A new set registers itself with InputManager and stays enabled.
- Mouse buttons cannot carry modifiers in one binding. For "Alt+Right-click", use two actions (the button and a modifier) and require both.
- **Own set, own save key.** Vanilla sets are saved as base64 blobs under `ActionSet_<name>` (`GameOptionsControls.Save/Load`) and parsed by action name; unknown trailing entries can throw and reset the whole set. Save yours with `SdPlayerPrefs.SetString("<MyMod>_Bindings", set.Save())` from a postfix on `GameOptionsControls.Save`, load it on first use.
- Show them in Options → Controls: the list is built in `XUiC_OptionsControls.createControlsEntries` from a fixed array of sets. Re-implement it in a prefix with your set appended; guard against running past the tab's row count (22 rows per tab in V3.2). Create your own `PlayerActionData.ActionGroup(nameKey, null, priority, PlayerActionData.TabOther)`. Also mirror revert-on-cancel: postfix `XUiC_OptionsControlsBase.storeCurrentBindings` (snapshot) and `OnClose` (restore).
- Conflict detection in the rebind dialog only compares within the same action set (plus `ActionSetUserData.bindingsConflictWithSet`).

## Localization

`Mods/<Mod>/Config/Localization.csv`, loaded locally even on servers:
```
Key,File,Type,UsedInMainMenu,NoTranslate,english
myModActionName,UI,Controls Dialog,x,,My Action
myModActionDesc,UI,Controls Dialog,x,,What it does.
```
Put `x` in `UsedInMainMenu` for keys used in menus (Options). `Localization.Get(key)` returns the key itself when missing, so raw keys on screen mean the file did not load or the key is misspelled. Action/group description keys default to the name key with `Name` → `Desc`.
