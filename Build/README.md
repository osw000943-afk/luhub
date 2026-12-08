# Luhub Build

## Modular Development (Recommended)

The canonical development format is multi-file. Load `Main.lua` as a
`LocalScript` in Roblox Studio with Rojo, or run directly in a Luau
environment with the appropriate global stubs.

## Single-File Bundle (Optional)

A single-file release bundle can be generated after the modules work
independently:

```bash
luau Build/build.lua . Main.lua Build/luhub_release.lua
```

The bundle inlines all `require(script.Parent.X)` calls into `Main.lua`.

## Toolchain

- **Rojo**: Sync source to Roblox Studio using `default.project.json`
- **Selene**: Lint Luau source with `selene.toml`
- **StyLua**: Format source with `stylua.toml`
