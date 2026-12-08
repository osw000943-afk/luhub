# Luhub Configuration Reference

Configuration is JSON-based, managed by `Core/ConfigManager.lua`.

## Default Values

| Path | Type | Default | Description |
|------|------|---------|-------------|
| `version` | number | 6 | Configuration schema version |
| `app.name` | string | "Luhub" | Application name |
| `app.build` | string | "Blox Fruits" | Build target |
| `app.version` | string | "6.0.1" | Application version |
| `assets.menu` | string | "" | rbxassetid:// for menu/logo image |
| `assets.background` | string | "" | rbxassetid:// for background image |
| `assets.useMenuImage` | boolean | true | Render menu image |
| `assets.useBackgroundImage` | boolean | true | Render background image |
| `assets.backgroundOverlay` | number | 0.55 | Overlay darkness (0-0.95) |
| `assets.preload` | boolean | true | Preload assets at startup |
| `ui.theme` | string | "Purple Premium" | Theme name |
| `ui.scale` | number | 1 | UI scale (0.6-1.8) |
| `ui.animationSpeed` | number | 1 | Animation speed (0-4) |
| `ui.transparency` | number | 0.06 | Surface transparency (0-1) |
| `ui.cornerRadius` | number | 16 | Corner radius (0-40) |
| `ui.mobileLayout` | string | "auto" | Mobile layout mode |
| `ui.sidebarCompact` | boolean | false | Compact sidebar |
| `ui.showFpsInHeader` | boolean | true | Show FPS in header |
| `notifications.enabled` | boolean | true | Enable notifications |
| `notifications.duration` | number | 4 | Auto-dismiss duration |
| `notifications.maxVisible` | number | 5 | Max visible toasts |
| `notifications.position` | string | "TopRight" | Toast position |
| `notifications.sound` | boolean | false | Notification sound |
| `farm.autoRefresh` | boolean | true | Auto-refresh farm data |
| `farm.refreshInterval` | number | 15 | Refresh interval seconds |
| `farm.showUnverified` | boolean | true | Show unverified data |
| `pvp.showHud` | boolean | false | Show PvP HUD |
| `pvp.showCrosshair` | boolean | false | Show custom crosshair |
| `pvp.crosshairSize` | number | 20 | Crosshair size (6-80) |
| `performance.preset` | string | "Balanced" | Quality/Balanced/Performance/Ultra Performance |
| `performance.historySize` | number | 120 | Performance history entries |
| `settings.debug` | boolean | false | Debug mode |
| `settings.logLevel` | string | "INFO" | DEBUG/INFO/WARN/ERROR |
| `settings.confirmDestructive` | boolean | true | Confirm destructive actions |

## Themes

- **Purple Premium**: Dark purple background, neon violet accent
- **Midnight**: Dark blue background, blue accent
- **Cyber Blue**: Dark cyan background, bright blue accent
- **Crimson**: Dark red background, red accent

## Migration

Configuration from v5 (flat `theme`, `scale`, `notifications` keys) is automatically
migrated to the v6 schema on load.

## Profiles

Profiles allow saving and switching between different configurations.
Use the Profiles tab to create, rename, delete, export, and import profiles.
