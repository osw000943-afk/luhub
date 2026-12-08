# Production Validation Checklist

This checklist is release evidence, not a feature-completion claim. The 6.1.0
release gate remains closed until Roblox Studio checks are run and recorded.

## Local checks

- [x] Compile all Luau source and test files.
- [x] Smoke-test Fruit and Weapon catalog normalization in Luau.
- [x] Smoke-test AssetManager cache/ID validation and cleanup retry in Luau CLI.
- [x] Regenerate the standalone distribution after source changes.
- [x] Confirm the build report reports 91 bundled Lua sources, 111 resolved dependency edges, no missing dependencies/cycles, and compiler PASS.

## Roblox Studio acceptance checks

- [ ] Start the application from a LocalScript and confirm the Dashboard renders immediately.
- [ ] Confirm all 16 modules initialize and enable without errors.
- [ ] Confirm all 16 content frames contain rendered controls or an explicit unavailable/empty state.
- [ ] Select every navigation tab and confirm only its corresponding content frame is visible.
- [ ] Search navigation by tab name and verify empty-result behavior.
- [ ] Search and filter catalog records; verify catalog empty states are understandable.
- [ ] Exercise every button, toggle, dropdown, slider, profile action, and settings action.
- [ ] Verify settings persist across startup and recover visibly from corrupted configuration.
- [ ] Verify profile import/export rejects invalid payloads without discarding existing settings.
- [ ] Verify player data and session metrics display unavailable states when the client cannot provide them.
- [ ] Verify configured images both load and fail gracefully.
- [ ] Publish both supplied PNG assets and configure valid `rbxassetid://` IDs.
- [ ] Verify portrait and landscape mobile layouts, scrolling, and touch interaction.
- [ ] Run repeated startup/shutdown and confirm connections/resources are released.
- [ ] Confirm Diagnostics reflects module state/errors and produces copyable export text.

## Release

- [ ] Resolve or document every failed acceptance check in `KNOWN_ISSUES.md`.
- [ ] Update version to 6.1.0 only after all required validation passes.
- [ ] Regenerate the standalone distribution from the canonical builder.
- [ ] Review `dist/BUILD_REPORT.md` against the generated file.
- [ ] Update `CHANGELOG.md` and `BUILD_STATUS.md` with actual commands and results.
- [ ] Commit and push the verified release to `main`.
