# Code patterns for client-only mods on V2.6 + Undead Legacy

All snippets compile against the UL-patched V2.6 b14 assembly with HarmonyX 2.9 (2026-10-05). Patterns 1 and 3 ran in a headless smoke test. **Patterns 2, 4 and 5 compile and use verified hook points, but were not exercised in a live multiplayer session**; say so when you ship them.

## 1. Entry point

```csharp
using System.Reflection;
using HarmonyLib;

public class MyModInit : IModApi
{
    public static Mod ModInstance;
    public const string HarmonyId = "<author>.MyMod";

    public void InitMod(Mod _modInstance)
    {
        ModInstance = _modInstance;
        if (GameManager.IsDedicatedServer) return;          // client-only: inert on a server install
        new Harmony(HarmonyId).PatchAll(Assembly.GetExecutingAssembly());
        Log.Out($"[MyMod] {ModInstance.VersionString} loaded");
    }
}
```
`ModInfo.xml` (V2 format; `Name` = `[0-9a-zA-Z_-]+`, `DisplayName` must not be empty):
```xml
<?xml version="1.0" encoding="UTF-8" ?>
<xml>
	<Name value="MyMod" />
	<DisplayName value="My Mod" />
	<Version value="1.0.0" />
	<Description value="Client-side only. Works on Undead Legacy servers without a server install." />
	<Author value="" />
	<Website value="" />
</xml>
```
Text: `Config/Localization.txt` with header `Key,File,Type,UsedInMainMenu,NoTranslate,english`. Prefix every key with the mod name, because server localization is merged over yours.

## 2. Client-side re-apply of UI XML (survives the server's XUi)

Ship normal XPath patches in `Config/XUi/windows.xml` etc. In single player and on a host they apply the usual way. This prefix re-applies them to the copies a **remote** server sends. Use it for presentation only; never for items, recipes, loot, buffs or anything the server simulates (that is a desync at best, a cheat at worst).

```csharp
[HarmonyPatch(typeof(XmlPatcher), nameof(XmlPatcher.ApplyConditionalXmlBlocks))]
public static class ClientXmlReapply
{
    static readonly string[] Allowed = { "XUi/windows", "XUi/xui", "XUi/controls", "XUi/styles", "XUi_Common/controls", "XUi_Common/styles" };

    static void Prefix(string _xmlName, XmlFile _xmlFile, XmlPatcher.EEvaluator _evaluator)
    {
        if (_evaluator != XmlPatcher.EEvaluator.Client || !Allowed.Contains(_xmlName)) return;
        var cm = SingletonMonoBehaviour<ConnectionManager>.Instance;
        if (cm == null || cm.IsServer || !cm.IsClient) return;     // SP / host: Config/ already applied
        var info = WorldStaticData.xmlsToLoad.FirstOrDefault(x => x.XmlName == _xmlName);
        if (info == null || info.WasReceivedFromServer != WorldStaticData.EClientFileState.Received) return; // LoadLocal: already patched
        string path = Path.Combine(MyModInit.ModInstance.Path, "Config", _xmlName + ".xml");
        if (!File.Exists(path)) return;
        XmlFile patch = XmlPatcher.ReadPatchXmlWithFixedModFolders(MyModInit.ModInstance, path);
        if (patch?.XmlDoc?.Root == null) return;
        bool ok = XmlPatcher.PatchXml(_xmlFile, patch.XmlDoc.Root, patch, MyModInit.ModInstance);
        Log.Out($"[MyMod] re-applied {_xmlName}.xml to server config ({(ok ? "ok" : "some patches did not apply")})");
    }
}
```
Why the guards: `ApplyConditionalXmlBlocks` runs with `EEvaluator.Host` and then `Client` for every **locally** loaded config too (the headless test showed both for `XUi_Common/styles`), and once with `Client` for each config received in `WorldStaticData.handleReceivedConfigs`. Without the `IsServer` and `Received` checks your patches would apply twice in single player. XPaths must target **UL's** XUi (the server's), so write them against `Mods\UndeadLegacy\Config\XUi\*.xml`, and wrap in `<conditional><if cond="mod_loaded('UndeadLegacy')">` if the mod should also work without UL.

## 3. Soft dependency on UL

