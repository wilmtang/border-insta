# SquareFit

SquareFit is a native iOS app for turning photos and common iPhone video formats into social-ready framed media, clean exports, or metadata-only copies. It uses SwiftUI, PhotosUI, UIKit sharing, AVFoundation, MapKit, and Core Image rendering with no web runtime.

## License

AGPL-3.0-or-later. See [LICENSE](LICENSE).

## Showcase

<p align="center">
  <img src="docs/assets/squarefit-demo.gif" alt="SquareFit demo showing the editor, border controls, and metadata privacy tools" width="260">
</p>

<p align="center">
  <img src="docs/assets/squarefit-editor-media.jpg" alt="SquareFit editor with a framed photo and media quality controls" width="220">
  <img src="docs/assets/squarefit-border-controls.jpg" alt="SquareFit border controls for mode, background, fit, and ratio" width="220">
  <img src="docs/assets/squarefit-metadata-privacy.jpg" alt="SquareFit metadata editor highlighting precise photo location privacy controls" width="220">
</p>

## Features

- Pick photos, Live Photos, and videos from the user's photo library with `PhotosPicker`.
- Preview the final composition in a stable editor stage, so controls do not jump when switching between tall, wide, and square photos.
- Play and pause video or Live Photo previews inside the editor, with frame controls synced to playback position.
- Split controls into Media edits and Border edits so quality, HDR, rotation, metadata, and frame tools are separate from padding and canvas controls.
- Choose white, black, blurred, gradient, or custom color backgrounds.
- Adjust foreground media scale, rotation, aspect ratio, background, and HDR/brightness boost.
- Export in 1:1, 4:5, 3:4, 4:3, 16:9, 9:16, or 6:16 formats with compact social-oriented labels in the editor.
- Switch between Add Border and Original Frame output. Original Frame lets the app work as a pure metadata viewer/editor without adding padding.
- Search, review, remove, and edit EXIF/photo metadata and QuickTime/video metadata.
- Review privacy-sensitive metadata first, including location, capture time, camera/device, lens, software, and ownership-like fields. Proprietary Apple MakerNote fields are identified separately from camera make/model fields.
- Edit timestamp fields with a date and time picker.
- Edit GPS metadata with a map, tap-to-set coordinates, MapKit address suggestions, coordinate fields, and remove-location action.
- Hide the large location editor unless the media already has GPS data or the user searches for location fields.
- Extract a still frame from a video or Live Photo with a thumbnail timeline scrubber and export it as an image using the current quality setting.
- See red dots on editor tools that have changed the current photo or video, then long-press a marked tool to reset only that edit group.
- Reset edits without discarding the imported media.
- Restore the current editing session when the app is backgrounded, quit, or later relaunched.
- Batch export photos and videos with either current editor settings or saved batch settings, including searchable saved presets and clearer preset actions.
- Choose export quality:
  - Instagram: feed-ready output size with JPEG quality 0.9.
  - High: up to 2x the Instagram size with JPEG quality 0.96.
  - Original: renders a canvas that preserves the selected photo's source pixels at max scale with JPEG quality 1.0.
- See an estimated export size beside the quality controls.
- Preserve video color/HDR metadata as much as possible. Original Frame video exports use passthrough when no visual adjustment is applied.
- Includes App Store-ready iPhone app icon assets in `Assets.xcassets/AppIcon.appiconset`.

## Requirements

- Xcode 15 or newer
- iOS 17 or newer
- Swift 5

## Project Structure

```text
SquareFit/
  Models/Types.swift                  Shared editor enums and export sizing
  Styles/GlassmorphismModifier.swift  Native material panel styles
  Utilities/SquareFitImageRenderer.swift
  ViewModels/EditorViewModel.swift    Main-actor editor state, restore, and export flow
  Views/ContentView.swift             App shell, toolbar, preview stage, sharing
  Views/ControlsView.swift            Media and border editing controls
  Views/ImageEditorView.swift         SwiftUI canvas preview and playable media layer
  Views/UploaderView.swift            Photo picker entry view
```

## Build and Run

Open `SquareFit.xcodeproj` in Xcode, select the `SquareFit` scheme, and run on an iOS simulator or device.

From the command line:

```sh
xcodebuild -project SquareFit.xcodeproj -scheme SquareFit -destination 'generic/platform=iOS Simulator' build
```

Run the launch sanity e2e check:

```sh
scripts/sanity-e2e.sh
```

## Release Configuration

The committed project settings are development defaults. Before TestFlight, App Store, or device distribution work, confirm these release-specific values:

- `PRODUCT_BUNDLE_IDENTIFIER` is currently `com.squarefit.app`; replace it with the owned App Store bundle identifier for distribution.
- `DEVELOPMENT_TEAM` is intentionally not committed. Set the team in Xcode or a local/release `.xcconfig` that matches the distribution account.
- `TARGETED_DEVICE_FAMILY = 1` makes the target iPhone-only.
- Supported orientations are portrait-only. Treat landscape or iPad support as an explicit product and layout change, not an accidental signing tweak.

## Implementation Notes

The app is intentionally native-first:

- UI state lives in an iOS 17 `@Observable` view model isolated to the main actor.
- Long export work runs off the main actor and returns temporary media URLs for the system share sheet.
- Export rendering uses `UIGraphicsImageRenderer` with `format.scale = 1`, so the selected export size maps directly to output pixels.
- The preview sits inside a fixed-height stage and fits the selected aspect ratio inside that stage. This keeps the controls visually stable while still showing the actual output crop.
- The preview uses the same canvas math as export, with an AVPlayer layer overlaid for playable videos and Live Photos.
- Video exports use AVFoundation. Original Frame exports can passthrough common iPhone video containers, while framed or HDR-adjusted exports use a Core Image video composition.
- The metadata editor flattens readable image and video metadata into editable fields, prioritizes privacy-sensitive fields, and uses ImageIO/AVFoundation metadata writing during export.
- Restorable editor state is saved in Application Support plus UserDefaults metadata so the current import can recover after app backgrounding or relaunch.
