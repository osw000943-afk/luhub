# Luhub Build

## Modular Development (Recommended)

The canonical development format is multi-file. `Main.lua` is a ModuleScript;
`StandaloneMain.lua` is the LocalScript entry point. The Rojo project maps both
under the same `Luhub` folder so script-relative module paths remain valid.

## Single-File Bundle

Generate a self-contained LocalScript bundle from every Lua source file under
`Core/`, `UI/`, `Modules/`, and `Data/`, plus `Main.lua`:

```bash
lua5.4 Build/bundle.lua . dist/Luhub-Standalone.lua
```

The builder resolves and checks internal `require(script.Parent...)` paths,
embeds the modules in isolated cached factories, checks for dependency cycles,
and writes `dist/BUILD_REPORT.md`. If `luau-compile` is installed, it also
validates the generated bundle's Luau syntax. The original modular source is
left unchanged by the build.

`Build/build.lua` is a compatibility entry point that delegates to this
canonical builder rather than generating a separate inline bundle.

The PNGs in `Assets/Images/` are not executable source and cannot be embedded as
Roblox image assets. Import them in Roblox Studio and use their published
`rbxassetid://` values in configuration.

GitHub Actions rebuilds and commits the bundle when source files change on
`main`. Runtime/UI initialization still needs to be tested in Roblox Studio.

## Toolchain

- **Rojo**: Sync source to Roblox Studio using `default.project.json`
- **Selene**: Lint Luau source with `selene.toml`
- **StyLua**: Format source with `stylua.toml`
