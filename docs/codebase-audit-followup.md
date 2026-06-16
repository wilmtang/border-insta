# SquareFit codebase audit — follow-up (independent review)

> Second-pass audit. Date 2026-06-16. Reviewer: independent (Claude).
> This complements `docs/codebase-audit.md` (the Codex audit). It (1) confirms
> the A01–A10 fixes from that audit are real, and (2) records new findings not
> covered there.
>
> **Status:** all B01–B08 fixes have been applied in this branch (see the Status
> column and the Resolution log). The project was **not** compiled in the fixing
> environment (no macOS/Xcode toolchain); changes are code-reviewed, not
> build-verified. B01 additionally warrants an on-device confirmation, and B08's
> test target still needs to be wired in Xcode.

## Scope and method

Reviewed all Swift sources under `SquareFit/` (ViewModels, Models, Utilities,
Views, Styles), `Info.plist`, the Xcode project settings, `scripts/sanity-e2e.sh`,
and the git history of the fix commits. A compile/build was **not** run in this
environment (no macOS/Xcode toolchain available); findings are from code
inspection. The Codex audit reports a clean `xcodebuild` on the user's Mac.

## Verification of the existing audit (A01–A10)

All ten fixes are present in the tree and match their commit messages and the
code paths they claim to touch:

- **A01** `SquareFitVideoRenderer.renderVideoFile` now takes `keptMetadataGroups`;
  `writableMetadata` filters by `!isRemoved && keptGroups.contains(group)` and
  returns `[]` when no group is kept; both current and batch video exports pass
  `preferences.keptMetadataGroups`. Image path filters identically. Confirmed.
- **A02** `needsComposition` now includes `hasRotation(...)`; original-frame
  render size derives from `rotatedBoundingSize`; the original video branch
  rotates the `CIImage` before scaling. Confirmed.
- **A03/A04** `mediaLoadGeneration` + `ensureCurrentMediaLoad` guards; frame
  refresh generations invalidated on reset/clear and re-checked against the live
  URL. Confirmed.
- **A05** `ControlsView.isEdited(.frame)` returns `viewModel.hasFrameSelectionEdits`.
  Confirmed.
- **A06** `BatchExportFailure` tracking + `batchCompletionText` / error alert on
  full failure. Confirmed.
- **A07** owned-temp URL tracking, cleanup on replace/clear/share-dismiss, and a
  startup sweep of stale `SquareFit-*` temp files. Confirmed.
- **A08** `ExportSizeGuard` 50 MP cap on image and video paths +
  `ExportError.exportSizeTooLarge`. Confirmed.
- **A09** `scripts/sanity-e2e.sh` launch smoke test. Confirmed.
- **A10** README "Release Configuration" section. Confirmed.

Verdict on the prior work: solid. The fixes are well-targeted, the generation-token
pattern for async races is applied consistently, and the metadata filtering is
the right shape. No regressions in the changed code.

## New findings

