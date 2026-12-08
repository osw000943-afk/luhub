# Asset Manifest — Luhub v6

Date: 2026-12-08

## Scope

Two raster images were supplied with the project. Both were fetched once during
the Phase 1 audit, saved under `Assets/Images/`, and verified locally. Both files
are PNG, 8-bit RGB, non-interlaced.

## Asset records

| Key | Local path | Recorded source URL | Bytes | Dimensions | SHA-256 |
| --- | --- | --- | --- | --- | --- |
| `menu` | `Assets/Images/menu.png` | `https://cdn.phototourl.com/anon/2026-12-07-27257b8b-09d8-479c-9831-1067e5a32c66.png` | 1820329 | 1254 x 1254 | `f1e1cd1f8f8bd4e9bacd0fe6e63f085a8a6b8e316eb29e3b3b1c796923249a0e` |
| `background` | `Assets/Images/background.png` | `https://cdn.phototourl.com/anon/2026-12-07-d7e57bba-0911-4a32-a88f-003ec89178d2.png` | 1647993 | 1672 x 941 | `17ca403c3b5a3473c6ff18995fb7d1944d8ddf7431aefc81bddb67575737a74d` |

The source URLs are retained as provenance and are not assigned to Roblox image
properties. The byte counts, dimensions and hashes identify the supplied files.

## Roblox import

A local PNG is not usable by the runtime. The import flow is:

1. In Roblox Studio, open the Asset Manager and import
   `Assets/Images/menu.png` and `Assets/Images/background.png`.
2. Publish each image to Roblox so it receives an `rbxassetid://` asset ID.
3. Copy each ID into configuration: `assets.menu` for the menu/logo image and
   `assets.background` for the background image. Use the `rbxassetid://<id>`
   form as the value, matching `Defaults.Values.assets`.
4. `UI/AssetManager.lua` validates these references and never passes the source
   CDN URLs to Roblox UI properties.
5. Leave `assets.useMenuImage` and `assets.useBackgroundImage` enabled to render
   the images; set either to `false` to force the solid-colour fallback.
   `assets.backgroundOverlay` controls the dim overlay applied over the
   background so text stays readable.

The runtime never embeds a hard-coded asset ID. The CDN URL is only provenance
for the original files; it is never assigned to an `ImageLabel.Image` property.
`Assets/ASSET_MANIFEST.md` is documentation only and is not required at runtime.

## Caching and preload

- `assets.preload` (default `true`) enables eager preloading at startup.
- `UI/AssetManager.lua` performs non-blocking preloading when `assets.preload`
  is enabled. It validates configured IDs, caches each unique ID for the session,
  and does not issue duplicate preload requests.
- Preloading has a 10-second timeout. Failure or timeout leaves the themed UI
  fallback available and does not block construction or startup.
- Roblox engine preloading cannot be cancelled. A late result after timeout is
  ignored and does not overwrite the timeout status.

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
