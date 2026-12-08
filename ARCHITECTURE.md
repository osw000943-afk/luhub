# Luhub v6 Architecture Contract

All production files are ordinary Roblox Luau. Rojo places them under
`StarterPlayer.StarterPlayerScripts.Luhub` (a Folder). `Main.lua` is a
ModuleScript; `StandaloneMain.lua` is the LocalScript entry that requires it and
starts the UI. `script` is therefore a LocalScript or ModuleScript and sibling
folders are addressed with `script.Parent.<Folder>.<Name>`.

## Rules

- No Roblox global is dereferenced at module load time except `require` and `script`.
  Services are obtained from `context.services` inside `Init(context)`.
- `typeof`, `task`, `Instance`, `Color3`, `UDim2`, `Vector2` are available in Roblox and
  in the virtual test environment; use them normally.
- Every module returns a table. Feature modules expose exactly
  `Init(context)`, `Enable()`, `Disable()`, `Destroy()`, `GetStatus()`.
- UI constructors return a table of methods (no metatable-only objects), because that
  shape is easiest to test and inspect. Use `setmetatable` only for harmless helpers.
- Use plain `require(script.Parent...)` paths. Do not use string require paths.
- Do not add code comments; documentation lives in Markdown files.
- Use tabs for indentation (StyLua config), double quotes for strings.
- Never fabricate game/remote/API data. Every unverified database record must carry
  `verified = false`, `source`, and `lastUpdated` metadata.

## Core context passed to Init(context)

```lua
context = {
  app = "Luhub", build = "Blox Fruits", version = "6.0.1",
  logger = Logger, errors = ErrorHandler, events = EventManager,
  signals = { ModuleRegistered, ModuleInitialised, ModuleEnabled, ModuleDisabled,
              ModuleDestroyed, ModuleError, ConfigChanged, NotificationShown,
              NotificationDismissed, ErrorReported, StartupComplete, Shutdown },
  cleanup = CleanupManager, state = StateManager, config = ConfigManager,
  notifications = Notification, services = { HttpService, RunService,
              UserInputService, TweenService, Players, Lighting, GuiService,
              ContentProvider, TeleportService, workspace, LocalPlayer },
  ui = {
    status = "not_ready" | "initializing" | "building" | "ready" | "failed" | "destroyed",
    ready = boolean, window = Window, navigation = Navigation,
    contentFrames = Window:GetContentFrames(),
  },
  modules = {}, bootstrap = Bootstrap, moduleManager = ModuleManager,
}
```

Bootstrap creates `context.ui` once; `Main.lua` fills it in-place. Window receives
that exact context, owns the content-frame map, and is the only content-frame
creator. Before feature initialization, Main mounts Window, prepares all 16 tab
frames, selects Dashboard, then sets `context.ui.ready = true`. Every UI-dependent
module declares a tab ID and ModuleManager verifies the shared context identity,
ready state, Window readiness, authoritative frame map, and required tab frame.

## UI contracts

`UI/ThemeManager.new(context)`:
`Get(name)` -> Color3, `GetTheme(name)`, `SetTheme(name)`, `GetThemes()`, `Subscribe(fn)`, `Destroy()`.
Theme names: `Purple Premium`, `Midnight`, `Cyber Blue`, `Crimson`.
Colour keys: `Background`, `Surface`, `SecondarySurface`, `Accent`, `AccentHighlight`,
`Text`, `SecondaryText`, `Success`, `Error`, `Border`.

`UI/Components.new(context)`:
`Label(parent, opts)`, `Card(parent, opts)`, `Button(parent, opts)`, `Progress(parent, opts)`,
`Badge(parent, opts)`, `Section(parent, opts)`, `Divider(parent)`, `IconLabel(parent, opts)`,
`StatTile(parent, opts)`, `TextBox(parent, opts)`, `EmptyState(parent, opts)`.
Every returned object has at least `SetText`, `SetVisible`, `Destroy` where applicable;
`Button` has `SetCallback(fn)`, `SetActive(bool)`, `GetInstance()`;
`Progress` has `SetValue(number 0..1)`, `SetLabel(string)`;
`Card` has `SetTitle`, `SetBody`, `SetAccent`.

`UI/Toggle.new(parent, opts)`: `opts = { label, description, value, onChange, theme }`.
Methods: `SetState(bool)`, `GetState()`, `SetCallback(fn)`, `SetEnabled(bool)`, `Destroy()`, `GetInstance()`.

`UI/Slider.new(parent, opts)`: `opts = { label, min, max, step, value, onChange, theme }`.
Methods: `SetValue(n)`, `GetValue()`, `SetCallback(fn)`, `SetEnabled(bool)`, `Destroy()`, `GetInstance()`.
Must clamp and snap to step; every change invokes callback.

`UI/Dropdown.new(parent, opts)`: `opts = { label, items, value, onChange, theme }`.
Methods: `SetItems(array)`, `SetValue(value)`, `GetValue()`, `SetCallback(fn)`, `Destroy()`, `GetInstance()`.

`UI/SearchBar.new(parent, opts)`: `opts = { placeholder, onChange, theme }`.
Methods: `GetText()`, `SetText(text)`, `SetCallback(fn)`, `Clear()`, `Destroy()`, `GetInstance()`.

