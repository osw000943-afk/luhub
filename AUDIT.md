# Luhub 6.0.1 — Startup and Module Recovery Audit

Date: 2026-12-08
Scope: startup context, UI ownership/readiness, all 16 ModuleManager registrations, module lifecycle, tests, and standalone bundle.

## Root cause

The reported 13 startup errors share one primary failure:

1. `Core/Bootstrap.lua` passed `context` as the third argument to `ErrorHandler:Capture`, which is the error-context metadata parameter.
2. `Core/ErrorHandler.lua` forwarded only its variadic arguments to the callback. Since Bootstrap supplied no variadic argument, `Main.uiInit(context)` ran with `context == nil`.
3. `Main.lua` attempted to build the UI using that missing context. Bootstrap recorded the UI initialization failure but continued into feature initialization with its original context, whose UI registry was still empty.
4. `UI/Window.lua` owned the content hierarchy but created individual tab frames lazily. Because UI construction had failed, `GetContentFrame` had no content container and returned `nil`.
5. The six reported content-frame Init failures were therefore downstream of the UI failure. Bootstrap then attempted Enable for failed records, causing the six reported Enable failures instead of preserving the Init error.

The reported total is consistent with one UI initialization error, six dependent Init failures, and six subsequent Enable failures. These are not 13 independent module defects.

Source evidence (current locations):

- `Core/ErrorHandler.lua:50-52` defines `Capture(callback, moduleName, context, ...)` and invokes its callback with only the variadic arguments.
- `Core/Bootstrap.lua:167` now explicitly forwards the callback argument as well as error metadata.
- `Main.lua:45-53` requires the shared context and reuses its existing `context.ui` table rather than replacing it.
- `Main.lua:263-307` builds/mounts the UI, prepares tab frames, selects Dashboard, and only then marks the context ready.
- `UI/Window.lua:282-342` creates/reuses the one frame per tab, exposes its owned registry, and prepares all tabs before `IsReady()` succeeds.
- `Core/ModuleManager.lua:103-197` validates required UI context and dependencies before calling module Init; `Core/ModuleManager.lua:221-281` gates Enable on initialized state and performs cleanup after an Enable failure.
- `UI/Navigation.lua:52-63` reuses Window's Sidebar when available.

## Shared UI and ordering findings

| Requirement | Finding / repair |
|---|---|
| Window constructed before modules | Yes after the repair: `Main.uiInit` constructs and mounts Window before Bootstrap calls `ModuleManager:InitAll`. |
| Content frames created before feature initialization | `Window:PrepareContentFrames` creates all 16 tab frames before UI readiness is declared. |
| Shared context identity | Bootstrap creates `context.ui` once; `Main.buildUI` fills that table rather than replacing it. Window and modules receive the same context object. |
| Context registration | `context.ui.contentFrames` is the exact frame registry owned by Window. ModuleManager validates the registry identity and each registered module's tab frame. |
| UI readiness | Explicit `context.ui.status` and `context.ui.ready` state; required modules cannot initialize before a mounted, ready Window exists. |
| Duplicate hierarchy | Navigation previously created a second Sidebar inside Window's Sidebar. It now reuses the Sidebar owned by Window. Content frames are stored once per tab and reused. |
| Deterministic initialization | ModuleManager sorts by priority, then module name; dependencies are initialized first and missing/circular/failed dependencies become recorded errors. |
| Init/Enable context consistency | Lifecycle adapters pass the same context to constructors and `Init(context)`. Enable is only called after successful Init. |

## Module registration audit

All 16 Main registrations resolve to existing source and expose the required lifecycle through their module table or Main's lifecycle adapter. There are 15 feature `init.lua` files because Profiles and Settings are two tabs backed by the shared `Modules/Settings/init.lua` implementation.

| Registered module | Source | Form | UI tab |
|---|---|---|---|
| Dashboard | `Modules/Dashboard/init.lua` | Static lifecycle adapter | dashboard |
| Home | `Modules/Home/init.lua` | Factory instance adapter | home |
| Farm | `Modules/Farm/init.lua` | Static lifecycle adapter | farm |
| Quest | `Modules/Quest/init.lua` | Factory instance adapter | quest |
| Sea | `Modules/Sea/init.lua` | Factory instance adapter | sea |
| PvP | `Modules/PvP/init.lua` | Static lifecycle adapter | pvp |
| Skills | `Modules/Skills/init.lua` | Static lifecycle adapter | skills |
| Weapons | `Modules/Weapons/init.lua` | Factory instance adapter | weapons |
| Fruits | `Modules/Fruits/init.lua` | Factory instance adapter | fruits |
| Visuals | `Modules/Visuals/init.lua` | Static lifecycle adapter | visuals |
| Performance | `Modules/Performance/init.lua` | Lifecycle singleton | performance |
| Movement | `Modules/Movement/init.lua` | Lifecycle singleton | movement |
| Server | `Modules/Server/init.lua` | Lifecycle singleton | server |
| Profiles | `Modules/Settings/init.lua` | Shared Settings lifecycle | profiles |
| Settings | `Modules/Settings/init.lua` | Shared Settings lifecycle | settings |
| Diagnostics | `Modules/Diagnostics/init.lua` | Factory instance adapter | diagnostics |

Lifecycle changes make repeated Init/Enable/Disable/Destroy safe, disable enabled modules before Destroy, retain failed module state and traceback, avoid Enable after failed Init, and make the static feature modules restartable after shutdown.

## Verification

- Luau compiler: all source and test `.lua` files compile with `luau-compile`.
- ModuleManager focused Luau runtime smoke: passed (idempotent Init, error preservation, no Enable after Init failure, Enable cleanup, missing UI context, and manager/module Destroy dispatch).
- Bundle: generated from current source; 90 Lua sources, 16 registrations, 105 internal dependency edges, no missing dependencies or cycles; bundle syntax check passed.
- Test coverage added: `Tests/StudioUIDemo.client.lua` runs the five focused test modules and then tests all 16 modules, navigation callbacks, repeated startup, and shutdown cleanup in Roblox Studio.
- Roblox Studio integration test: **not run in this environment**. The Luau CLI does not provide Roblox services, LocalPlayer/PlayerGui, or live GUI behavior. The test script is ready for Studio Play mode; its passing result is not claimed here.

No tests use `io.open`, `io.popen`, `loadstring`, `setfenv`, or `os.exit`.

## Remaining verification boundary

Studio Play-mode execution is still required to certify live engine UI rendering, all 16 runtime initializations/enables, touch behavior, and post-shutdown connection counts. The local bundle and Luau compiler checks are not a substitute for that engine-backed run.