| ID | Severity | Status | Area | Problem | Evidence | Fix applied |
|---|---|---|---|---|---|---|
| B01 | Medium | ✅ Fixed (verify on device) | Video privacy (gap in A01) | A01 strips **movie-level** metadata via `exportSession.metadata`, but the passthrough path (`AVAssetExportPresetPassthrough`) copies tracks verbatim, so a **timed-metadata track** (where GPS can live on some captures) was not removed. | `SquareFitImageRenderer.renderVideoFile` passthrough preset + `exportSession.metadata`. | The passthrough path now exports an `AVMutableComposition` containing only video+audio tracks (preferred transform preserved), dropping metadata/text/chapter tracks without re-encoding. Still set `exportSession.metadata` for movie-level. |
| B02 | Medium | ✅ Fixed | Image metadata correctness | Keeping the **Dimensions** group re-embedded the source `Orientation` / `{TIFF}.Orientation` and pixel-dimension tags into an already-upright, possibly-resized export → double rotation and stale dimensions. | `render` bakes orientation in; `jpegData` merged `metadataDictionary`; `typedMetadataValue` echoed source orientation/pixel values. | `metadataDictionary` now takes the rendered pixel size; `normalizedMetadataValue` forces any `*orientation` tag to `1` and rewrites pixel-dimension tags from the rendered image size. |
| B03 | Medium | ✅ Fixed | UX / metadata correctness | The Location editor let users add a precise GPS location, but export only emitted entries whose group is kept (default empty), so an explicitly added location was silently dropped. | `setMetadataLocation` added `.gps` entries; export gated on `keptGroups.contains(.gps)`; default empty. | `setMetadataLocation` now inserts `.gps` into `preferences.keptMetadataGroups`, so an explicitly added/edited location is honored on export. (Side effect: other original GPS fields become kept too — acceptable given the explicit user action.) |
| B04 | Low–Med | ✅ Fixed | Storage / temp leak | `processBatch` imported each picked video into a `SquareFit-Video-*.mov` temp file but never deleted it (unlike single-item load), accumulating until the 24 h startup sweep. | `processBatch` video branch had no cleanup of `pickedMovie.url`. | `processBatch` now tracks imported source temp URLs and deletes them in a `defer` at function end (outputs use distinct UUIDs and are untouched). |
| B05 | Low | ✅ Fixed | Async race (launch) | `restoreRestorableSessionIfNeeded` mutated media state after `await`s without participating in `mediaLoadGeneration`, so a fast media pick during restore could clobber/ be clobbered. | `ContentView` `.task` + `.onChange(selectedItem)`; restore awaited then assigned. | Restore now bumps and captures `mediaLoadGeneration`, performs all awaits into locals, then guards `isCurrentMediaLoad(generation)` before assigning any media state. |
| B06 | Low | ✅ Fixed | Deprecation / build risk | `AVAsset(url:)` is deprecated as of iOS 18 in favor of `AVURLAsset(url:)`. | 5 call sites across renderer + view model. | All `AVAsset(url:)` call sites switched to `AVURLAsset(url:)`. |
| B07 | Low | ✅ Fixed | Latent color bug | `Color(hex:)` / `UIColor(hex:)` parsed 8-char hex as ARGB while `hexString` emits 6-char RRGGBB; latent mismatch. | `Types.swift` hex inits + `hexString`. | Both 8-char parsers now read **RRGGBBAA** (alpha last), the common web/SwiftUI convention, matching the RRGGBB(+optional AA) ordering of `hexString`. |
| B08 | Info | ⚠️ Partial (target wiring pending) | Test coverage (re A09) | Only a launch smoke test existed; metadata/render/rotation/race logic had no unit coverage. | No XCTest target. | Added `SquareFitTests/` with XCTest sources covering metadata classification, export-size math, rotation bounding, hex round-trips, and `EditorSettings` Codable defaults. The test bundle target must be added in Xcode (can't be created/validated without a build here — see `SquareFitTests/README.md`). |

## Suggested order (as applied)

1. **B01** — closes the A01 privacy gap (verify on device).
2. **B03** — honor explicitly added locations.
3. **B02** — correct display orientation when Dimensions kept.
4. **B04 / B05** — reliability/storage cleanup.
5. **B08** — tests around these paths.
6. **B06 / B07** — hygiene.

## Resolution log

_(appended per fix; newest last)_

- **B01** — `SquareFitVideoRenderer.renderVideoFile` now exports a
  `mediaTracksOnlyComposition` (video + audio, preferred transform preserved) on
  the passthrough path, dropping metadata/text/chapter tracks without
  re-encoding. Movie-level metadata is still set via `exportSession.metadata`.
  Needs an on-device check that a real captured video no longer leaks location
  after an Original-Frame export.
- **B02** — `metadataDictionary` now receives the rendered pixel size;
  `normalizedMetadataValue` forces any `*orientation` tag to `1` and rewrites
  `PixelXDimension`/`PixelWidth`/`ImageWidth` and the height equivalents from the
  rendered image, so keeping the Dimensions group no longer double-rotates or
  reports stale dimensions.
- **B03** — `setMetadataLocation` now inserts `.gps` into
  `preferences.keptMetadataGroups`, so a location the user explicitly adds/edits
  is written on export instead of being silently dropped. Removing a location
  still works via `removeMetadataLocation` (entries flagged removed).
- **B04** — `processBatch` now tracks each imported video temp URL and deletes
  them (filtered through `ownedTemporaryURL`) in a `defer` at function end.
  Output files use distinct UUIDs and are retained via `exportedTemporaryURLs`.
- **B05** — `restoreRestorableSessionIfNeeded` bumps and captures
  `mediaLoadGeneration`, computes all awaited values into locals, then guards
  `isCurrentMediaLoad(generation)` before assigning any media state in both the
  image and video branches.
- **B06** — all five `AVAsset(url:)` call sites (4 in `EditorViewModel`, 1 in
  `SquareFitImageRenderer`) replaced with `AVURLAsset(url:)`.
- **B07** — both `Color(hex:)` and `UIColor(hex:)` 8-char branches now parse
  **RRGGBBAA** (alpha last) instead of ARGB, consistent with each other and with
  `UIColor.hexString`'s RR-GG-BB ordering.
- **B08** — added `SquareFitTests/` with XCTest sources (metadata
  classification, export-size math, metadata-entry properties, hex round-trips,
  `EditorSettings` Codable defaulting) plus `SquareFitTests/README.md`. The test
  bundle target still needs to be created in Xcode (couldn't be generated or
  validated headless); renderer internals remain private and need a small
  visibility change for deeper coverage.

## Notes

- No security-sensitive or malicious patterns found. No force-unwraps on
  untrusted input in hot paths; `as!` is confined to the `PlayerContainerView`
  layer cast, which is safe.
- The async-race hardening from A03/A04 is genuinely good and was reused for B05.
