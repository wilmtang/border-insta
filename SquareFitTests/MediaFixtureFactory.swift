// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AVFoundation
import UIKit

enum MediaFixtureFactory {
    static func makeImage(
        width: Int = 120,
        height: Int = 80,
        color: UIColor = .systemBlue
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(
            size: CGSize(width: width, height: height),
            format: format
        ).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    static func makeVideo(
        size: CGSize = CGSize(width: 64, height: 48),
        frameCount: Int = 4,
        frameRate: Int32 = 4,
        metadata: [AVMetadataItem] = []
    ) async throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("FakeMedia-\(UUID().uuidString)")
            .appendingPathExtension("mov")

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        writer.metadata = metadata

        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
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
            throw FixtureError.cannotAddVideoInput
        }

        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? FixtureError.writerFailed
        }
        writer.startSession(atSourceTime: .zero)

        let colors: [UIColor] = [.systemRed, .systemGreen, .systemBlue, .systemYellow]
        for frameIndex in 0..<max(1, frameCount) {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
            }

            let color = colors[frameIndex % colors.count]
            let pixelBuffer = try makePixelBuffer(size: size, color: color)
            let presentationTime = CMTime(value: CMTimeValue(frameIndex), timescale: frameRate)

            guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                throw writer.error ?? FixtureError.pixelBufferAppendFailed
            }
        }

        input.markAsFinished()
        try await finishWriting(writer)
        return outputURL
    }

    static func quickTimeLocationMetadata(_ value: String = "+37.331700-122.030700/") -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataLocationISO6709
        item.value = value as NSString
        item.extendedLanguageTag = "und"
        return item.copy() as? AVMetadataItem ?? item
    }

    private static func makePixelBuffer(size: CGSize, color: UIColor) throws -> CVPixelBuffer {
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
            throw FixtureError.pixelBufferCreationFailed
        }

        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw FixtureError.pixelBufferCreationFailed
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

    private static func finishWriting(_ writer: AVAssetWriter) async throws {
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }

        if writer.status != .completed {
            throw writer.error ?? FixtureError.writerFailed
        }
    }
}

private enum FixtureError: Error {
    case cannotAddVideoInput
    case pixelBufferAppendFailed
    case pixelBufferCreationFailed
    case writerFailed
}
