# Luhub — Build and Verification Status

## Release status

- Source version remains **6.0.1**. Version 6.1.0 is not declared because Roblox
  Studio validation is unavailable in this environment.
- The working tree includes a blank-screen fix and usability/catalog repairs that
  still require the Studio integration run before release.

## Verification completed

| Check | Result | Detail |
|---|---|---|
| Luau syntax | PASS | `luau-compile` compiled all 97 `.lua` files in `Core/`, `UI/`, `Modules/`, `Data/`, and `Tests/`. |
| Catalog normalization smoke test | PASS | Luau CLI verified non-empty Fruit/Weapon catalogs and deterministic map-key ordering. |
| Asset and cleanup smoke test | PASS | Luau CLI verified duplicate asset preload avoidance, valid-ID resolution, and cleanup retry retention. |
| Standalone bundle | PASS | Canonical builder produced `dist/Luhub-Standalone.lua` from 91 Lua sources; 111 internal dependency edges, no missing dependencies/cycles, compiler PASS. |
| Git whitespace check | PASS | `git diff --check` reported no whitespace errors. |
| Roblox Studio GUI/runtime suite | NOT RUN | This environment has no Roblox client or Studio runtime. |

## Studio-only validation required

Run `Tests/StudioUIDemo.client.lua` from a Roblox Studio LocalScript context. It
checks the 16-module startup and restart path, rendered tab content, all tab
selection transitions, loading-overlay dismissal, and cleanup. The focused UI
tests also exercise sidebar filtering and content-frame visibility semantics.

Until that run passes, the following are unverified: actual rendering and input,
mobile layout, image load/failure events, live service/player data, persisted
settings/profile operations, and repeated runtime startup/shutdown.

## Distribution

The canonical standalone bundle is generated from modular source with:

```sh
lua5.4 Build/build.lua . dist/Luhub-Standalone.lua dist/BUILD_REPORT.md
```

The checked-in distribution is refreshed from current source when this build
command is run. `dist/BUILD_REPORT.md` records static dependency and compiler
validation separately from Roblox runtime testing.

## Data and runtime limits

- Reference catalogs are community-concept/unverified data, not authoritative
  live-game data. Do not treat requirements, rewards, mechanics, or stats as facts.
- Runtime metrics and player information are shown only when supported by the
  active Roblox client APIs; unavailable values must remain explicitly unavailable.
- Local image files are not published Roblox asset IDs. Theme/text fallbacks are
  provided when configured images are missing or fail to load.
