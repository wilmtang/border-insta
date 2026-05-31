import SwiftUI

struct ImageEditorView: View {
    var viewModel: EditorViewModel

    var body: some View {
        // Read all observable properties in body so SwiftUI tracks changes
        let backgroundType = viewModel.backgroundType
        let scale = viewModel.scale
        let image = viewModel.selectedImage
        let blurred = viewModel.blurredPreview
        let gradient = viewModel.selectedGradient

        Canvas { context, size in
            guard let image = image else { return }

            let rect = CGRect(origin: .zero, size: size)

            // 1. Draw background
            switch backgroundType {
            case .white:
                context.fill(Path(rect), with: .color(.white))

            case .black:
                context.fill(Path(rect), with: .color(.black))

            case .blur:
                if let blurred = blurred {
                    let resolved = context.resolve(Image(uiImage: blurred))
                    let fillScale = max(
                        size.width / blurred.size.width,
                        size.height / blurred.size.height
                    )
                    let w = blurred.size.width * fillScale
                    let h = blurred.size.height * fillScale
                    let x = (size.width - w) / 2
                    let y = (size.height - h) / 2
                    context.draw(resolved, in: CGRect(x: x, y: y, width: w, height: h))

                    // Subtle overlay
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

            // 2. Draw foreground image (centered, scaled)
            let scaleToFit = min(
                size.width / image.size.width,
                size.height / image.size.height
            )
            let finalScale = scaleToFit * scale
            let w = image.size.width * finalScale
            let h = image.size.height * finalScale
            let x = (size.width - w) / 2
            let y = (size.height - h) / 2

            let resolved = context.resolve(Image(uiImage: image))
            context.draw(resolved, in: CGRect(x: x, y: y, width: w, height: h))
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 18, x: 0, y: 10)
        .accessibilityLabel("Image preview")
    }
}
