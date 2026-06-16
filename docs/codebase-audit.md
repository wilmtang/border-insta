# SquareFit codebase audit

> **Living audit.** Last updated 2026-06-16.
> Grounded in the current repository state and a local simulator build, not a
> blank-page review.

## Scope

Reviewed the full app surface in `SquareFit/`, the Xcode project, docs, assets,
and persistence/export flows. Baseline command:

```sh
xcodebuild -project SquareFit.xcodeproj -scheme SquareFit -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Result: **build succeeded**. No XCTest target or test plan was found.

## TL;DR verdict

The app builds cleanly and the UI is coherent, but the highest-risk code sits in
media export and async editor state. The most important issues to fix first are:
video metadata privacy settings are not applied, original-frame video rotation
is ignored, stale async work can overwrite newer media state, and the repo lacks
tests around the renderer paths that are easiest to regress.

## Findings

| ID | Severity | Status | Area | Problem | Evidence | Proposed fix / result |
|---|---|---|---|---|---|---|
| A01 | High | Fixed | Video metadata privacy | Video export ignored the user's `keptMetadataGroups` setting. Image export filtered by metadata group, but video export passed all readable video metadata into `SquareFitVideoRenderer`, and the renderer wrote every not-removed item that had an identifier. | `SquareFit/ViewModels/EditorViewModel.swift` now passes `preferences.keptMetadataGroups` into current and batch video exports; `SquareFit/Utilities/SquareFitImageRenderer.swift` now filters video metadata by kept group and emits `[]` when no groups are kept. | Fixed by adding `keptMetadataGroups` to `SquareFitVideoRenderer.renderVideoFile` and applying the same `!entry.isRemoved && keptGroups.contains(entry.group)` rule used by image export. |
| A02 | High | Open | Video export correctness | Rotation is silently ignored for Original Frame video exports unless HDR is also changed. The UI exposes rotation as a media edit, and image original-frame export applies rotation, but video `needsComposition` only considers framed output or HDR. | `SquareFit/Utilities/SquareFitImageRenderer.swift:401` excludes `rotationDegrees` from `needsComposition`; `SquareFit/Utilities/SquareFitImageRenderer.swift:445` original video composition scales the frame but does not rotate; `SquareFit/Views/ControlsView.swift:475` marks rotation as an editable media panel. | Treat non-zero rotation as requiring composition. Adjust original-video `renderSize` for quarter turns, rotate the `CIImage` in the original branch, and keep passthrough only when output mode is original, HDR is zero, rotation is zero, and metadata handling does not require rewriting. |
| A03 | Medium | Open | Async media loading | Selecting media starts an untracked `Task`, and `loadSelectedItem()` mutates editor state after several awaits without a generation check. A slower first selection can overwrite a faster later selection. | `SquareFit/Views/ContentView.swift:44` starts `Task { await viewModel.loadSelectedItem() }`; `SquareFit/ViewModels/EditorViewModel.swift:271` loads the item without cancellation or generation; state is assigned after awaits at `SquareFit/ViewModels/EditorViewModel.swift:290` and `SquareFit/ViewModels/EditorViewModel.swift:306`. | Keep a `mediaLoadGeneration` or `currentLoadTask`. Increment/cancel when selection changes or media is cleared, then check the generation before every state write after an await. |
| A04 | Medium | Open | Async frame refresh | Frame refreshes use generation tokens, but media reset/load paths do not invalidate those tokens. An old refresh can still update the thumbnail or blur preview after media has changed if no newer refresh incremented the generation. | `SquareFit/ViewModels/EditorViewModel.swift:497` increments `videoFrameRefreshGeneration` only inside refresh; `SquareFit/ViewModels/EditorViewModel.swift:570` resets video frame state without invalidating in-flight work; `SquareFit/ViewModels/EditorViewModel.swift:691` resets Live Photo state without invalidating `livePhotoFrameRefreshGeneration`. | Increment both frame generations whenever media loading starts, media is cleared, or frame state is reset. Also verify the URL used for the async thumbnail still equals the selected URL before applying the result. |
| A05 | Medium | Open | Editor UI state | The frame-edit red dot never appears. `hasFrameSelectionEdits` exists and `hasEditedCurrentMedia` includes it, but `isEdited(.frame)` always returns `false`, so users get no visual signal and long-press reset is hidden for changed frame selections. | `SquareFit/ViewModels/EditorViewModel.swift:171` computes frame edits; `SquareFit/ViewModels/EditorViewModel.swift:164` includes frame edits in unsaved edits; `SquareFit/Views/ControlsView.swift:483` returns `false` for the frame panel. | Change `isEdited(.frame)` to `viewModel.hasFrameSelectionEdits`. Add a small UI/unit check for video and Live Photo frame changes. |
| A06 | Medium | Open | Batch export UX | Batch export can partially fail while still presenting a successful share sheet. Each failure overwrites one `exportErrorMessage`, the final progress only says how many files finished, and skipped media from `guard` failures is silent. | `SquareFit/ViewModels/EditorViewModel.swift:454` silently continues if image data cannot load; `SquareFit/ViewModels/EditorViewModel.swift:471` overwrites the last batch error; `SquareFit/ViewModels/EditorViewModel.swift:476` reports only finished file count; `SquareFit/ViewModels/EditorViewModel.swift:480` shares partial output whenever any file succeeded. | Track `failedItems: [(index, reason)]`, include failures in `batchProgressText`, and present a completion summary before sharing partial results. For skipped unsupported items, record an explicit failure reason. |
| A07 | Medium | Open | Storage cleanup | Imported videos, extracted Live Photo videos, and exported files are written to temporary storage, but the app does not track or clean them up. Large videos and repeated exports can leave substantial files behind until the system eventually purges temp storage. | `SquareFit/ViewModels/EditorViewModel.swift:20` copies picked videos to temp; `SquareFit/ViewModels/EditorViewModel.swift:734` writes Live Photo video data to temp; `SquareFit/Utilities/SquareFitImageRenderer.swift:94` writes JPEG exports to temp; `SquareFit/Utilities/SquareFitImageRenderer.swift:412` writes video exports to temp. | Track owned temp URLs in the view model. Delete previous imports when media changes, delete replaced export bundles after the share sheet dismisses, and run a startup cleanup for old `SquareFit-*` temp files. |
| A08 | Medium | Open | Memory/performance | Original-quality exports can allocate very large canvases with no pixel-area cap. A high-megapixel panorama rendered into a tall aspect ratio can create a canvas much larger than the source and push `UIGraphicsImageRenderer` or video composition into memory pressure. | `SquareFit/Models/Types.swift:133` derives framed original size from source pixels; `SquareFit/Models/Types.swift:251` returns that size for `.original`; `SquareFit/Models/Types.swift:281` returns source pixels for original-frame `.original`; `SquareFit/Utilities/SquareFitImageRenderer.swift:73` renders the full canvas in memory. | Add a max pixel-area or max long-edge guard for image and video exports, with a user-facing warning when the requested Original output is too large. Consider tiling or a streaming renderer only if true source-size export is required. |
| A09 | Medium | Open | Test coverage | There are no automated tests despite renderer, metadata, and async state code that is easy to regress. The build succeeds, but there is no safety net for metadata stripping, render sizes, rotation behavior, or picker race handling. | Repository scan found no `*Tests*` target, `Package.swift`, or `.xctestplan`; the Xcode project has a single `SquareFit` app target. | Add automated sanity coverage. Start with an end-to-end launch script and then grow pure unit tests for export sizing, metadata grouping/filtering, GPS edit/remove, video composition decisions, and generation-token behavior. |
| A10 | Low | Open | Release configuration | Some release settings look placeholder-like or under-documented: bundle identifier is `com.squarefit.app`, no `DEVELOPMENT_TEAM` is configured, supported orientation is portrait only, and the target is iPhone-only. These may be intentional, but they should be explicit before device/archive/App Store work. | `SquareFit.xcodeproj/project.pbxproj:345` sets marketing version; `SquareFit.xcodeproj/project.pbxproj:346` sets the bundle id; `SquareFit.xcodeproj/project.pbxproj:339` and `SquareFit.xcodeproj/project.pbxproj:368` force portrait; `SquareFit.xcodeproj/project.pbxproj:350` and `SquareFit.xcodeproj/project.pbxproj:379` target device family `1`. | Move release identifiers into `.xcconfig` files or document them in the README. Confirm whether landscape/iPad are deliberately unsupported, and add `DEVELOPMENT_TEAM` only in a local or release config that matches the distribution workflow. |

## Suggested fix order

| Order | Finding | Reason |
|---|---|---|
| 1 | A01 | Privacy promises must match export behavior. |
| 2 | A02 | Users can apply an edit that export drops silently. |
| 3 | A03 + A04 | Async state races can corrupt the active editing session. |
| 4 | A09 | Tests make the media fixes much safer to land. |
| 5 | A05-A08 | These improve trust, reliability, and storage behavior. |
| 6 | A10 | Release hygiene after runtime behavior is stable. |

## Verification notes

- `xcodebuild -project SquareFit.xcodeproj -scheme SquareFit -destination 'platform=iOS Simulator,name=iPhone 17' build` succeeded on 2026-06-16.
- Xcode emitted one App Intents metadata warning because the app does not depend on AppIntents; this is harmless for the current code.
- No tests were run because the repo currently has no test target.
