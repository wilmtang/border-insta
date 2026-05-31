# SquareFit

SquareFit is a native iOS app for turning photos and common iPhone video formats into social-ready framed media, clean exports, or metadata-only copies. It uses SwiftUI, PhotosUI, UIKit sharing, AVFoundation, MapKit, and Core Image rendering with no web runtime.

## Features

- Pick photos, Live Photos, and videos from the user's photo library with `PhotosPicker`.
- Preview the final composition in a stable editor stage, so controls do not jump when switching between tall, wide, and square photos.
- Choose white, black, blurred, or gradient backgrounds.
- Adjust foreground media scale, rotation, aspect ratio, background, and HDR/brightness boost.
- Export in 1:1, 4:5, 3:4, 4:3, 16:9, 9:16, or 6:16 formats.
- Switch between Add Border and Original Frame output. Original Frame lets the app work as a pure metadata viewer/editor without adding padding.
- Search, review, remove, and edit EXIF/photo metadata and QuickTime/video metadata.
- Review privacy-sensitive metadata first, including location, capture time, camera/device, lens, software, and ownership-like fields.
- Edit timestamp fields with a date and time picker.
- Edit GPS metadata with a map, address search, coordinate fields, and remove-location action.
- Extract a still frame from a video with a frame slider and export it as an image using the current quality setting.
- Batch export photos and videos with either current editor settings or saved batch settings.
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
  ViewModels/EditorViewModel.swift    Main-actor editor state and export flow
  Views/ContentView.swift             App shell, toolbar, preview stage, sharing
  Views/ControlsView.swift            Editing controls
  Views/ImageEditorView.swift         SwiftUI canvas preview
  Views/UploaderView.swift            Photo picker entry view
```

## Build and Run

Open `SquareFit.xcodeproj` in Xcode, select the `SquareFit` scheme, and run on an iOS simulator or device.

From the command line:

```sh
xcodebuild -project SquareFit.xcodeproj -scheme SquareFit -destination 'generic/platform=iOS Simulator' build
```

## Implementation Notes

The app is intentionally native-first:

- UI state lives in an iOS 17 `@Observable` view model isolated to the main actor.
- Long export work runs off the main actor and returns temporary media URLs for the system share sheet.
- Export rendering uses `UIGraphicsImageRenderer` with `format.scale = 1`, so the selected export size maps directly to output pixels.
- The preview sits inside a fixed-height stage and fits the selected aspect ratio inside that stage. This keeps the controls visually stable while still showing the actual output crop.
- Video exports use AVFoundation. Original Frame exports can passthrough common iPhone video containers, while framed or HDR-adjusted exports use a Core Image video composition.
- The metadata editor flattens readable image and video metadata into editable fields, prioritizes privacy-sensitive fields, and uses ImageIO/AVFoundation metadata writing during export.
