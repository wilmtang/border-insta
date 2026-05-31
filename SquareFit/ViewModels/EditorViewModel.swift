import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins

struct ExportedImage: Identifiable, Equatable {
    let url: URL

    var id: URL { url }
}

@MainActor
@Observable
final class EditorViewModel {

    // MARK: - Image State
    var selectedItem: PhotosPickerItem?
    var selectedImage: UIImage?
    var blurredPreview: UIImage?

    // MARK: - Editor State
    var backgroundType: BackgroundType = .white
    var selectedGradient: GradientPreset = .sunset
    var scale: CGFloat = 0.85
    var aspectRatio: AspectRatio = .square
    var exportQuality: ExportQuality = .instagram

    // MARK: - Export State
    var exportedImage: ExportedImage?
    var exportErrorMessage: String?
    var isExporting = false

    // MARK: - Load Image

    func loadImage() async {
        guard let item = selectedItem else { return }
        defer { selectedItem = nil }

        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let uiImage = UIImage(data: data) {
                selectedImage = uiImage
                exportedImage = nil
                exportErrorMessage = nil
                generateBlurPreview(from: uiImage)
            }
        } catch {
            print("Failed to load image: \(error)")
        }
    }

    // MARK: - Export

    func exportImage() async {
        guard let image = selectedImage, !isExporting else { return }

        isExporting = true
        exportErrorMessage = nil
        defer { isExporting = false }

        let backgroundType = backgroundType
        let selectedGradient = selectedGradient
        let scale = scale
        let aspectRatio = aspectRatio
        let exportQuality = exportQuality

        do {
            let fileURL = try await Task.detached(priority: .userInitiated) {
                try SquareFitImageRenderer.renderJPEGFile(
                    image: image,
                    backgroundType: backgroundType,
                    scale: scale,
                    gradientPreset: selectedGradient,
                    aspectRatio: aspectRatio,
                    exportQuality: exportQuality
                )
            }.value

            exportedImage = ExportedImage(url: fileURL)
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Reset

    func reset() {
        selectedItem = nil
        selectedImage = nil
        blurredPreview = nil
        backgroundType = .white
        selectedGradient = .sunset
        scale = 0.85
        aspectRatio = .square
        exportQuality = .instagram
        exportedImage = nil
        exportErrorMessage = nil
    }

    // MARK: - Private

    private func generateBlurPreview(from image: UIImage) {
        guard let ciImage = CIImage(image: image) else { return }
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = ciImage
        filter.radius = 40

        guard let output = filter.outputImage else { return }
        let context = CIContext()
        // Crop to original extent since blur expands the image
        guard let cgImage = context.createCGImage(output, from: ciImage.extent) else { return }
        blurredPreview = UIImage(cgImage: cgImage)
    }
}
