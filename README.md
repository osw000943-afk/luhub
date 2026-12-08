# Luhub

A modular Luau application for Roblox experiences, compatible with Rojo, Selene,
and StyLua. Game-reference catalog entries are community-concept data unless a
record explicitly identifies an authoritative source; they are not live game data.

## Project Structure

```
Luhub/
├── Main.lua                 # Entry point — bootstraps core, UI, and modules
├── default.project.json     # Rojo project configuration
├── selene.toml              # Selene lint configuration
├── stylua.toml              # StyLua formatting configuration
├── .gitignore
├── README.md
├── CHANGELOG.md
├── CONFIG.md
│
├── Core/                    # Centralized systems
│   ├── Bootstrap.lua        # App startup, dependency injection, error handling
│   ├── ModuleManager.lua    # Module lifecycle (Init/Enable/Disable/Destroy/GetStatus)
│   ├── EventManager.lua     # Centralized event registration and cleanup
│   ├── ConfigManager.lua    # JSON config with schema validation and migration
│   ├── Logger.lua           # Tiered logging (DEBUG/INFO/WARN/ERROR)
│   ├── Notification.lua     # Toast notification system
│   ├── CleanupManager.lua   # Instance/connection/task cleanup tracking
│   ├── ErrorHandler.lua     # Protected error capture and reporting
│   ├── StateManager.lua     # Reactive application state
│   └── Signal.lua           # Simple signal implementation
│
├── UI/                      # Premium UI engine
│   ├── Window.lua           # Draggable, resizable main window
│   ├── Header.lua           # Custom header with logo and controls
│   ├── Sidebar.lua          # Scrollable navigation sidebar
│   ├── Navigation.lua       # 16-tab navigation system
│   ├── Components.lua       # Reusable UI primitives
│   ├── Toggle.lua           # Toggle control
│   ├── Slider.lua           # Slider control
│   ├── Dropdown.lua         # Dropdown control
│   ├── SearchBar.lua        # Search control
│   ├── Modal.lua            # Confirmation modal
│   ├── Toast.lua            # Notification toast
│   ├── LoadingScreen.lua    # Loading screen
│   ├── ScrollContainer.lua  # Scrollable content area
│   ├── ThemeManager.lua     # Theme definitions and persistence
│   ├── AssetManager.lua     # Validated asset IDs, preload cache, and diagnostics
│   ├── AnimationManager.lua # Tween-based animations
│   └── MobileAdapter.lua    # Mobile layout detection and adaptation
│
├── Modules/                 # Feature modules (each: Init/Enable/Disable/Destroy/GetStatus)
│   ├── Dashboard/           # Player stats and session overview
│   ├── Home/                # Welcome screen
│   ├── Farm/                # Database-driven farm assistant
│   ├── Quest/               # Quest database browser
│   ├── Sea/                 # Sea progression data
│   ├── PvP/                 # Combat information dashboard
│   ├── Skills/              # Weapon and skill database
│   ├── Weapons/             # Weapon database browser
│   ├── Fruits/              # Fruit database browser
│   ├── Visuals/             # Visual HUD components
│   ├── Performance/         # FPS/ping/memory diagnostics
│   ├── Movement/            # Movement information HUD
│   ├── Server/              # Server/session information
│   ├── Settings/            # Settings and profile management
│   └── Diagnostics/         # System diagnostics panel
│
├── Data/                    # Game data databases (all unverified unless marked)
│   ├── PlayerData.lua
│   ├── SeaData.lua
│   ├── QuestData.lua
│   ├── NPCData.lua
│   ├── EnemyData.lua
│   ├── WeaponData.lua
│   ├── FruitData.lua
│   └── SkillData.lua
│
├── Assets/
│   ├── Images/menu.png      # Supplied menu/logo image
│   ├── Images/background.png # Supplied window background
│   ├── Icons/               # UI icons (to be added)
│   └── ASSET_MANIFEST.md    # Asset documentation
│
├── Tests/                   # Unit tests
│   ├── ConfigTests.lua
│   ├── AssetTests.lua
│   ├── ModuleTests.lua
│   ├── DataTests.lua
│   ├── UITests.lua
│   └── CleanupTests.lua
│
└── Build/
    ├── build.lua            # Build script
    └── README.md            # Build instructions
```

## Features

- **Modular architecture**: Every module supports `Init`, `Enable`, `Disable`, `Destroy`, `GetStatus`
- **UI**: Dark purple/violet theme with compact responsive window
- **Themes**: Purple Premium, Midnight, Cyber Blue, Crimson
- **16 navigation tabs**: Dashboard, Home, Farm, Quest, Sea, PvP, Skills, Weapons, Fruits, Visuals, Performance, Movement, Server, Profiles, Settings, Diagnostics
- **Mobile-first**: Responsive layout, touch-friendly controls, portrait/landscape support
- **Database-driven**: Quest, NPC, enemy, weapon, fruit, and sea data separated from logic
- **Configuration**: JSON-based with schema validation, version migration, import/export
- **Notifications**: Success, info, warning, error types with auto-dismiss and dedup
- **Diagnostics**: FPS, frame-time, memory, event tracking, module status

## Installation

1. Copy the `Luhub/` folder into your Roblox project under `StarterPlayer.StarterPlayerScripts`
2. Import `Assets/Images/menu.png` and `Assets/Images/background.png` into Roblox Studio
3. Publish each image to get `rbxassetid://` IDs
4. Add the IDs to your configuration under `assets.menu` and `assets.background`
5. Run `StandaloneMain.lua` as a `LocalScript`; keep `Main.lua` as a sibling `ModuleScript` with the `Core/`, `UI/`, `Modules/`, and `Data/` folders

## Build

See `Build/README.md` for build instructions.

## License

MIT
