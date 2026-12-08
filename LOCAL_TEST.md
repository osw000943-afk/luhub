# Luhub v6.0.1 — Local Testing Guide

This document describes how to test Luhub v6.0.1 locally in Roblox Studio
before deploying to a production experience.

## Prerequisites

- Roblox Studio installed
- The full `Luhub/` folder copied into your place
- `Luhub/StandaloneMain.lua` mapped as a `LocalScript` under
  `StarterPlayer.StarterPlayerScripts.Luhub`, beside `Main.lua` and the module folders

## Test 1 — Menu Display (Priority 1)

For the full recovery regression test, temporarily disable the `StandaloneMain`
LocalScript and copy the `Tests` folder into the `Luhub` folder in
`StarterPlayerScripts`. Run `Tests/StudioUIDemo.client.lua` as a LocalScript in
Play mode. It runs the module, UI, config, data, and cleanup tests, then starts
all 16 features twice to check startup, tab navigation, lifecycle cleanup, and
repeated startup. Keep only one application entry script enabled.

### Steps
1. Open your place in Roblox Studio
2. Press **Play**
3. Observe: The Luhub menu window should appear centered on screen
4. Verify:
   - [ ] Window has rounded corners (CornerRadius = 16)
   - [ ] Background image is visible (or solid color fallback if no asset ID configured)
   - [ ] Dark overlay is applied over the background (text readable)
   - [ ] Header shows "Luhub" title and "v6.0.1" version
   - [ ] Luhub logo (menu image) or "LUHUB" text appears in header
   - [ ] Minimize (-) and Close (x) buttons are visible in header
   - [ ] Sidebar shows all 16 navigation tabs with icons
   - [ ] Dashboard tab is selected by default

### Expected Result
Menu opens without errors. No console errors related to Luhub startup.

## Test 2 — Menu Interaction (Priority 2)

### Steps
1. Click each sidebar tab: Dashboard, Home, Farm, Quest, Sea, PvP, Skills, Weapons, Fruits, Visuals, Performance, Movement, Server, Profiles, Settings, Diagnostics
2. Click Minimize (-) button
3. Click Close (x) button
4. Reopen the menu using the Studio command bar or the experience's UI

### Verify
- [ ] Each tab switches content without errors
- [ ] Active tab indicator (accent color bar) moves with selection
- [ ] Minimize collapses content, shows only header
- [ ] Close hides the window
- [ ] No clipped buttons or overlapping cards
- [ ] No inaccessible controls

## Test 3 — UI Components

### Toggle
- Go to Settings tab
- Toggle any setting on/off
- [ ] Toggle switches visually
- [ ] Callback fires (check console or Diagnostics tab)

### Slider
- Go to Settings tab
- Move any slider
- [ ] Slider knob moves
- [ ] Value label updates

### Dropdown
- Go to Settings tab
- Open theme dropdown
- [ ] Dropdown expands
- [ ] Selection changes theme immediately

### Modal
- Try to delete a profile in Settings > Profiles
- [ ] Confirmation dialog appears
- [ ] Confirm/Cancel buttons work

### Toast / Notification
- Trigger any action that shows a notification
- [ ] Toast appears in top-right
- [ ] Auto-dismisses after configured duration
- [ ] Manual close (X) works

## Test 4 — Mobile Layout

### Steps
1. In Roblox Studio, use the device emulator
2. Select a phone device (e.g., iPhone SE, Pixel 4)
3. Rotate between portrait and landscape

### Verify
- [ ] Sidebar adapts to narrow width (portrait)
- [ ] Window resizes appropriately (420px wide in portrait)
- [ ] No clipped buttons
- [ ] Touch-friendly control sizes (minimum 36px height)
- [ ] Scrollable content works with touch

## Test 5 — Module Lifecycle

### Steps
1. Open the Diagnostics tab
2. Observe module status table

### Verify
- [ ] All 16 modules show status
- [ ] No modules in "error" state
- [ ] Each module shows initialised/enabled/destroyed state
- [ ] Enable/disable works via Diagnostics controls

## Test 6 — Configuration

### Steps
1. Go to Settings > General
2. Change a setting (e.g., theme)
3. Close and reopen the menu

### Verify
- [ ] Setting persists across sessions
- [ ] Theme changes apply immediately
- [ ] Corrupt config recovery works (delete config file, menu still opens)

## Test 7 — Asset Fallback

### Steps
1. Without configuring any `rbxassetid://` for menu/background
2. Open the menu

### Verify
- [ ] Menu opens with solid-color surfaces (no broken images)
- [ ] No errors in console about missing asset IDs
- [ ] When valid `rbxassetid://` is configured, images display correctly

## Test 8 — Cleanup

### Steps
1. Close the menu
2. Check Diagnostics for orphaned connections

### Verify
- [ ] All event connections are disconnected
- [ ] No memory leaks reported
- [ ] Module Destroy() called properly

## Running the Test Suite

Run the Studio regression script above from a `LocalScript`. Test modules use
Roblox `require` paths and injected fakes for lifecycle/navigation tests; they
do not use filesystem reads or process-exit APIs.

Generate and statically validate the standalone distribution from the repository
root with `lua5.4 Build/build.lua . dist/Luhub-Standalone.lua dist/BUILD_REPORT.md`.
The builder runs `luau-compile` when installed. Live Roblox services, GUI behavior,
and mobile input still require Studio Play mode.

For Roblox Studio-specific testing, use the **Play** mode and observe the
Output window for any Luhub-related errors.

## Troubleshooting

| Issue | Cause | Fix |
|-------|-------|-----|
| Menu doesn't appear | StandaloneMain.lua not in StarterPlayerScripts | Move it there |
| Menu errors on startup | Missing module dependencies | Check Output window, ensure all files copied |
| Images not displayed | No `rbxassetid://` configured | Add IDs to config under `assets.menu` and `assets.background` |
| Buttons don't respond | ZIndex conflict | Ensure buttons have higher ZIndex than overlay |
| Menu too wide on mobile | MobileAdapter not detecting | Check viewport size in device emulator |

## Safety Notes

- Luhub does not use any executor APIs or remote-code execution
- All features are informational UI only
- No gameplay automation, hitbox manipulation, or anti-cheat bypasses
- Suitable for user-owned Roblox experiences
