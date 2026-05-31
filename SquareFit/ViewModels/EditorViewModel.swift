import SwiftUI
import PhotosUI
import Photos
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreTransferable
import UniformTypeIdentifiers
import AVFoundation
import ImageIO

struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let fileName = "SquareFit-Video-\(UUID().uuidString).mov"
            let copyURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

            if FileManager.default.fileExists(atPath: copyURL.path) {
                try FileManager.default.removeItem(at: copyURL)
            }

            try FileManager.default.copyItem(at: received.file, to: copyURL)
            return PickedMovie(url: copyURL)
        }
    }
}

@MainActor
@Observable
final class EditorViewModel {

    // MARK: - Picker State

    var selectedItem: PhotosPickerItem?
    var batchItems: [PhotosPickerItem] = []

    // MARK: - Media State

    var selectedMediaKind: EditableMediaKind?
    var selectedImage: UIImage?
    var selectedVideoURL: URL?
    var selectedVideoThumbnail: UIImage?
    var originalImageData: Data?
    var blurredPreview: UIImage?
    var metadataEntries: [MetadataEntry] = []

    // MARK: - Live Photo State

    var isLivePhoto = false
    var livePhotoVideoURL: URL?
    var livePhotoPreviewFrames: [UIImage] = []
    var livePhotoKeyFramePosition = 0.0
    var isLoadingLivePhotoFrames = false

    // MARK: - Editor State

    var backgroundType: BackgroundType = .white
    var selectedGradient: GradientPreset = .sunset
    var scale: CGFloat = 0.85
    var aspectRatio: AspectRatio = .square
    var exportQuality: ExportQuality = .instagram
    var rotationDegrees: Double = 0

    // MARK: - Persistent State

    var preferences: AppPreferences {
        didSet { persistPreferences() }
    }

    var savedBatches: [BatchPreset] {
        didSet { persistSavedBatches() }
    }

    var selectedBatchPresetID: UUID?

    // MARK: - Export State

    var exportedBundle: ExportedAssetBundle?
    var exportErrorMessage: String?
    var isExporting = false
    var isBatchProcessing = false
    var batchProgressText: String?

    // MARK: - Computed State

    var hasSelectedMedia: Bool {
        selectedImage != nil || selectedVideoURL != nil
    }

    var selectedPreviewImage: UIImage? {
        selectedImage ?? selectedVideoThumbnail
    }

    var currentSettings: EditorSettings {
        EditorSettings(
            backgroundType: backgroundType,
            selectedGradient: selectedGradient,
            scale: scale,
            aspectRatio: aspectRatio,
            exportQuality: exportQuality,
            rotationDegrees: rotationDegrees,
            livePhotoKeyFramePosition: livePhotoKeyFramePosition
        )
    }

    var selectedBatchPreset: BatchPreset? {
        guard let selectedBatchPresetID else { return nil }
        return savedBatches.first { $0.id == selectedBatchPresetID }
    }

    // MARK: - Init

    init() {
        preferences = Self.loadCodable(
            AppPreferences.self,
            key: StorageKeys.preferences,
            fallback: AppPreferences()
        )
        savedBatches = Self.loadCodable(
            [BatchPreset].self,
            key: StorageKeys.batchPresets,
            fallback: []
        )
    }

    // MARK: - Load Media