`UI/Modal.new(parent, opts)`: `opts = { title, message, confirmText, cancelText, destructive, onConfirm, onCancel, theme }`.
Methods: `Show()`, `Hide()`, `IsVisible()`, `SetCallback(fn)`, `Destroy()`, `GetInstance()`.

`UI/Toast.new(context, parent)`: subscribes to `context.signals.NotificationShown` and
`NotificationDismissed`; methods `Show(kind,title,message,duration)`, `Dismiss(id)`, `Clear()`, `Destroy()`.

`UI/LoadingScreen.new(context, parent)`: `SetProgress(0..1)`, `SetMessage(text)`, `Hide()`, `Show()`, `Destroy()`.

`UI/AssetManager.new(context, options)`: validates Roblox asset IDs, caches
preload state by unique ID, applies 10-second default timeout, and exposes
`GetImage`, `Preload`, `GetStatus`, `Subscribe`, and `Destroy`. CDN URLs are
provenance only and are never assigned to Roblox image properties.

`UI/ScrollContainer.new(parent, opts)`: `GetContent()`, `UpdateCanvas()`, `ScrollTo(number)`, `Destroy()`, `GetInstance()`.

`UI/Navigation.new(context, parent)`:
`AddTab({ id, label, icon, order })`, `Select(id)`, `GetSelected()`, `OnSelect(fn)`,
`SetEnabled(id, bool)`, `GetTabs()`, `Destroy()`.
Tab ids (exact): dashboard, home, farm, quest, sea, pvp, skills, weapons, fruits,
visuals, performance, movement, server, profiles, settings, diagnostics.

`Window:GetContentFrame(tabId)` only retrieves or creates the Window-owned frame; it
must not change the selected tab or visibility of other frames. `Navigation:Select(id)`
is the sole operation that changes selected-frame visibility. Sidebar navigation
supports a case-insensitive search over tab labels and IDs.

`UI/Window.new(context)`:
`Mount(parent)`, `GetScreenGui()`, `GetContentFrame(tabId)`, `GetHeaderFrame()`,
`GetContentFrames()`, `PrepareContentFrames(tabIds)`, `IsReady()`, `GetSidebarFrame()`,
`GetSidebar()`, `SetTitle(text)`, `SetVersion(text)`, `Open()`, `Close()`,
`Minimize(bool)`, `IsOpen()`, `IsMinimized()`, `Destroy()`.

`UI/MobileAdapter.new(context)`:
`IsMobile()`, `IsPortrait()`, `GetLayout()`, `GetScale()`, `Subscribe(fn)`, `Update()`, `Destroy()`.

`UI/AnimationManager.new(context)`:
`Tween(instance, properties, duration, onDone)`, `FadeIn(instance, duration)`,
`FadeOut(instance, duration)`, `Slide(instance, from, to, duration, onDone)`,
`Cancel(instance)`, `Destroy()`. Must use `context.services.TweenService` when present,
otherwise a manual fallback; track tweens per instance so they can be cancelled.

## Data contracts

`Data/*.lua` return plain tables with `version`, `lastUpdated`, `source` and `entries`.
`Data/DataUtils.lua` provides `Index(entries, key)`, `All(records)`, `Find(records, predicate)`,
`Search(records, query, fields)`, `Filter(records, predicate)`, `Sort(records, field)`.
Records use lower-case string ids, e.g. `npcs.jungle_quest_giver`. Unknown values are
`nil` or `false` with `verified = false`; never invented as facts.

## Feature module contract

Each `Modules/<Name>/init.lua` requires its sibling files, builds UI using
`context.ui.components` and other UI helpers under `context.ui.window:GetContentFrame("<tab>")`,
and returns a table implementing the five lifecycle methods. Feature modules own their
connections via `context.events:ForModule("<Name>")` and `context.cleanup`, and must
unregister everything in `Destroy()`. No module may create its own Heartbeat loop;
use one shared signal from `context.services.RunService` and unsubscribe on disable.
Repeated lifecycle calls are idempotent. Enable requires successful initialization;
failed stages and tracebacks remain available through `GetStatus()`, and failed
modules are not retried implicitly by Enable. Shutdown disables enabled modules,
destroys modules, then releases the UI context and tracked resources. Shutdown
returns a failure result with operation-specific details if module, UI, or config
cleanup fails; it does not report cleanup success in that case.

Module names registered by Main.lua: Dashboard, Home, Farm, Quest, Sea, PvP, Skills,
Weapons, Fruits, Visuals, Performance, Movement, Server, Profiles, Settings, Diagnostics.
`Home` may be implemented as part of Dashboard's init but must still be a separate
module object with its own status.

`Modules/Settings/init.lua` must expose `GetProfiles()`, `CreateProfile(name)`,
`RenameProfile(old,new)`, `DeleteProfile(name)`, `SwitchProfile(name)`,
`ExportProfile(name)`, `ImportProfile(payload,name)`, `ValidateProfile(payload)`.

`Modules/Performance/init.lua` must expose `GetSnapshot()` returning FPS, frameTime,
ping, memory (or `memoryAvailable = false`), eventCount, errorCount, moduleStatus,
history. GraphicsManager must snapshot original properties and restore them on disable.
