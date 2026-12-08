# Asset Manifest — Luhub v6

Date: 2026-12-08

## Scope

Two raster images were supplied with the project. Both were fetched once during
the Phase 1 audit, saved under `Assets/Images/`, and verified locally. Both files
are PNG, 8-bit RGB, non-interlaced.

## Asset records

| Key | Local path | Recorded source URL | Bytes | Dimensions | SHA-256 |
| --- | --- | --- | --- | --- | --- |
| `menu` | `Assets/Images/menu.png` | `https://cdn.phototourl.com/anon/2026-12-07-27257b8b-...png` | 1820329 | 1254 x 1254 | `f1e1cd1f8f8bd4e9bacd0fe6e63f085a8a6b8e316eb29e3b3b1c796923249a0e` |
| `background` | `Assets/Images/background.png` | `https://cdn.phototourl.com/anon/2026-12-07-d7e57bba-...png` | 1647993 | 1672 x 941 | `17ca403c3b5a3473c6ff18995fb7d1944d8ddf7431aefc81bddb67575737a74d` |

The URLs above are recorded exactly as they appear in `AUDIT.md`. That audit
truncated the object key with `...`; the complete original URL was not preserved
in the repository and is not present in the PNG metadata (no `tEXt`, `iTXt`,
`zTXt` or `eXIf` chunks). The full URL must be recovered from the original source
before it is used again. Do not guess or reconstruct the missing portion. The
byte counts, dimensions and hashes are locally verifiable and are the reliable
identifiers for these two files.

## Roblox import

A local PNG is not usable by the runtime. The import flow is:

1. In Roblox Studio, open the Asset Manager and import
   `Assets/Images/menu.png` and `Assets/Images/background.png`.
2. Publish each image to Roblox so it receives an `rbxassetid://` asset ID.
3. Copy each ID into configuration: `assets.menu` for the menu/logo image and
   `assets.background` for the background image. Use the `rbxassetid://<id>`
   form as the value, matching `Defaults.Values.assets`.
4. Leave `assets.useMenuImage` and `assets.useBackgroundImage` enabled to render
   the images; set either to `false` to force the solid-colour fallback.
   `assets.backgroundOverlay` controls the dim overlay applied over the
   background so text stays readable.

The runtime never embeds a hard-coded asset ID. The CDN URL is only provenance
for the original files; it is never assigned to an `ImageLabel.Image` property.
`Assets/ASSET_MANIFEST.md` is documentation only and is not required at runtime.

## Caching and preload plan

- `assets.preload` (default `true`) enables eager preloading at startup.
- When enabled, pass the configured `assets.menu` and `assets.background` IDs
  to `ContentProvider:PreloadAsync` in a protected call before the window is
  shown. Skip blank IDs and skip values that are not `rbxassetid://` IDs.
- Cache the resolved IDs and the preload result in memory for the session.
  Re-resolve only when `ConfigManager` fires `ConfigChanged` for an `assets.*`
  path, so changing an ID in settings takes effect without a restart.
- Preloading is best-effort: a failed or timed-out preload must not block UI
  construction or startup. Record the failure through `context.errors` and let
  the image load normally on demand.

## Fallback behaviour

- If `assets.menu` or `assets.background` is blank, the corresponding image is
  not displayed and a themed solid-colour surface is used instead
  (`ThemeManager` keys `Surface` and `SecondarySurface`).
- If `useMenuImage` or `useBackgroundImage` is `false`, the fallback is used
  even when an ID is configured.
- If an ID is present but preloading or display fails, the UI keeps the
  solid-colour surface, the overlay remains applied to the background, and a
  diagnostic is emitted. No error modal is raised for a missing decorative image.
- All fallbacks are local UI state only; they do not alter gameplay data.

## Why CDN URLs are not valid Roblox Image properties

Roblox `ImageLabel.Image` and `ImageButton.Image` do not accept arbitrary HTTP
URLs. They require a Roblox asset reference such as `rbxassetid://<id>`,
`rbxasset://<builtin>`, or a Roblox whitelisted content ID. `cdn.phototourl.com`
is an arbitrary third-party host and is not a permitted image source, so
assigning the URL directly yields a broken image (and may be rejected by the
engine). Uploading the PNG to Roblox and referencing the resulting
`rbxassetid://` ID is the supported path; the local PNGs are retained so that
upload can be reproduced.
