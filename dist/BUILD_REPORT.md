# Luhub Standalone Build Report

Generated from the modular Roblox Luau source by `Build/bundle.lua`.

## Build

- Output: `dist/Luhub-Standalone.lua`
- Lua source files bundled: 90 (all Core/UI/Modules/Data sources plus `Main.lua`).
- Feature module registrations: 16 (as declared in `Main.lua`).
- Static internal dependency edges resolved: 107.
- Missing dependencies: none.
- Optional alternate-layout require paths: 16 (the primary path for each module resolves).
- Dependency cycles: none; module factories are cached and loaded on demand.
- Dynamic sibling/data lookups use the embedded virtual module tree.
- Syntax test: PASS (luau-compile).
- Runtime initialization/UI test: not run; this build environment is not Roblox Studio.

## Assets

`Assets/Images/*.png` are import-time Roblox image assets, not executable source. They are intentionally not embedded in the Lua file; import them in Studio and configure their published `rbxassetid://` values as described in `Assets/ASSET_MANIFEST.md`.

## Entry point and safety

The bundle has one entry point: it loads `Main.lua` and calls `Luhub.start()` once. The entry point adapts the existing factory-style and static lifecycle modules to Bootstrap's instance lifecycle contract. Startup is protected and reported with `warn`; the embedded Bootstrap, ErrorHandler, and CleanupManager remain the source implementations. Use only as a LocalScript in Roblox Studio experiences you own or manage. The bundle does not use executor APIs or remote-code loading.
