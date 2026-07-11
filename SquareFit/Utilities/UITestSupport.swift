// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

#if DEBUG
import AVFoundation
import SwiftUI

enum SquareFitUITestMode {
    static let launchArgument = "--squarefit-ui-testing"
    static let maestroLaunchArgument = "squarefitUITesting"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument) ||
            ProcessInfo.processInfo.arguments.contains(maestroLaunchArgument)
    }
}

struct UITestFixturePanel: View {
    @Bindable var viewModel: EditorViewModel
    @State private var isLoadingVideo = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    viewModel.loadUITestPhoto()
                } label: {
                    Label("Load Test Photo", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("uitest.loadPhoto")

                Button {
                    Task {
                        isLoadingVideo = true
                        defer { isLoadingVideo = false }
                        await viewModel.loadUITestVideo()
                    }
                } label: {
                    if isLoadingVideo {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Load Test Video", systemImage: "video")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isLoadingVideo)
                .accessibilityIdentifier("uitest.loadVideo")
            }

            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("uitest.status")
        }
        .padding(12)
        .glassPanel()
    }

    private var statusText: String {
        let media = switch viewModel.selectedMediaKind {
        case .image?: "Photo loaded"
        case .video?: "Video loaded"
        case nil: "No media loaded"
        }

        let export = viewModel.exportedBundle == nil ? "No export" : "Export ready"
        return "\(media). \(export)."
    }
}

@MainActor
extension EditorViewModel {
    func resetForUITesting() {
        clearSelectedMedia()
        preferences = AppPreferences()
        savedBatches = []
    }

    func loadUITestPhoto() {
        clearSelectedMedia()

        let image = UITestMediaFactory.image(
            size: CGSize(width: 320, height: 180),
            color: .systemTeal
        )
        let metadata = [
            MetadataEntry(
                path: "{GPS}.Latitude",
                label: "Latitude",
                value: "37.331700",
                group: .gps
            ),
            MetadataEntry(
                path: "{GPS}.Longitude",
                label: "Longitude",
                value: "-122.030700",
                group: .gps
            ),
            MetadataEntry(
                path: "{TIFF}.Make",
                label: "Make",
                value: "SquareFit UITest Camera",
                group: .camera
            )
        ]

        selectedMediaKind = .image
        selectedImage = image
        selectedVideoURL = nil
        selectedVideoThumbnail = nil
        selectedVideoDuration = nil
        originalImageData = image.jpegData(compressionQuality: 0.95)
        blurredPreview = image
        metadataEntries = metadata
        originalMetadataEntries = metadata
        outputMode = .framed
        backgroundType = .white
        scale = 0.85
        aspectRatio = .square
        exportQuality = .original
        rotationDegrees = 0
        hdrBoost = 0
    }

    func loadUITestVideo() async {
        clearSelectedMedia()

        do {
            let url = try await UITestMediaFactory.video()
            let thumbnail = UITestMediaFactory.image(
                size: CGSize(width: 64, height: 48),
                color: .systemOrange
            )

            selectedMediaKind = .video
            selectedImage = nil
            selectedVideoURL = url
            selectedVideoThumbnail = thumbnail
            selectedVideoDuration = 1
            originalImageData = nil
            blurredPreview = thumbnail
            metadataEntries = await VideoMetadataReader.entries(from: url)
            originalMetadataEntries = metadataEntries
            videoPreviewFrames = [
                UITestMediaFactory.image(size: CGSize(width: 64, height: 48), color: .systemRed),
                UITestMediaFactory.image(size: CGSize(width: 64, height: 48), color: .systemGreen),
                UITestMediaFactory.image(size: CGSize(width: 64, height: 48), color: .systemBlue)
            ]
            outputMode = .framed
            backgroundType = .white
            scale = 0.85
            aspectRatio = .square
            exportQuality = .original
            rotationDegrees = 0
            hdrBoost = 0
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}

private enum UITestMediaFactory {
    static func image(size: CGSize, color: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    static func video() async throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SquareFit-UITest-\(UUID().uuidString)")
            .appendingPathExtension("mov")
        let size = CGSize(width: 64, height: 48)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        )
        input.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height)
            ]
        )

        guard writer.canAdd(input) else {
            throw UITestFixtureError.cannotAddVideoInput
        }

        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? UITestFixtureError.writerFailed
        }
        writer.startSession(atSourceTime: .zero)

        let colors: [UIColor] = [.systemRed, .systemGreen, .systemBlue, .systemYellow]
        for frameIndex in 0..<4 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }

            let buffer = try pixelBuffer(size: size, color: colors[frameIndex])
            let time = CMTime(value: CMTimeValue(frameIndex), timescale: 4)
            guard adaptor.append(buffer, withPresentationTime: time) else {
                throw writer.error ?? UITestFixtureError.pixelBufferAppendFailed
            }
        }

        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed else {
            throw writer.error ?? UITestFixtureError.writerFailed
        }

        return outputURL
    }

    private static func pixelBuffer(size: CGSize, color: UIColor) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32BGRA,
            nil,
            &pixelBuffer
        )

        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw UITestFixtureError.pixelBufferCreationFailed
        }

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw UITestFixtureError.pixelBufferCreationFailed
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        let b = UInt8(max(0, min(255, (blue * 255).rounded())))
        let g = UInt8(max(0, min(255, (green * 255).rounded())))
        let r = UInt8(max(0, min(255, (red * 255).rounded())))
        let a = UInt8(max(0, min(255, (alpha * 255).rounded())))

        for y in 0..<height {
            let row = bytes.advanced(by: y * bytesPerRow)
            for x in 0..<width {
                let offset = x * 4
                row[offset] = b
                row[offset + 1] = g
                row[offset + 2] = r
                row[offset + 3] = a
            }
        }

        return pixelBuffer
    }
}

private enum UITestFixtureError: Error {
    case cannotAddVideoInput
    case pixelBufferAppendFailed
    case pixelBufferCreationFailed
    case writerFailed
}
#endif