    func loadSelectedItem() async {
        guard let item = selectedItem else { return }
        defer { selectedItem = nil }

        do {
            try await load(item: item)
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    private func load(item: PhotosPickerItem) async throws {
        exportedBundle = nil
        exportErrorMessage = nil
        resetLivePhotoState()

        if isVideoItem(item),
           let pickedMovie = try await item.loadTransferable(type: PickedMovie.self) {
            selectedMediaKind = .video
            selectedVideoURL = pickedMovie.url
            selectedVideoThumbnail = try await Self.videoThumbnail(from: pickedMovie.url)
            selectedImage = nil
            originalImageData = nil
            metadataEntries = []
            generateBlurPreview(from: selectedVideoThumbnail)
            return
        }

        guard let data = try await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else {
            throw ExportError.mediaLoadingFailed
        }

        selectedMediaKind = .image
        selectedImage = uiImage
        selectedVideoURL = nil
        selectedVideoThumbnail = nil
        originalImageData = data
        metadataEntries = ImageMetadataReader.entries(from: data)
        generateBlurPreview(from: uiImage)

        if let itemIdentifier = item.itemIdentifier {
            await prepareLivePhotoFrames(assetIdentifier: itemIdentifier)
        }
    }

    // MARK: - Presets

    func apply(settings: EditorSettings) {
        backgroundType = settings.backgroundType
        selectedGradient = settings.selectedGradient
        scale = settings.scale
        aspectRatio = settings.aspectRatio
        exportQuality = settings.exportQuality
        rotationDegrees = settings.rotationDegrees
        livePhotoKeyFramePosition = settings.livePhotoKeyFramePosition
    }

    func saveCurrentPreset(named name: String? = nil) {
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let presetName = (trimmedName?.isEmpty == false)
            ? trimmedName!
            : "Batch Edit \(savedBatches.count + 1)"

        savedBatches.insert(
            BatchPreset(name: presetName, settings: currentSettings),
            at: 0
        )
    }

    func updatePreset(id: UUID, with settings: EditorSettings? = nil) {
        guard let index = savedBatches.firstIndex(where: { $0.id == id }) else { return }
        savedBatches[index].settings = settings ?? currentSettings
        savedBatches[index].updatedAt = Date()
    }

    func renamePreset(id: UUID, name: String) {
        guard let index = savedBatches.firstIndex(where: { $0.id == id }) else { return }
        savedBatches[index].name = name
        savedBatches[index].updatedAt = Date()
    }

    func deletePresets(at offsets: IndexSet) {
        savedBatches.remove(atOffsets: offsets)
    }

    func deletePreset(id: UUID) {
        savedBatches.removeAll { $0.id == id }
        if selectedBatchPresetID == id {
            selectedBatchPresetID = nil
        }
    }

    // MARK: - Export

    func exportCurrentMedia() async {
        guard hasSelectedMedia, !isExporting else { return }

        isExporting = true
        exportErrorMessage = nil
        defer { isExporting = false }

        do {
            let fileURL = try await export(settings: currentSettings)
            exportedBundle = ExportedAssetBundle(urls: [fileURL])
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    private func export(settings: EditorSettings) async throws -> URL {
        if let image = selectedImage {
            let metadataEntries = metadataEntries
            let keptMetadataGroups = preferences.keptMetadataGroups

            return try await Task.detached(priority: .userInitiated) {
                try SquareFitImageRenderer.renderJPEGFile(
                    image: image,
                    settings: settings,
                    metadataEntries: metadataEntries,
                    keptMetadataGroups: keptMetadataGroups
                )
            }.value
        }

        if let selectedVideoURL {
            let previewImage = selectedVideoThumbnail

            return try await SquareFitVideoRenderer.renderVideoFile(
                videoURL: selectedVideoURL,
                previewImage: previewImage,
                settings: settings
            )
        }

        throw ExportError.noMediaSelected
    }

    func processBatch() async {
        guard !batchItems.isEmpty, !isBatchProcessing else { return }

        isBatchProcessing = true
        exportErrorMessage = nil
        batchProgressText = "Preparing batch..."
        defer { isBatchProcessing = false }

        let settings = selectedBatchPreset?.settings ?? currentSettings
        let items = batchItems
        var outputURLs: [URL] = []

        for (index, item) in items.enumerated() {
            batchProgressText = "Processing \(index + 1) of \(items.count)"

            do {
                if isVideoItem(item),
                   let pickedMovie = try await item.loadTransferable(type: PickedMovie.self) {
                    let thumbnail = try? await Self.videoThumbnail(from: pickedMovie.url)
                    let url = try await SquareFitVideoRenderer.renderVideoFile(
                        videoURL: pickedMovie.url,
                        previewImage: thumbnail,
                        settings: settings
                    )
                    outputURLs.append(url)
                    continue
                }

                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    continue
                }

                let metadataEntries = ImageMetadataReader.entries(from: data)
                let keptMetadataGroups = preferences.keptMetadataGroups

                let url = try await Task.detached(priority: .userInitiated) {
                    try SquareFitImageRenderer.renderJPEGFile(
                        image: image,
                        settings: settings,
                        metadataEntries: metadataEntries,
                        keptMetadataGroups: keptMetadataGroups
                    )
                }.value
                outputURLs.append(url)
            } catch {
                exportErrorMessage = "Batch item \(index + 1) failed: \(error.localizedDescription)"
            }
        }

        batchProgressText = outputURLs.isEmpty
            ? "No files were exported."
            : "Finished \(outputURLs.count) file\(outputURLs.count == 1 ? "" : "s")."

        if !outputURLs.isEmpty {
            exportedBundle = ExportedAssetBundle(urls: outputURLs)
        }
    }

    // MARK: - Rotation

    func rotateClockwise() {
        rotationDegrees = normalizedRotation(rotationDegrees + 90)
    }

    func rotateCounterClockwise() {
        rotationDegrees = normalizedRotation(rotationDegrees - 90)
    }

    // MARK: - Live Photo

    func applyLivePhotoKeyFrame() async {
        guard let livePhotoVideoURL else { return }

        do {
            let frame = try await Self.videoThumbnail(
                from: livePhotoVideoURL,
                at: livePhotoKeyFramePosition
            )
            selectedImage = frame
            generateBlurPreview(from: frame)
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    private func prepareLivePhotoFrames(assetIdentifier: String) async {
        isLoadingLivePhotoFrames = true
        defer { isLoadingLivePhotoFrames = false }

        do {
            guard let videoURL = try await livePhotoVideoURL(for: assetIdentifier) else {
                resetLivePhotoState(keepingImage: true)
                return
            }

            isLivePhoto = true
            livePhotoVideoURL = videoURL
            livePhotoPreviewFrames = try await Self.videoThumbnails(from: videoURL, count: 7)
        } catch {
            resetLivePhotoState(keepingImage: true)
        }
    }

    private func resetLivePhotoState(keepingImage: Bool = false) {
        isLivePhoto = false
        livePhotoVideoURL = nil
        livePhotoPreviewFrames = []
        livePhotoKeyFramePosition = 0
        isLoadingLivePhotoFrames = false

        if !keepingImage {
            selectedImage = nil
        }
    }

    private func livePhotoVideoURL(for assetIdentifier: String) async throws -> URL? {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: [assetIdentifier], options: nil)
        guard let asset = result.firstObject,
              asset.mediaSubtypes.contains(.photoLive) else {
            return nil
        }

        let resources = PHAssetResource.assetResources(for: asset)
        guard let videoResource = resources.first(where: { $0.type == .pairedVideo }) else {
            return nil
        }

        return try await withCheckedThrowingContinuation { continuation in
            var videoData = Data()
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = true

            PHAssetResourceManager.default().requestData(
                for: videoResource,
                options: options,
                dataReceivedHandler: { data in
                    videoData.append(data)
                },
                completionHandler: { error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }

                    do {
                        let url = FileManager.default.temporaryDirectory
                            .appendingPathComponent("SquareFit-LivePhoto-\(UUID().uuidString)")
                            .appendingPathExtension("mov")
                        try videoData.write(to: url, options: [.atomic])
                        continuation.resume(returning: url)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            )
        }
    }

    // MARK: - Reset

    func reset() {
        selectedItem = nil
        batchItems = []
        selectedMediaKind = nil
        selectedImage = nil
        selectedVideoURL = nil
        selectedVideoThumbnail = nil
        originalImageData = nil
        blurredPreview = nil
        metadataEntries = []
        resetLivePhotoState()
        backgroundType = .white
        selectedGradient = .sunset
        scale = 0.85
        aspectRatio = .square
        exportQuality = .instagram
        rotationDegrees = 0
        exportedBundle = nil
        exportErrorMessage = nil
        batchProgressText = nil
    }

    // MARK: - Private

    private func isVideoItem(_ item: PhotosPickerItem) -> Bool {
        item.supportedContentTypes.contains { type in
            type.conforms(to: .movie) || type.conforms(to: .video)
        }
    }

    private func generateBlurPreview(from image: UIImage?) {
        guard let image, let ciImage = CIImage(image: image) else {
            blurredPreview = nil
            return
        }

        let filter = CIFilter.gaussianBlur()
        filter.inputImage = ciImage
        filter.radius = 40

        guard let output = filter.outputImage else { return }
        let context = CIContext()
        guard let cgImage = context.createCGImage(output, from: ciImage.extent) else { return }
        blurredPreview = UIImage(cgImage: cgImage)
    }

    private func normalizedRotation(_ degrees: Double) -> Double {
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        return normalized < 0 ? normalized + 360 : normalized
    }

    private func persistPreferences() {
        Self.storeCodable(preferences, key: StorageKeys.preferences)
    }

    private func persistSavedBatches() {
        Self.storeCodable(savedBatches, key: StorageKeys.batchPresets)
    }

    private static func loadCodable<T: Decodable>(
        _ type: T.Type,
        key: String,
        fallback: T
    ) -> T {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }

        return value
    }

    private static func storeCodable<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    private static func videoThumbnail(
        from url: URL,
        at progress: Double = 0.05
    ) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) { () async throws -> UIImage in
            let asset = AVAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true

            let duration = try await asset.load(.duration)
            let durationSeconds = max(CMTimeGetSeconds(duration), 0.1)
            let clampedProgress = min(max(progress, 0), 1)
            let time = CMTime(
                seconds: durationSeconds * clampedProgress,
                preferredTimescale: 600
            )

            let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
            return UIImage(cgImage: cgImage)
        }.value
    }

    private static func videoThumbnails(from url: URL, count: Int) async throws -> [UIImage] {
        try await Task.detached(priority: .userInitiated) { () async throws -> [UIImage] in
            let asset = AVAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 160, height: 160)

            let duration = try await asset.load(.duration)
            let durationSeconds = max(CMTimeGetSeconds(duration), 0.1)
            let frameCount = max(1, count)

            return try (0..<frameCount).map { index in
                let progress = frameCount == 1
                    ? 0
                    : Double(index) / Double(frameCount - 1)
                let time = CMTime(
                    seconds: durationSeconds * progress,
                    preferredTimescale: 600
                )
                let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
                return UIImage(cgImage: cgImage)
            }
        }.value
    }
}

private enum StorageKeys {
    static let preferences = "SquareFit.AppPreferences"
    static let batchPresets = "SquareFit.BatchPresets"
}

enum ImageMetadataReader {
    static func entries(from data: Data) -> [MetadataEntry] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return []
        }

