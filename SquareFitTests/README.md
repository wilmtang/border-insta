# SquareFitTests

Unit tests for the logic most prone to silent regression: metadata
classification, export-size math, metadata-entry computed properties, hex color
round-trips, and `EditorSettings` Codable defaulting. Added for audit finding
**B08** (see `docs/codebase-audit-followup.md`).

## Wiring the test target (one-time, in Xcode)

These source files are committed but are **not yet attached to a test target** —
a Unit Testing Bundle can't be created or validated in the headless environment
where they were written. To run them:

1. In Xcode: **File ▸ New ▸ Target… ▸ Unit Testing Bundle**, name it
   `SquareFitTests`, with the host application set to `SquareFit`.
2. Remove the auto-generated sample test file, then add the existing files in
   this folder to the new target (check "SquareFitTests" target membership).
3. Ensure the `SquareFit` target's Debug build has **Enable Testability = YES**
   (the default) so `@testable import SquareFit` resolves.
4. Run with **⌘U**, or:

   ```sh
   xcodebuild test \
     -project SquareFit.xcodeproj \
     -scheme SquareFit \
     -destination 'platform=iOS Simulator,name=iPhone 17'
   ```

## What is not yet covered

The renderer internals (`ExportSizeGuard` 50 MP cap, rotation bounding,
`metadataDictionary` / `normalizedMetadataValue`, video composition) are
`private`. Exercising them directly would need small visibility changes
(e.g. `internal` + `@testable`) or extracting the math into testable helpers.
That refactor is left as a follow-up; the current tests cover the
internal-visibility surface without changing production access levels.
