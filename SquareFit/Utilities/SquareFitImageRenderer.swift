import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

struct SquareFitImageRenderer {

    /// Renders the final export image with the selected background at high resolution.
    static func render(
        image: UIImage,
        backgroundType: BackgroundType,
        scale: CGFloat,
        gradientPreset: GradientPreset,
        aspectRatio: AspectRatio,
        exportQuality: ExportQuality
    ) -> UIImage {
        let exportSize = exportQuality.exportSize(for: image, aspectRatio: aspectRatio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: exportSize, format: format)

        return renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            let rect = CGRect(origin: .zero, size: exportSize)

            // 1. Draw background
            switch backgroundType {
            case .white:
                ctx.setFillColor(UIColor.white.cgColor)
                ctx.fill(rect)

            case .black:
                ctx.setFillColor(UIColor.black.cgColor)
                ctx.fill(rect)

            case .blur:
                drawBlurBackground(image: image, in: rect, context: ctx)

            case .gradient:
                drawGradientBackground(preset: gradientPreset, in: rect, context: ctx)
            }

            // 2. Draw foreground image (centered, scaled)
            let scaleToFit = min(exportSize.width / image.size.width,
                                 exportSize.height / image.size.height)
            let finalScale = scaleToFit * scale
            let w = image.size.width * finalScale
            let h = image.size.height * finalScale
            let x = (exportSize.width - w) / 2
            let y = (exportSize.height - h) / 2

            // Subtle shadow behind the image
            ctx.setShadow(offset: CGSize(width: 0, height: 4),
                          blur: 16,
                          color: UIColor.black.withAlphaComponent(0.25).cgColor)

            image.draw(in: CGRect(x: x, y: y, width: w, height: h))

            // Reset shadow
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
        }
    }

    static func renderJPEGFile(
        image: UIImage,
        backgroundType: BackgroundType,
        scale: CGFloat,
        gradientPreset: GradientPreset,
        aspectRatio: AspectRatio,
        exportQuality: ExportQuality
    ) throws -> URL {
        let renderedImage = render(
            image: image,
            backgroundType: backgroundType,
            scale: scale,
            gradientPreset: gradientPreset,
            aspectRatio: aspectRatio,
            exportQuality: exportQuality
        )

        guard let data = renderedImage.jpegData(
            compressionQuality: exportQuality.jpegCompressionQuality
        ) else {
            throw ExportError.jpegEncodingFailed
        }

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SquareFit-\(UUID().uuidString)")
            .appendingPathExtension("jpg")

        try data.write(to: fileURL, options: [.atomic])
        return fileURL
    }

    // MARK: - Blur Background

    private static func drawBlurBackground(
        image: UIImage,
        in rect: CGRect,
        context: CGContext
    ) {
        guard let ciImage = CIImage(image: image) else {
            // Fallback to white
            context.setFillColor(UIColor.white.cgColor)
            context.fill(rect)
            return
        }

        let filter = CIFilter.gaussianBlur()
        filter.inputImage = ciImage
        filter.radius = 50

        guard let outputImage = filter.outputImage else { return }
        let ciContext = CIContext()
        guard let cgImage = ciContext.createCGImage(outputImage, from: ciImage.extent) else { return }

        let blurredImage = UIImage(cgImage: cgImage)
        let scaleToFill = max(rect.width / blurredImage.size.width,
                              rect.height / blurredImage.size.height)
        let w = blurredImage.size.width * scaleToFill
        let h = blurredImage.size.height * scaleToFill
        let x = (rect.width - w) / 2
        let y = (rect.height - h) / 2

        blurredImage.draw(in: CGRect(x: x, y: y, width: w, height: h))

        // Subtle brightness overlay
        context.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor)
        context.fill(rect)
    }

    // MARK: - Gradient Background

    private static func drawGradientBackground(
        preset: GradientPreset,
        in rect: CGRect,
        context: CGContext
    ) {
        let uiColors = preset.uiColors
        let cgColors = uiColors.map { $0.cgColor }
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
}

enum ExportError: LocalizedError {
    case jpegEncodingFailed

    var errorDescription: String? {
        switch self {
        case .jpegEncodingFailed:
            return "The image could not be encoded as a JPEG."
        }
    }
}
