# Changelog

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
