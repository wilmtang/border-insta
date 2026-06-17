# SquareFitTests

Unit tests for the logic most prone to silent regression: metadata
classification, export-size math, metadata-entry computed properties, hex color
round-trips, `EditorSettings` Codable defaulting, and fake media import/export
behavior.

The `SquareFitTests` target is wired into `SquareFit.xcodeproj` and the shared
`SquareFit` scheme. Run the suite with:

```sh
xcodebuild test \
  -project SquareFit.xcodeproj \
  -scheme SquareFit \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Media Fixtures

The media tests generate tiny fake pictures and videos at runtime instead of
committing binary fixtures. Coverage includes image metadata stripping/keeping,
dimension normalization, video passthrough metadata preferences, framed video
composition sizing, and `EditorViewModel` export/frame-selection state.

## E2E UI Flows

End-to-end click/tap flows live in `.maestro/` and run through Maestro against
the iOS Simulator:

```sh
scripts/maestro-e2e.sh
```

Those flows launch the app with a debug-only fixture mode, load generated photo
and video media, tap the visible editor controls, and assert the resulting UI.
