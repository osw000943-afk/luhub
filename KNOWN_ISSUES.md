# Known Issues and Validation Limits

## Release status

The source version is still 6.0.1. The pending blank-screen and catalog/UI
changes have not been exercised in Roblox Studio, so 6.1.0 is not released and
the production acceptance checklist is incomplete.

## Studio validation pending

The Luau compiler and a small catalog-normalization smoke test pass, but neither
can validate Roblox `Instance` behavior. Rendering, button input, UI sizing,
touch interaction, image events, persisted configuration, live metrics, and
repeated startup/shutdown still require the Studio suite
(`Tests/StudioUIDemo.client.lua`).

## Data provenance

Game-reference catalogs are explicitly unverified community-concept data. The
repository does not provide authoritative, permission-cleared sources for live
quest requirements, rewards, fruit/weapon abilities or stats, or progression
facts. These records must not be presented as confirmed game data.

## Assets and optional runtime data

- The local menu and background PNG assets are not published Roblox asset IDs.
  A deployment must publish
  and configure permitted assets; otherwise the application uses its text/theme
  fallback.
- Asset preloading requires `ContentProvider:PreloadAsync` and `task.spawn` /
  `task.delay` in a Roblox runtime. Without them, diagnostics report the
  unsupported state while the UI remains usable.
- Player details, ping, FPS, and memory may be unavailable depending on Roblox
  client APIs and platform support. Unavailable measurements are not simulated.
- Mobile and portrait layouts have not been verified on device.
