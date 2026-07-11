// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import ImageIO

private enum ExportSizeGuard {
    static let maxPixelCount: CGFloat = 50_000_000

    static func validate(_ size: CGSize) throws {
        let roundedSize = size.roundedToPixels
        let pixelCount = roundedSize.width * roundedSize.height

        guard roundedSize.width.isFinite,
              roundedSize.height.isFinite,
              pixelCount <= maxPixelCount else {
            throw ExportError.exportSizeTooLarge(roundedSize)
        }
    }
}

struct SquareFitImageRenderer {
    private static let sharedCIContext = CIContext(
        options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB) ?? CGColorSpaceCreateDeviceRGB()
        ]
    )

    /// Renders the final export image with the selected background at high resolution.
    static func render(image: UIImage, settings: EditorSettings) throws -> UIImage {
        if settings.outputMode == .original {
            return try renderOriginalFrame(image: image, settings: settings)
        }

        let exportSize = settings.exportQuality.exportSize(
            for: image,
            aspectRatio: settings.aspectRatio,
            outputMode: settings.outputMode
        )
        try ExportSizeGuard.validate(exportSize)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .extended

        let renderer = UIGraphicsImageRenderer(size: exportSize, format: format)

        return renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            let rect = CGRect(origin: .zero, size: exportSize)

            drawBackground(
                image: image,
                backgroundType: settings.backgroundType,
                gradientPreset: settings.selectedGradient,
                customColorHex: settings.customBackgroundHex,
                in: rect,
                context: ctx
            )

            drawForegroundImage(
                image,
                in: rect,
                scale: settings.scale,
                rotationDegrees: settings.rotationDegrees,
                hdrBoost: settings.hdrBoost,
                context: ctx
            )
        }
    }

    private static func renderOriginalFrame(image: UIImage, settings: EditorSettings) throws -> UIImage {
        let exportSize = originalFrameExportSize(for: image, settings: settings)
        try ExportSizeGuard.validate(exportSize)

        let drawImage = rotatedImage(
            adjustedImage(image, hdrBoost: settings.hdrBoost),
            degrees: settings.rotationDegrees
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .extended

        let renderer = UIGraphicsImageRenderer(size: exportSize, format: format)

        return renderer.image { _ in
            drawImage.draw(in: CGRect(origin: .zero, size: exportSize))
        }
    }

    static func renderJPEGFile(
        image: UIImage,
        settings: EditorSettings,
        metadataEntries: [MetadataEntry],
        keptMetadataGroups: Set<MetadataKeepGroup>
    ) throws -> URL {
        let renderedImage = try render(image: image, settings: settings)
        let data = try jpegData(
            from: renderedImage,
            compressionQuality: settings.exportQuality.jpegCompressionQuality,
            metadataEntries: metadataEntries,
            keptMetadataGroups: keptMetadataGroups
        )

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SquareFit-\(UUID().uuidString)")
            .appendingPathExtension("jpg")

        try data.write(to: fileURL, options: [.atomic])
        return fileURL
    }

    // MARK: - Drawing

    static func drawBackground(
        image: UIImage?,
        backgroundType: BackgroundType,
        gradientPreset: GradientPreset,
        customColorHex: String,
        in rect: CGRect,
        context: CGContext
    ) {
        switch backgroundType {
        case .white:
            context.setFillColor(UIColor.white.cgColor)
            context.fill(rect)

        case .black:
            context.setFillColor(UIColor.black.cgColor)
            context.fill(rect)

        case .blur:
            if let image {
                drawBlurBackground(image: image, in: rect, context: context)
            } else {
                context.setFillColor(UIColor.systemGray5.cgColor)
                context.fill(rect)
            }

        case .gradient:
            drawGradientBackground(preset: gradientPreset, in: rect, context: context)

        case .custom:
            context.setFillColor(UIColor(hex: customColorHex).cgColor)
            context.fill(rect)
        }
    }

    private static func drawForegroundImage(
        _ image: UIImage,
        in rect: CGRect,
        scale: CGFloat,
        rotationDegrees: Double,
        hdrBoost: Double,
        context: CGContext
    ) {
        let drawImage = adjustedImage(image, hdrBoost: hdrBoost)
        let rotation = CGFloat(rotationDegrees * .pi / 180)
        let rotatedBounds = rotatedBoundingSize(for: drawImage.size, radians: rotation)
        let scaleToFit = min(rect.width / rotatedBounds.width, rect.height / rotatedBounds.height)
        let finalScale = scaleToFit * scale
        let width = drawImage.size.width * finalScale
        let height = drawImage.size.height * finalScale

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: rotation)
        context.setShadow(
            offset: CGSize(width: 0, height: 4),
            blur: 16,
            color: UIColor.black.withAlphaComponent(0.25).cgColor
        )

        drawImage.draw(in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        context.restoreGState()
    }

    // MARK: - Metadata

    private static func jpegData(
        from image: UIImage,
        compressionQuality: CGFloat,
        metadataEntries: [MetadataEntry],
        keptMetadataGroups: Set<MetadataKeepGroup>
    ) throws -> Data {
        guard let cgImage = image.cgImage else {
            guard let data = image.jpegData(compressionQuality: compressionQuality) else {
                throw ExportError.jpegEncodingFailed
            }
            return data
        }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw ExportError.jpegEncodingFailed
        }

        var properties: [String: Any] = [
            kCGImageDestinationLossyCompressionQuality as String: compressionQuality
        ]

        if let metadata = metadataDictionary(
            from: metadataEntries,
            keeping: keptMetadataGroups,
            renderedPixelSize: CGSize(width: cgImage.width, height: cgImage.height)
        ) {
            properties.merge(metadata) { _, new in new }
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw ExportError.metadataEncodingFailed
        }

        return data as Data
    }

    private static func metadataDictionary(
        from entries: [MetadataEntry],
        keeping keptGroups: Set<MetadataKeepGroup>,
        renderedPixelSize: CGSize
    ) -> [String: Any]? {
        guard !keptGroups.isEmpty else { return nil }

        var root: [String: Any] = [:]

        for entry in entries where !entry.isRemoved && keptGroups.contains(entry.group) {
            let pathParts = entry.path.split(separator: ".", maxSplits: 1).map(String.init)
            let value = normalizedMetadataValue(for: entry, renderedPixelSize: renderedPixelSize)

            if pathParts.count == 2 {
                var nested = root[pathParts[0]] as? [String: Any] ?? [:]
                nested[pathParts[1]] = value
                root[pathParts[0]] = nested
            } else {
                root[entry.path] = value
            }
        }

        return root.isEmpty ? nil : root
    }

    /// The exported image is always re-rendered upright at its final pixel size,
    /// so echoing the source `Orientation` or source pixel dimensions would make
    /// viewers re-rotate the image (double rotation) or read stale dimensions
    /// (audit B02). Force orientation to 1 and rewrite pixel-dimension tags from
    /// the rendered output; everything else uses the normal typed value.
    private static func normalizedMetadataValue(
        for entry: MetadataEntry,
        renderedPixelSize: CGSize
    ) -> Any {
        let lowercasedPath = entry.path.lowercased()

        if lowercasedPath.hasSuffix("orientation") {
            return 1
        }

        if lowercasedPath.contains("pixelxdimension") ||
            lowercasedPath.hasSuffix("pixelwidth") ||
            lowercasedPath.hasSuffix("imagewidth") {
            return Int(renderedPixelSize.width.rounded())
        }

        if lowercasedPath.contains("pixelydimension") ||
            lowercasedPath.hasSuffix("pixelheight") ||
            lowercasedPath.hasSuffix("imageheight") {
            return Int(renderedPixelSize.height.rounded())
        }

        return typedMetadataValue(for: entry)
    }

    private static func typedMetadataValue(for entry: MetadataEntry) -> Any {
        let lowercasedPath = entry.path.lowercased()
        let trimmedValue = entry.value.trimmingCharacters(in: .whitespacesAndNewlines)

        if lowercasedPath.contains("{gps}") {
            if lowercasedPath.contains("latitude") ||
                lowercasedPath.contains("longitude") ||
                lowercasedPath.contains("altitude") ||
                lowercasedPath.contains("speed") ||
                lowercasedPath.contains("direction") {
                return Double(trimmedValue) ?? trimmedValue
            }
        }

        if lowercasedPath.contains("pixel") ||
            lowercasedPath.contains("width") ||
            lowercasedPath.contains("height") ||
            lowercasedPath.contains("orientation") {
            return Int(trimmedValue) ?? trimmedValue
        }

        if let number = Double(trimmedValue),
           lowercasedPath.contains("exposure") ||
            lowercasedPath.contains("brightness") ||
            lowercasedPath.contains("fnumber") ||
            lowercasedPath.contains("iso") ||
            lowercasedPath.contains("focal") {
            return number
        }

        return trimmedValue
    }

    // MARK: - Blur Background

    private static func drawBlurBackground(
        image: UIImage,
        in rect: CGRect,
        context: CGContext
    ) {
        guard let ciImage = CIImage(image: image) else {
            context.setFillColor(UIColor.white.cgColor)
            context.fill(rect)
            return
        }

        let filter = CIFilter.gaussianBlur()
        filter.inputImage = ciImage
        filter.radius = 50

        guard let outputImage = filter.outputImage else { return }
        guard let cgImage = Self.sharedCIContext.createCGImage(outputImage, from: ciImage.extent) else { return }

        let blurredImage = UIImage(cgImage: cgImage)
        let scaleToFill = max(rect.width / blurredImage.size.width,
                              rect.height / blurredImage.size.height)
        let width = blurredImage.size.width * scaleToFill
        let height = blurredImage.size.height * scaleToFill
        let x = (rect.width - width) / 2
        let y = (rect.height - height) / 2

        blurredImage.draw(in: CGRect(x: x, y: y, width: width, height: height))

        context.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor)
        context.fill(rect)
    }

    // MARK: - Gradient Background

    private static func drawGradientBackground(
        preset: GradientPreset,
        in rect: CGRect,
        context: CGContext
    ) {
        let cgColors = preset.uiColors.map { $0.cgColor }
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: cgColors as CFArray,
            locations: nil
        ) else { return }

        context.drawLinearGradient(
            gradient,
            start: .zero,
            end: CGPoint(x: rect.width, y: rect.height),
            options: []
        )
    }

    private static func rotatedBoundingSize(for size: CGSize, radians: CGFloat) -> CGSize {
        let sine = abs(sin(radians))
        let cosine = abs(cos(radians))

        return CGSize(
            width: size.width * cosine + size.height * sine,
            height: size.width * sine + size.height * cosine
        )
    }

    private static func adjustedImage(_ image: UIImage, hdrBoost: Double) -> UIImage {
        guard abs(hdrBoost) >= 0.01,
              let ciImage = CIImage(image: image) else {
            return image
        }

        let adjusted = ciImage.applyingFilter(
            "CIExposureAdjust",
            parameters: [kCIInputEVKey: hdrBoost]
        )
        guard let cgImage = Self.sharedCIContext.createCGImage(adjusted, from: adjusted.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private static func rotatedImage(_ image: UIImage, degrees: Double) -> UIImage {
        let normalized = (Int(degrees.rounded()) % 360 + 360) % 360
        guard normalized != 0 else { return image }

        let swapsAxes = normalized == 90 || normalized == 270
        let outputSize = swapsAxes
            ? CGSize(width: image.size.height, height: image.size.width)
            : image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        format.preferredRange = .extended

        return UIGraphicsImageRenderer(size: outputSize, format: format).image { context in
            let cgContext = context.cgContext
            cgContext.translateBy(x: outputSize.width / 2, y: outputSize.height / 2)
            cgContext.rotate(by: CGFloat(Double(normalized) * .pi / 180))
            image.draw(
                in: CGRect(
                    x: -image.size.width / 2,
                    y: -image.size.height / 2,
                    width: image.size.width,
                    height: image.size.height
                )
            )
        }
    }

    private static func originalFrameExportSize(
        for image: UIImage,
        settings: EditorSettings
    ) -> CGSize {
        let sourceSize = image.pixelDimensions
        let normalizedRotation = (Int(settings.rotationDegrees.rounded()) % 360 + 360) % 360
        let displaySize = normalizedRotation == 90 || normalizedRotation == 270
            ? CGSize(width: sourceSize.height, height: sourceSize.width)
            : sourceSize

        switch settings.exportQuality {
        case .instagram:
            return displaySize.scaledToFit(maxLongEdge: 1080).roundedToPixels
        case .high:
            return displaySize.scaledToFit(maxLongEdge: 2160).roundedToPixels
        case .original:
            return displaySize.roundedToPixels
        }
    }
}

struct SquareFitVideoRenderer {

    static func renderVideoFile(
        videoURL: URL,
        previewImage: UIImage?,
        settings: EditorSettings,
        metadataEntries: [MetadataEntry] = [],
        keptMetadataGroups: Set<MetadataKeepGroup> = []
    ) async throws -> URL {
        let asset = AVURLAsset(url: videoURL)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw ExportError.videoLoadingFailed
        }

        let sourceSize = try await orientedSize(of: videoTrack)
        let renderSize = renderSize(
            for: sourceSize,
            settings: settings
        )
        try ExportSizeGuard.validate(renderSize)
        let colorProperties = try? await colorProperties(of: videoTrack)
        let needsComposition = settings.outputMode == .framed ||
            abs(settings.hdrBoost) >= 0.01 ||
            hasRotation(settings.rotationDegrees)
        let videoComposition = needsComposition
            ? makeVideoComposition(
                asset: asset,
                renderSize: renderSize,
                previewImage: previewImage,
                settings: settings,
                colorProperties: colorProperties
            )
            : nil

        // For the passthrough path, export a composition that contains only the
        // video and audio tracks. This strips any timed-metadata / text / chapter
        // tracks (which can carry location on some captures) without re-encoding,
        // closing a privacy gap that setting movie-level metadata alone leaves
        // open (audit B01). The composition branch re-renders frames, so its
        // output already never carries the source's metadata tracks.
        let exportAsset: AVAsset = needsComposition
            ? asset
            : ((try? await mediaTracksOnlyComposition(from: asset)) ?? asset)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SquareFit-Video-\(UUID().uuidString)")
            .appendingPathExtension(needsComposition ? "mp4" : "mov")

        guard let exportSession = AVAssetExportSession(
            asset: exportAsset,
            presetName: needsComposition
                ? AVAssetExportPresetHighestQuality
                : AVAssetExportPresetPassthrough
        ) else {
            throw ExportError.videoExportFailed
        }

        exportSession.videoComposition = videoComposition
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.metadata = writableMetadata(
            from: metadataEntries,
            keeping: keptMetadataGroups
        )

        try await exportSession.export(to: outputURL, as: needsComposition ? .mp4 : .mov)

        return outputURL
    }

    private static func makeVideoComposition(
        asset: AVAsset,
        renderSize: CGSize,
        previewImage: UIImage?,
        settings: EditorSettings,
        colorProperties: VideoColorProperties?
    ) -> AVMutableVideoComposition {
        let composition = AVMutableVideoComposition(asset: asset) { request in
            let sourceImage = request.sourceImage
            let renderRect = CGRect(origin: .zero, size: renderSize)

            if settings.outputMode == .original {
                let adjusted = adjustedCIImage(sourceImage, hdrBoost: settings.hdrBoost)
                let rotated = rotatedCIImage(adjusted, degrees: settings.rotationDegrees)
                request.finish(
                    with: scaleToFill(rotated, in: renderRect).cropped(to: renderRect),
                    context: nil
                )
                return
            }

            let background = backgroundImage(
                for: settings.backgroundType,
                gradientPreset: settings.selectedGradient,
                customColorHex: settings.customBackgroundHex,
                sourceImage: sourceImage,
                previewImage: previewImage,
                renderRect: renderRect
            )
            let foreground = foregroundImage(
                from: sourceImage,
                renderRect: renderRect,
                scale: settings.scale,
                rotationDegrees: settings.rotationDegrees,
                hdrBoost: settings.hdrBoost
            )

            request.finish(
                with: foreground.composited(over: background).cropped(to: renderRect),
                context: nil
            )
        }

        composition.renderSize = renderSize
        composition.frameDuration = CMTime(value: 1, timescale: 30)
        applyColorProperties(colorProperties, to: composition)
        return composition
    }

    private static func backgroundImage(
        for backgroundType: BackgroundType,
        gradientPreset: GradientPreset,
        customColorHex: String,
        sourceImage: CIImage,
        previewImage: UIImage?,
        renderRect: CGRect
    ) -> CIImage {
        switch backgroundType {
        case .white:
            return CIImage(color: CIColor(color: UIColor.white)).cropped(to: renderRect)
        case .black:
            return CIImage(color: CIColor(color: UIColor.black)).cropped(to: renderRect)
        case .gradient:
            let colors = gradientPreset.uiColors
            let filter = CIFilter.linearGradient()
            filter.point0 = CGPoint(x: renderRect.minX, y: renderRect.minY)
            filter.point1 = CGPoint(x: renderRect.maxX, y: renderRect.maxY)
            filter.color0 = CIColor(color: colors.first ?? .systemBlue)
            filter.color1 = CIColor(color: colors.last ?? .systemPurple)
            let fallback = CIImage(color: CIColor(color: UIColor.systemGray))
            return (filter.outputImage ?? fallback).cropped(to: renderRect)
        case .blur:
            let imageForBlur = CIImage(image: previewImage ?? UIImage()) ?? sourceImage
            let filledImage = scaleToFill(imageForBlur, in: renderRect)
            return filledImage
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 50])
                .cropped(to: renderRect)
        case .custom:
            return CIImage(color: CIColor(color: UIColor(hex: customColorHex))).cropped(to: renderRect)
        }
    }

    private static func foregroundImage(
        from sourceImage: CIImage,
        renderRect: CGRect,
        scale: CGFloat,
        rotationDegrees: Double,
        hdrBoost: Double
    ) -> CIImage {
        let adjustedImage = adjustedCIImage(sourceImage, hdrBoost: hdrBoost)
        let sourceExtent = adjustedImage.extent
        let centered = adjustedImage.transformed(
            by: CGAffineTransform(
                translationX: -sourceExtent.midX,
                y: -sourceExtent.midY
            )
        )
        let rotated = centered.transformed(
            by: CGAffineTransform(rotationAngle: CGFloat(rotationDegrees * .pi / 180))
        )
        let rotatedExtent = rotated.extent
        let fitScale = min(
            renderRect.width / rotatedExtent.width,
            renderRect.height / rotatedExtent.height
        ) * scale

        let scaled = rotated.transformed(
            by: CGAffineTransform(scaleX: fitScale, y: fitScale)
        )
        let scaledExtent = scaled.extent

        return scaled.transformed(
            by: CGAffineTransform(
                translationX: renderRect.midX - scaledExtent.midX,
                y: renderRect.midY - scaledExtent.midY
            )
        )
    }

    private static func scaleToFill(_ image: CIImage, in rect: CGRect) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else {
            return CIImage(color: CIColor(color: UIColor.systemGray)).cropped(to: rect)
        }

        let scale = max(rect.width / extent.width, rect.height / extent.height)
        let scaled = image
            .transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let scaledExtent = scaled.extent

        return scaled.transformed(
            by: CGAffineTransform(
                translationX: rect.midX - scaledExtent.midX,
                y: rect.midY - scaledExtent.midY
            )
        )
    }

    private static func renderSize(for sourceSize: CGSize, settings: EditorSettings) -> CGSize {
        if settings.outputMode == .original {
            let displaySize = rotatedBoundingSize(
                for: sourceSize,
                degrees: settings.rotationDegrees
            )

            switch settings.exportQuality {
            case .instagram:
                return displaySize.scaledToFit(maxLongEdge: 1080).roundedToPixels
            case .high:
                return displaySize.scaledToFit(maxLongEdge: 2160).roundedToPixels
            case .original:
                return displaySize.roundedToPixels
            }
        }

        let baseSize = settings.aspectRatio.instagramExportSize
        let sourcePreservingSize = sourcePreservingExportSize(
            sourceSize: sourceSize,
            targetRatio: settings.aspectRatio.value
        )

        switch settings.exportQuality {
        case .instagram:
            return baseSize
        case .high:
            let multiplier = min(
                2,
                max(
                    1,
                    min(
                        sourcePreservingSize.width / baseSize.width,
                        sourcePreservingSize.height / baseSize.height
                    )
                )
            )
            return baseSize.scaled(by: multiplier).roundedToPixels
        case .original:
            return sourcePreservingSize
        }
    }

    private static func sourcePreservingExportSize(
        sourceSize: CGSize,
        targetRatio: CGFloat
    ) -> CGSize {
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return CGSize(width: 1080, height: 1080)
        }

        let sourceRatio = sourceSize.width / sourceSize.height

        if sourceRatio > targetRatio {
            return CGSize(
                width: sourceSize.width,
                height: sourceSize.width / targetRatio
            ).roundedToPixels
        } else {
            return CGSize(
                width: sourceSize.height * targetRatio,
                height: sourceSize.height
            ).roundedToPixels
        }
    }

    private static func rotatedBoundingSize(for size: CGSize, degrees: Double) -> CGSize {
        guard hasRotation(degrees) else { return size }

        let radians = CGFloat(degrees * .pi / 180)
        let sine = abs(sin(radians))
        let cosine = abs(cos(radians))

        return CGSize(
            width: size.width * cosine + size.height * sine,
            height: size.width * sine + size.height * cosine
        )
    }

    /// Builds a composition containing only the source video and audio tracks.
    /// Used on the passthrough export path so timed-metadata, text, and chapter
    /// tracks (which can carry location data) are not copied into the output.
    private static func mediaTracksOnlyComposition(from asset: AVAsset) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        let duration = try await asset.load(.duration)
        let timeRange = CMTimeRange(start: .zero, duration: duration)

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        for track in videoTracks {
            guard let compositionTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { continue }
            try compositionTrack.insertTimeRange(timeRange, of: track, at: .zero)
            compositionTrack.preferredTransform = try await track.load(.preferredTransform)
        }

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        for track in audioTracks {
            guard let compositionTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { continue }
            try compositionTrack.insertTimeRange(timeRange, of: track, at: .zero)
        }

        return composition
    }

    private static func orientedSize(of track: AVAssetTrack) async throws -> CGSize {
        let naturalSize = try await track.load(.naturalSize)
        let preferredTransform = try await track.load(.preferredTransform)
        let transformedSize = naturalSize.applying(preferredTransform)
        return CGSize(width: abs(transformedSize.width), height: abs(transformedSize.height))
    }

    private static func adjustedCIImage(_ image: CIImage, hdrBoost: Double) -> CIImage {
        guard abs(hdrBoost) >= 0.01 else { return image }

        return image.applyingFilter(
            "CIExposureAdjust",
            parameters: [kCIInputEVKey: hdrBoost]
        )
    }

    private static func rotatedCIImage(_ image: CIImage, degrees: Double) -> CIImage {
        guard hasRotation(degrees) else { return image }

        let extent = image.extent
        let centered = image.transformed(
            by: CGAffineTransform(
                translationX: -extent.midX,
                y: -extent.midY
            )
        )
        let rotated = centered.transformed(
            by: CGAffineTransform(rotationAngle: CGFloat(degrees * .pi / 180))
        )
        let rotatedExtent = rotated.extent

        return rotated.transformed(
            by: CGAffineTransform(
                translationX: -rotatedExtent.minX,
                y: -rotatedExtent.minY
            )
        )
    }

    private static func hasRotation(_ degrees: Double) -> Bool {
        let normalized = (Int(degrees.rounded()) % 360 + 360) % 360
        return normalized != 0
    }

    private static func writableMetadata(
        from entries: [MetadataEntry],
        keeping keptGroups: Set<MetadataKeepGroup>
    ) -> [AVMetadataItem] {
        guard !keptGroups.isEmpty else { return [] }

        return entries.compactMap { entry -> AVMetadataItem? in
            guard !entry.isRemoved,
                  keptGroups.contains(entry.group),
                  let identifier = entry.metadataIdentifier else {
                return nil
            }

            let item = AVMutableMetadataItem()
            item.identifier = AVMetadataIdentifier(rawValue: identifier)
            item.value = entry.value as NSString
            item.extendedLanguageTag = "und"
            return item.copy() as? AVMetadataItem
        }
    }

    private static func colorProperties(of track: AVAssetTrack) async throws -> VideoColorProperties? {
        let formatDescriptions = try await track.load(.formatDescriptions)
        guard let formatDescription = formatDescriptions.first,
              let extensions = CMFormatDescriptionGetExtensions(formatDescription) as? [String: Any] else {
            return nil
        }

        return VideoColorProperties(
            primaries: extensions[kCMFormatDescriptionExtension_ColorPrimaries as String] as? String,
            transferFunction: extensions[kCMFormatDescriptionExtension_TransferFunction as String] as? String,
            ycbcrMatrix: extensions[kCMFormatDescriptionExtension_YCbCrMatrix as String] as? String
        )
    }

    private static func applyColorProperties(
        _ colorProperties: VideoColorProperties?,
        to composition: AVMutableVideoComposition
    ) {
        guard let colorProperties else {
            return
        }

        if let primaries = colorProperties.primaries {
            composition.colorPrimaries = primaries
        }

        if let transferFunction = colorProperties.transferFunction {
            composition.colorTransferFunction = transferFunction
        }

        if let ycbcrMatrix = colorProperties.ycbcrMatrix {
            composition.colorYCbCrMatrix = ycbcrMatrix
        }
    }

    private struct VideoColorProperties {
        let primaries: String?
        let transferFunction: String?
        let ycbcrMatrix: String?
    }
}

enum ExportError: LocalizedError {
    case jpegEncodingFailed
    case metadataEncodingFailed
    case mediaLoadingFailed
    case noMediaSelected
    case videoLoadingFailed
    case videoExportFailed
    case exportSizeTooLarge(CGSize)

    var errorDescription: String? {
        switch self {
        case .jpegEncodingFailed:
            return "The image could not be encoded as a JPEG."
        case .metadataEncodingFailed:
            return "The image metadata could not be written."
        case .mediaLoadingFailed:
            return "The selected media could not be loaded."
        case .noMediaSelected:
            return "Choose a photo or video before exporting."
        case .videoLoadingFailed:
            return "The selected video could not be read."
        case .videoExportFailed:
            return "The video could not be exported."
        case .exportSizeTooLarge(let size):
            return "The requested export is too large (\(Int(size.width)) x \(Int(size.height)) px). Choose High or Instagram quality, or use a smaller canvas."
        }
    }
}
