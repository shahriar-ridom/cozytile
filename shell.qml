//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "config"
import "services"
import "modules/bar"
import "modules/clock"
import "modules/launcher"
import "modules/search"
import "modules/island"
import "modules/audio"
import "modules/power"
import "modules/settings"
import "modules/wallpaper"
import "modules/stage"
import "modules/dock"
import "modules/updates"

ShellRoot {
    // singletons load lazily; WallpaperService restores the saved wallpaper on creation; night light must run its schedule from startup
    Component.onCompleted: { NightLightService.tick(); RecentService.maxApps; FrostService.enabled; WallpaperService.files; StageService.rev; UpdateService.count; }  // touch: starts recording opened apps

    // instant keybind: a Hyprland global shortcut (no `qs ipc` process to spawn, which costs ~300 ms)
    GlobalShortcut { appid: "cozytile"; name: "overview"; description: "Toggle the desktop overview"; onPressed: UiState.toggle("overview") }

    // ---- keybind entry points: `qs -c cozytile ipc call <target> <function>` ----
    IpcHandler {
        target: "launcher"
        function toggle(): void { UiState.toggle("launcher"); }
        function open(): void { UiState.closeAll(); UiState.launcher = true; }
        // open pre-filled, e.g. `ipc call launcher search "5 km to miles"`
        function search(text: string): void { UiState.closeAll(); UiState.launcherQuery = text; UiState.launcher = true; }
        function close(): void { UiState.launcher = false; }
        // launch by desktop-entry id, e.g. `ipc call launcher launch org.gnome.Calculator`
        function launch(id: string): bool {
            const e = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
            if (!e) return false;
            e.execute();
            return true;
        }
    }
    IpcHandler {
        target: "search"
        function toggle(): void { UiState.toggleSearch(UiState.searchX); }
        function close(): void { UiState.search = false; }
    }
    IpcHandler {
        target: "notifications"
        function toggle(): void { UiState.toggleIsland(); }     // notifications live in the island
        function clear(): void { NotificationService.clearAll(); }
        function dnd(): void { NotificationService.toggleDnd(); }
    }
    IpcHandler {
        target: "island"
        function toggle(): void { UiState.toggleIsland(); }
        function close(): void { UiState.islandOpenOn = ""; }
    }
    IpcHandler {
        target: "timer"
        // spec: 5m, 90s, 1h30m, 25:00; a bare number means minutes
        function start(spec: string): bool { return TimerService.start(TimerService.parse(spec), ""); }
        function stop(): void { TimerService.stop(); }
        function toggle(): void { TimerService.toggle(); }
        function add(spec: string): void { TimerService.add(TimerService.parse(spec)); }
        function status(): string { return TimerService.active ? TimerService.format(TimerService.remaining) + (TimerService.paused ? " (paused)" : "") : "idle"; }
    }
    IpcHandler {
        target: "clock"
        function toggle(): void { DesktopClockService.toggle(); }
        function move(): void { DesktopClockService.set("enabled", true); DesktopClockService.editing = !DesktopClockService.editing; }
        function on(): void { DesktopClockService.set("enabled", true); }
        function off(): void { DesktopClockService.set("enabled", false); }
        // minimal | stacked | analog
        function style(name: string): void { if (["minimal", "stacked", "analog"].indexOf(name) >= 0) DesktopClockService.set("style", name); }
    }
    IpcHandler {
        target: "keys"
        // called by Hyprland binds on Caps/Num/Scroll lock; re-reads the lock state
        function refresh(): void { LockKeysService.refresh(); }
        // debug: pretend a lock changed (which = caps|num|scroll)
        function test(which: string, on: bool): void {
            LockKeysService._apply(which === "caps" ? on : LockKeysService.caps, which === "num" ? on : LockKeysService.num, which === "scroll" ? on : LockKeysService.scroll);
        }
    }
    IpcHandler {
        target: "power"
        function toggle(): void { UiState.toggle("power"); }
    }
    IpcHandler {
        target: "updates"
        function toggle(): void { UiState.toggle("updates"); }
        function check(): void { UpdateService.check(); }
        // upgrade everything pending (repos, AUR, Flatpak)
        function run(): void { UpdateService.update(); }
        function status(): string { return UpdateService.running ? UpdateService.stage + " " + Math.round(UpdateService.progress * 100) + "%" : UpdateService.count + " pending"; }
    }
    IpcHandler {
        target: "settings"
        function toggle(): void { UiState.toggle("settings"); }
        // open on a page: appearance | bar | general | display | windows | input | autostart | power | about
        function open(page: string): void { UiState.closeAll(); UiState.settingsPage = page; UiState.settings = true; }
    }
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { UiState.toggle("wallpaper"); }
        function set(path: string): void { WallpaperService.set(path, ""); }
        // theme the whole desktop from the wallpaper: on | off | toggle
        function theming(mode: string): void { ThemeService.setTheming(mode === "toggle" ? !Settings.wallpaperTheming : mode === "on"); }
    }
    IpcHandler {
        target: "workspace"
        function goto(id: int): void { HyprlandService.focusWorkspace(id); }
        function next(): void { HyprlandService.stepWorkspace(1); }
        function prev(): void { HyprlandService.stepWorkspace(-1); }
    }
    IpcHandler {
        target: "stage"
        function toggle(): void { StageService.setEnabled(!StageService.enabled); }
        // bird's-eye overview of all desktops and windows (keybind, or hover the screen edge)
        function overview(): void { UiState.toggle("overview"); }
        function create(name: string): void { StageService.activate(StageService.create(name, "")); }
        function switchTo(name: string): bool {
            const q = name.toLowerCase();
            const s = StageService.stages.find(x => x.name.toLowerCase() === q || x.id === name);
            if (!s) return false;
            StageService.activate(s.id);
            return true;
        }
        function goto(n: int): void { StageService.activateIndex(n - 1); }
        function next(): void { StageService.cycle(1); }
        function prev(): void { StageService.cycle(-1); }
        function moveWindow(n: int): void { const s = StageService.stages[n - 1]; if (s) StageService.moveFocused(s.id); }
        function rename(from: string, to: string): void { const s = StageService.stages.find(x => x.name === from); if (s) StageService.rename(s.id, to); }
        function remove(name: string): void { const s = StageService.stages.find(x => x.name === name); if (s) StageService.remove(s.id); }
        function rule(cls: string, stage: string): void { const s = StageService.stages.find(x => x.name === stage); if (s) StageService.addRule(cls, s.id); }
        function list(): string { return StageService.stages.map(s => (s.id === StageService.activeId ? "* " : "  ") + s.id + " " + s.name + " (" + StageService.windows(s.id).length + ")").join("\n"); }
    }
    IpcHandler {
        target: "dock"
        function toggle(): void { DockService.toggle(); }
        // add a folder stack (a directory, or "recent")
        function addStack(path: string): void { DockService.addStack(path); }
        // open a quick tool's panel on the focused screen: clipboard, screenshot, notes, system
        function tool(id: string): void { DockService.openTool(id); }
        // force a mode: normal, hidden, gaming; "auto" (or anything else) goes back to detecting it
        function mode(name: string): void { DockService.modeOverride = ["normal", "hidden", "gaming"].indexOf(name) >= 0 ? name : ""; }
        function gaming(): void { DockService.toggleGaming(); }
        // launch or focus the nth app in the dock (1-based)
        function item(n: int): void { DockService.activateNth(n); }
    }
    IpcHandler {
        target: "theme"
        function next(): void { Theme.next(); }
        function set(name: string): void { Theme.apply(name); }
        function get(): string { return Theme.name; }
        // derive the optional "wallpaper" theme from an image (matugen), without touching other themes
        function fromImage(path: string): void { ThemeService.generate(path); }
    }
    IpcHandler {
        target: "frost"
        function toggle(): void { FrostService.toggle(); }
        function on(): void { FrostService.set(true); }
        function off(): void { FrostService.set(false); }
        function get(): bool { return FrostService.enabled; }
    }
    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLightService.toggle(); }
        function on(): void { NightLightService.set({ enabled: true }); }
        function off(): void { NightLightService.set({ enabled: false }); }
        // kelvin, e.g. 4000 (lower is warmer)
        function temperature(k: int): void { NightLightService.setTemperature(k); }
        // software dimming, 20..100 percent
        function dim(percent: int): void { NightLightService.setGamma(percent); }
        function status(): string { return NightLightService.status + " · " + NightLightService.temperature + " K · " + NightLightService.gamma + "%"; }
    }
    IpcHandler {
        target: "audio"
        function up(): void { AudioService.changeVolume(0.05); }
        function down(): void { AudioService.changeVolume(-0.05); }
        function mute(): void { AudioService.toggleMute(); }
        function micMute(): void { AudioService.toggleMic(); }
    }
    IpcHandler {
        target: "brightness"
        function up(): void { BrightnessService.change("brightness", 5); }
        function down(): void { BrightnessService.change("brightness", -5); }
        function kbdUp(): void { BrightnessService.change("kbd", 10); }
        function kbdDown(): void { BrightnessService.change("kbd", -10); }
    }

    // ---- per-screen bar (follows monitor hotplug) ----
    Variants {
        model: Quickshell.screens
        Bar { required property var modelData; screen: modelData }
    }

    // ---- dynamic island (one per screen; hides itself on narrow screens) ----
    Variants {
        model: Quickshell.screens
        Island { required property var modelData; screen: modelData }
    }

    // ---- dock (one per screen) ----
    Variants {
        model: Settings.dockEnabled ? Quickshell.screens : []
        Dock { required property var modelData; screen: modelData }
    }

    // ---- desktop clock (one per screen, behind all windows) ----
    Variants {
        model: Quickshell.screens
        DesktopClock { required property var modelData; screen: modelData }
    }

    // ---- overlays (live on the focused screen) ----
    // Each overlay window exists only while open or fading out: the loader activates on open,
    // the window holds it via `held` until its close animation ends, then it is destroyed.
    // Hidden windows otherwise keep their whole item tree, scene graph and bindings alive.
    LazyLoader { id: launcherL; property bool held: false; active: UiState.launcher || held
        Launcher { id: launcherW; Component.onCompleted: launcherL.held = Qt.binding(() => launcherW.busy) } }
    LazyLoader { id: searchL; property bool held: false; active: UiState.search || held
        BarSearch { id: searchW; Component.onCompleted: searchL.held = Qt.binding(() => searchW.busy) } }
    LazyLoader { id: gmenuL; property bool held: false; active: UiState.globalMenuOpen || held
        GlobalMenuPopup { id: gmenuW; Component.onCompleted: gmenuL.held = Qt.binding(() => gmenuW.busy) } }
    LazyLoader { id: logoL; property bool held: false; active: UiState.logoMenu || held
        LogoMenu { id: logoW; Component.onCompleted: logoL.held = Qt.binding(() => logoW.busy) } }
    LazyLoader { id: audioL; property bool held: false; active: UiState.audioPicker || held
        AudioPicker { id: audioW; Component.onCompleted: audioL.held = Qt.binding(() => audioW.visible) } }
    LazyLoader { id: statL; property bool held: false; active: UiState.statPopup !== "" || held
        StatPopup { id: statW; Component.onCompleted: statL.held = Qt.binding(() => statW.visible) } }
    LazyLoader { id: settingsL; property bool held: false; active: UiState.settings || held
        SettingsPanel { id: settingsW; Component.onCompleted: settingsL.held = Qt.binding(() => settingsW.visible) } }
    // the overview stays loaded (hidden when closed) so opening it is instant
    Overview {}
    LazyLoader { id: powerL; property bool held: false; active: UiState.power || held
        PowerMenu { id: powerW; Component.onCompleted: powerL.held = Qt.binding(() => powerW.visible) } }
    LazyLoader { id: updatesL; property bool held: false; active: UiState.updates || held
        UpdatePanel { id: updatesW; Component.onCompleted: updatesL.held = Qt.binding(() => updatesW.visible) } }
    LazyLoader { id: wallpaperL; property bool held: false; active: UiState.wallpaper || held
        WallpaperSelector { id: wallpaperW; Component.onCompleted: wallpaperL.held = Qt.binding(() => wallpaperW.visible) } }
}
