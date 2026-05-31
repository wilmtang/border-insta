# SquareFit

SquareFit is a native iOS app for turning photos into social-ready framed images. It uses SwiftUI, PhotosUI, UIKit sharing, and Core Image rendering with no web runtime.

## Features

- Pick photos from the user's photo library with `PhotosPicker`.
- Preview the final composition in a stable editor stage, so controls do not jump when switching between tall, wide, and square photos.
- Choose white, black, blurred, or gradient backgrounds.
- Adjust foreground image scale.
- Export in 1:1, 4:5, or 16:9 formats.
- Choose export quality:
  - Instagram: feed-ready output size with JPEG quality 0.9.
  - High: up to 2x the Instagram size with JPEG quality 0.96.
  - Original: renders a canvas that preserves the selected photo's source pixels at max scale with JPEG quality 1.0.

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
- Long export work runs off the main actor and returns a temporary JPEG file URL for the system share sheet.
- Export rendering uses `UIGraphicsImageRenderer` with `format.scale = 1`, so the selected export size maps directly to output pixels.
- The preview sits inside a fixed-height stage and fits the selected aspect ratio inside that stage. This keeps the controls visually stable while still showing the actual output crop.