```csharp
public static class UL
{
    static readonly Type settings = AccessTools.TypeByName("ULM_Settings");
    public static bool Present => settings != null;
    public static int GetInt(string field, int fallback)
    {
        var f = settings == null ? null : AccessTools.Field(settings, field);
        return f == null ? fallback : Convert.ToInt32(f.GetValue(null));
    }
}
// UL.GetInt("ShowRangedCrosshair", 1)
```
For UL's own controller types (e.g. `XUiC_ULM_BackpackGrid`), patch them with `[HarmonyPatch]` + a `TargetMethod()` that uses `AccessTools.Method(AccessTools.TypeByName("XUiC_ULM_BackpackGrid"), "...")`, and add a `Prepare()` that returns false when the type is missing. The mod then loads cleanly without UL.

## 4. Run after UL on a method UL replaces

```csharp
[HarmonyPatch(typeof(EntityPlayerLocal), "LateUpdate")]
[HarmonyAfter("H_UndeadLegacy")]
public static class AfterUlLateUpdate
{
    static void Postfix(EntityPlayerLocal __instance)
    {
        if (__instance.playerCamera == null) return;
        // final word on camera / FOV this frame
    }
}
```
Same idea for any method `find-ul-patches.ps1` flags as "prefix can SKIP vanilla": your **prefix** on it still runs, but vanilla's body may not. Put your logic in a postfix after UL's, or patch UL's replacement method directly.

## 5. Inject a client-only window (V2.6 names)

Keep the window XML **outside `Config/`** (e.g. `<mod>/XUi/MyWindow.xml`, root `<window name="myModWindow" controller="MyWindow, MyMod" ...>`), so neither the XML loader nor the server touches it.

```csharp
[HarmonyPatch(typeof(XUiFromXml), nameof(XUiFromXml.GetWindowGroupNames))]
public static class InjectMyWindow
{
    const string Name = "myModWindow";
    static XElement windowXml;

    static void Prefix()
    {
        XElement root = XUiFromXml.mainXuiXml?.XmlDoc?.Root;
        if (root == null || XUiFromXml.windowData == null) return;
        XElement ruleset = root.Elements("ruleset").FirstOrDefault(r =>
            r.Elements("window_group").Any(g => (string)g.Attribute("name") == "backpack"));
        if (ruleset == null) return;                                   // main menu XUi
        if (windowXml == null)
            windowXml = XElement.Load(Path.Combine(MyModInit.ModInstance.Path, "XUi", "MyWindow.xml"));
        if (!XUiFromXml.windowData.ContainsKey(Name))
        {
            XUiFromXml.windowData[Name] = new XElement(windowXml);
            XUiFromXml.usedWindows[Name] = 0;
        }
        if (!ruleset.Elements("window_group").Any(g => (string)g.Attribute("name") == Name))
            ruleset.Add(new XElement("window_group", new XAttribute("name", Name), new XAttribute("actionSet", "false"),
                new XElement("window", new XAttribute("name", Name))));
    }
}
```
`XUi.LoadAsync` calls `GetWindowGroupNames` after the (possibly server-sent) `XUi/xui` is in place, so this runs on every UI rebuild. The window can use UL styles and templates (`ulmWindowBG`, `[ulmWindowBackground]`, `ulmButton*`) because the server's UL XUi_Common/XUi are loaded. Open it with `xui.playerUI.windowManager.Open(Name, false)`. The rest of the V3.2 controller and binding advice in `7dtd-modding/references/xui-and-input.md` holds, except the renamed members in `v26-api.md`.

## 6. Own keybind set

Follow `7dtd-modding/references/xui-and-input.md` → Keybinds, with the V2.6 names from `v26-api.md`: save from a postfix on `GameOptionsManager.SaveControls`, snapshot and restore your set yourself around `XUiC_OptionsControls.storeCurrentBindings` / `OnClose`, and plan for 24 cells per Controls tab. Avoid UL's defaults (`-`, `=`, `L`, middle mouse; vehicle `Q`, `R`, `1`, `2`).

## 7. Things a client-only mod must not do here

- Send a custom `NetPackage` (the server doesn't have the class, so the client gets disconnected or the server throws).
- Write container or tile-entity contents without the V2.6 TE lock (`GameManager.TELockServer`); see `v26-api.md`. Better: don't write shared state from a client mod at all.
- Change gameplay XML on the client: the server's copy wins, and forcing it through pattern 2 desyncs.
- Create `%APPDATA%\7DaysToDie\Mods` (UL would stop loading `<game>\Mods`).
- Patch vanilla types UL no longer instantiates (`XUiC_Backpack`) and expect it to fire.
