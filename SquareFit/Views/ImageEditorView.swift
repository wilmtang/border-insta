import SwiftUI
import CoreImage

struct ImageEditorView: View {
    var viewModel: EditorViewModel

    var body: some View {
        let backgroundType = viewModel.backgroundType
        let outputMode = viewModel.outputMode
        let scale = viewModel.scale
        let image = viewModel.selectedPreviewImage
        let blurred = viewModel.blurredPreview
        let gradient = viewModel.selectedGradient
        let rotationDegrees = viewModel.rotationDegrees
        let hdrBoost = viewModel.hdrBoost
        let showGrid = viewModel.preferences.showGridOverlay
        let isVideo = viewModel.selectedMediaKind == .video

        ZStack {
            Canvas { context, size in
                guard let image else { return }

                let rect = CGRect(origin: .zero, size: size)

                if outputMode == .original {
                    context.draw(
                        context.resolve(Image(uiImage: adjustedImage(image, hdrBoost: hdrBoost))),
                        in: rect
                    )
                    return
                }

                switch backgroundType {
                case .white:
                    context.fill(Path(rect), with: .color(.white))

                case .black:
                    context.fill(Path(rect), with: .color(.black))

                case .blur:
                    if let blurred {
                        let resolved = context.resolve(Image(uiImage: blurred))
                        let fillScale = max(
                            size.width / blurred.size.width,
                            size.height / blurred.size.height
                        )
                        let width = blurred.size.width * fillScale
                        let height = blurred.size.height * fillScale
                        let x = (size.width - width) / 2
                        let y = (size.height - height) / 2
                        context.draw(resolved, in: CGRect(x: x, y: y, width: width, height: height))
                        context.fill(Path(rect), with: .color(.white.opacity(0.05)))
                    } else {
                        context.fill(Path(rect), with: .color(.gray.opacity(0.3)))
                    }

                case .gradient:
                    context.fill(
                        Path(rect),
                        with: .linearGradient(
                            Gradient(colors: gradient.colors),
                            startPoint: .zero,
                            endPoint: CGPoint(x: size.width, y: size.height)
                        )
                    )
                }

                drawForeground(
                    image: image,
                    scale: scale,
                    rotationDegrees: rotationDegrees,
                    hdrBoost: hdrBoost,
                    in: size,
                    context: &context
                )
            }

            if showGrid {
                GridOverlayView()
                    .allowsHitTesting(false)
            }

            if isVideo {
                Image(systemName: "play.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(.black.opacity(0.35), in: Circle())
                    .shadow(radius: 10)
                    .accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 18, x: 0, y: 10)
        .accessibilityLabel(isVideo ? "Video preview" : "Image preview")
    }

    private func drawForeground(
        image: UIImage,
        scale: CGFloat,
        rotationDegrees: Double,
        hdrBoost: Double,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let image = adjustedImage(image, hdrBoost: hdrBoost)
        let rotation = CGFloat(rotationDegrees * .pi / 180)
        let rotatedBounds = rotatedBoundingSize(for: image.size, radians: rotation)
        let scaleToFit = min(
            size.width / rotatedBounds.width,
            size.height / rotatedBounds.height
        )
        let finalScale = scaleToFit * scale
        let width = image.size.width * finalScale
        let height = image.size.height * finalScale

        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: .radians(rotation))
        context.draw(
            context.resolve(Image(uiImage: image)),
            in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        )
    }

    private func rotatedBoundingSize(for size: CGSize, radians: CGFloat) -> CGSize {
        let sine = abs(sin(radians))
        let cosine = abs(cos(radians))

        return CGSize(
            width: size.width * cosine + size.height * sine,
            height: size.width * sine + size.height * cosine
        )
    }

    private func adjustedImage(_ image: UIImage, hdrBoost: Double) -> UIImage {
        guard abs(hdrBoost) >= 0.01,
              let ciImage = CIImage(image: image) else {
            return image
        }

        let adjusted = ciImage.applyingFilter(
            "CIExposureAdjust",
            parameters: [kCIInputEVKey: hdrBoost]
        )
        let colorSpace = CGColorSpace(name: CGColorSpace.extendedSRGB) ?? CGColorSpaceCreateDeviceRGB()
        let context = CIContext(options: [.workingColorSpace: colorSpace])

        guard let cgImage = context.createCGImage(adjusted, from: adjusted.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
}

private struct GridOverlayView: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            Path { path in
                for index in 1...2 {
                    let x = size.width * CGFloat(index) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))

                    let y = size.height * CGFloat(index) / 3
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
            .stroke(.white.opacity(0.55), lineWidth: 1)
            .shadow(color: .black.opacity(0.35), radius: 1)
        }
    }

}
