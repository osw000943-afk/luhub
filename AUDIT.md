# Luhub v6 — Repository Audit (Phase 1)

Date: 2026-12-08

## Scope inspected

- `/workspaces/luhub` (entire working tree, `git log`, `git status`)
- Toolchain availability on the host
- Supplied remote assets (headers, status codes, decoded dimensions)

## Findings

### Existing v5 source

There is **no v5 source code in this repository**. The repository contains exactly one
tracked file, `README.md`, whose complete contents are `# luhub`. Git history contains a
single commit (`fa39f3e Initial commit`) with no additional files, branches or tags.

Consequences:

1. There is no reusable v5 code, configuration, schema, database or asset data to
   preserve, migrate, or repair. Nothing was deleted or overwritten.
2. "Migration from v5 configuration" is implemented as a defensive import path: any
   v5-shaped JSON payload (flat key/value, `config`, or `settings` root) is normalised
   and merged into the v6 schema by `ConfigManager.Import`. No v5 file is shipped.
3. The v6 codebase is built from scratch but follows the requested modular layout.

### Toolchain available on this host

| Tool | Status | Notes |
| --- | --- | --- |
| Luau CLI (`luau`, `luau-analyze`) | Installed locally for QA (`/tmp/opencode/luau-bin`, release 0.749) | Not committed; `Build/build.lua` + `Tests/run_all.py` locate it via `LUAU_BIN` or `PATH`. |
| Rojo | Not installed | `default.project.json` is provided and validated structurally. |
| Selene | Not installed | `selene.toml` is provided; `luau-analyze` is the fallback static check. |
| StyLua | Not installed | `stylua.toml` is provided; formatting is enforced by reviews/tests, not by a binary. |
| Luau LSP | Not installed | Code is written to standard Luau syntax and checked with `luau-analyze`. |
| Python 3 | Available | Used only by the test harness generator (source inlining), never in the shipped runtime. |
| Node | Available | Not required by the runtime. |

Luau CLI quirks discovered and accommodated:

- `script`, `game`, `Instance`, `task` are absent in the standalone CLI.
- Standalone `require` isolates globals between modules.
- `io`, `load`, `setglobal` are absent, but `loadstring`, `setfenv` and `table.find`
  are present.
- Therefore `Tests/run_all.py` inlines module sources into a generated Luau bundle;
  `Tests/Harness.luau` supplies a virtual Roblox environment with `setfenv`, a fake
  `script` tree and a fake `require`. Production sources stay ordinary Roblox Luau.

### Supplied assets

| Asset | URL | Result | Decoded size |
| --- | --- | --- | --- |
| Main menu / logo | `https://cdn.phototourl.com/anon/2026-12-07-27257b8b-...png` | HTTP 200, `image/png`, 1,820,329 bytes | 1254 x 1254 (square) |
| Background | `https://cdn.phototourl.com/anon/2026-12-07-d7e57bba-...png` | HTTP 200, `image/png`, 1,647,993 bytes | 1672 x 941 (16:9-ish) |

Both files were fetched exactly once, saved to `Assets/Images/menu.png` and
`Assets/Images/background.png`, and are recorded in `Assets/ASSET_MANIFEST.md`.

Roblox cannot load arbitrary CDN URLs as `ImageLabel.Image`. The runtime therefore
uses configurable `rbxassetid://` IDs (or `rbxasset://` / embedded IDs) supplied in
configuration, checks `Game:GetService("ContentProvider")` preloading where available,
and falls back to solid-colour surfaces when an image ID is absent or fails to load.
The original PNGs are kept in the repository for import into Roblox Studio.

### Design decisions carried into v6

- No gameplay automation, remote invocation, combat automation, ESP, hitbox or
  third-party exploit functionality. Every feature is informational or operates only
  on locally owned UI/state.
- Player, NPC, enemy, quest, weapon and skill data is treated as unverified unless a
  record explicitly carries `verified = true` and a source.
- All feature modules share the `Init/Enable/Disable/Destroy/GetStatus` contract and
  receive a dependency context rather than reaching into globals at load time.
- Results, not intentions, are reported at the end of Phase 6.
