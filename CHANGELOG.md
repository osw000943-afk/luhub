# Changelog

## Unreleased — Blank UI and catalog recovery

### Fixed
- Added a central `AssetManager` that validates Roblox `rbxassetid://` IDs, caches
  unique assets, performs non-blocking preload with timeout, and preserves the
  themed fallback if an image fails.
- Replaced the oversized window behavior with compact bounded dimensions,
  sidebar collapse/restore, close/minimize restore controls, and mobile-aware sizing.
- Updated the primary purple theme to the requested background, surface, card,
  accent, text, and border palette.
- Added safe cleanup retry for tracked resources and a module lifecycle `Retry`
  operation that reinitializes and enables a failed module only after explicit call.
- Added Diagnostics log-level filtering, clear-log actions, and asset status details.
- Made content-frame lookup side-effect free; only Navigation changes selected-frame visibility, so module initialization can no longer hide the Dashboard.
- Bound existing component factories for both method-style and direct calls, fixing feature controls that were initialized without reaching their intended parent.
- Normalized map-shaped catalogs before browsing and corrected skill/visual data-helper calls that returned empty results.
- Dismissed the loading overlay after startup and added a hidden-by-default initial state.
- Added searchable navigation, Dashboard/Home quick links, and refreshable Diagnostics with copyable log output.
- Added themed image fallbacks and asset load status reporting.

### Validation
- Luau syntax compilation passed for all 95 source and test files.
- Direct Luau smoke checks passed for Fruit/Weapon catalog normalization and deterministic map ordering.
- Roblox Studio GUI/runtime regression tests remain pending; this is not a validated 6.1.0 release.

## [6.0.1] — Startup and Lifecycle Recovery

### Fixed
- Forwarded the shared Bootstrap context into the UI initializer; previously it was supplied only as error metadata, leaving `Main.uiInit` without its context.
- Preserved one authoritative `context.ui` table and made Window prepare and register all tab content frames before feature initialization.
- Reused Window's Sidebar in Navigation instead of creating a second nested Sidebar.
- Prevented Enable after failed initialization and retained module failure stage, operation, dependency, traceback, and recovery details.
- Made startup ordering deterministic, added required UI-context validation, and added a registered/initialized/enabled/failed/error summary.
- Made static feature modules restartable after shutdown and centralized UI/module cleanup.
- Reported module, UI, and configuration cleanup failures from Shutdown instead of returning success-shaped results.
- Replaced filesystem-driven tests with Roblox module requires and dependency-injected fakes; added full Studio startup/restart regression coverage.

### Validation
- Run `Tests/StudioUIDemo.client.lua` in Roblox Studio Play mode for engine-backed coverage of all 16 modules, startup repetition, UI navigation, and cleanup.
- Build the standalone distribution with `lua5.4 Build/build.lua . dist/Luhub-Standalone.lua dist/BUILD_REPORT.md`; compiler and Studio results are recorded in `BUILD_STATUS.md`.

## [6.0.0] — Premium Modular Overhaul

### Added
- Complete multi-file modular architecture (Core, UI, Modules, Data, Assets, Tests, Build)
- Premium dark purple/neon violet glassmorphism UI theme
- 4 themes: Purple Premium, Midnight, Cyber Blue, Crimson
- 16 navigation tabs with icons and active-state indicators
- Module lifecycle contract: Init/Enable/Disable/Destroy/GetStatus
- Centralized core: Bootstrap, ModuleManager, EventManager, ConfigManager, Logger, Notification, CleanupManager, ErrorHandler, StateManager
- Reusable UI components: Toggle, Slider, Dropdown, SearchBar, Button, Modal, Toast, Progress, Card, StatTile, Badge
- Database-driven Farm Assistant with quest, NPC, enemy, sea, weapon, and fruit data
- Smart farm guide recommendation engine
- Dashboard with player stats, session tracking, and real-time refresh
- Performance center: FPS, frame-time, memory, event tracking, graphics presets
- PvP combat information dashboard
- Visuals module: crosshair, health HUD, NPC info, quest markers
- Settings and profile management with import/export
- Mobile-first responsive layout
- Asset integration with fallback support
- Unit test suite

### Fixed
- Home/init.lua: Added missing `udim2` helper function; Card size/position props now resolve correctly
- Quest/init.lua, Sea/init.lua, Weapons/init.lua, Fruits/init.lua, Diagnostics/init.lua: Added missing `udim2` helper function; Label position props now resolve correctly
- All 6 files with undefined `udim2`/`udim` global references resolved

### Changed
- Replaced any v5 monolithic structure with modular multi-file design
- All data records now carry `verified`, `source`, and `lastUpdated` metadata

### Removed
- No gameplay automation, remote invocation, or third-party exploit functionality

## [5.0.0] — Premium Overhaul (previous version)

- Initial premium release