        var entries: [MetadataEntry] = []
        flatten(properties, path: nil, into: &entries)

        return entries
            .filter { !$0.value.isEmpty }
            .sorted {
                if $0.group.label == $1.group.label {
                    return $0.label < $1.label
                }
                return $0.group.label < $1.group.label
            }
    }

    private static func flatten(
        _ value: Any,
        path: String?,
        into entries: inout [MetadataEntry]
    ) {
        if let dictionary = value as? [String: Any] {
            for key in dictionary.keys.sorted() {
                let nextPath = [path, key].compactMap { $0 }.joined(separator: ".")
                flatten(dictionary[key] as Any, path: nextPath, into: &entries)
            }
            return
        }

        if let dictionary = value as? NSDictionary {
            let swiftDictionary = dictionary as? [String: Any] ?? [:]
            flatten(swiftDictionary, path: path, into: &entries)
            return
        }

        guard let path else { return }

        entries.append(
            MetadataEntry(
                path: path,
                label: label(for: path),
                value: readableValue(value),
                group: MetadataKeepGroup.group(for: path)
            )
        )
    }

    private static func label(for path: String) -> String {
        let rawLabel = path
            .replacingOccurrences(of: "{Exif}.", with: "")
            .replacingOccurrences(of: "{TIFF}.", with: "")
            .replacingOccurrences(of: "{GPS}.", with: "")
            .replacingOccurrences(of: "{IPTC}.", with: "")
            .replacingOccurrences(of: "{JFIF}.", with: "")
            .replacingOccurrences(of: "_", with: " ")

        return rawLabel
            .split(separator: ".")
            .last
            .map(String.init) ?? path
    }

    private static func readableValue(_ value: Any) -> String {
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            guard let child = mirror.children.first else { return "" }
            return readableValue(child.value)
        }

        if let number = value as? NSNumber {
            return number.stringValue
        }

        if let array = value as? [Any] {
            return array.map { readableValue($0) }.joined(separator: ", ")
        }

        return String(describing: value)
    }
}
