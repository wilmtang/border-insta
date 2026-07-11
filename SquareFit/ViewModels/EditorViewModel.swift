// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import PhotosUI
import Photos
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreTransferable
import UniformTypeIdentifiers
import AVFoundation
import ImageIO
import CoreLocation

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
    var selectedVideoDuration: Double?
    var originalImageData: Data?
    var originalMetadataEntries: [MetadataEntry] = []
    var blurredPreview: UIImage?
    var metadataEntries: [MetadataEntry] = []

    // MARK: - Video Frame State

    var videoFramePosition = 0.05
    var isLoadingVideoFrame = false
    var videoPreviewFrames: [UIImage] = []

    // MARK: - Live Photo State

    var isLivePhoto = false
    var livePhotoVideoURL: URL?
    var livePhotoDuration: Double?
    var livePhotoPreviewFrames: [UIImage] = []
    var livePhotoKeyFramePosition = 0.0
    var isLoadingLivePhotoFrames = false

    // MARK: - Editor State

    var outputMode: ExportMode = .framed
    var backgroundType: BackgroundType = .white
    var selectedGradient: GradientPreset = .sunset
    var customBackgroundHex: String = "F2F2F7"
    var scale: CGFloat = 0.85
    var aspectRatio: AspectRatio = .square
    var exportQuality: ExportQuality = .original
    var rotationDegrees: Double = 0
    var hdrBoost: Double = 0

    // MARK: - Persistent State

    var preferences: AppPreferences {
        didSet { persistPreferences() }
    }

    var savedBatches: [BatchPreset] {
        didSet { persistSavedBatches() }
    }

    var selectedBatchPresetID: UUID?
    private var didAttemptSessionRestore = false
    private var mediaLoadGeneration = 0
    private var videoFrameRefreshGeneration = 0
    private var livePhotoFrameRefreshGeneration = 0
    private var selectedTemporaryMediaURLs: Set<URL> = []
    private var exportedTemporaryURLs: Set<URL> = []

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

    var hasUnsavedEdits: Bool {
        hasEditedCurrentMedia || !batchItems.isEmpty
    }

    var selectedPreviewImage: UIImage? {
        selectedImage ?? selectedVideoThumbnail
    }

    var previewAspectRatio: CGFloat {
        guard outputMode == .original,
              let image = selectedPreviewImage,
              image.size.height > 0 else {
            return aspectRatio.value
        }

        let sourceRatio = image.size.width / image.size.height
        if Self.isQuarterTurn(rotationDegrees) {
            return max(0.1, 1 / sourceRatio)
        }

        return max(0.1, sourceRatio)
    }

    var videoFrameTimestampText: String {
        guard let selectedVideoDuration else { return "Frame" }
        return Self.formattedTimestamp(seconds: selectedVideoDuration * videoFramePosition)
    }

    var livePhotoFrameTimestampText: String {
        guard let livePhotoDuration else { return "Frame" }
        return Self.formattedTimestamp(seconds: livePhotoDuration * livePhotoKeyFramePosition)
    }

    var customBackgroundColor: Color {
        get { Color(hex: customBackgroundHex) }
        set {
            customBackgroundHex = UIColor(newValue).hexString
        }
    }

    var playablePreviewURL: URL? {
        if selectedMediaKind == .video {
            return selectedVideoURL
        }

        if isLivePhoto {
            return livePhotoVideoURL
        }

        return nil
    }

    var hasEditedCurrentMedia: Bool {
        currentSettings != EditorSettings() ||
            hasMetadataEdits ||
            hasFrameSelectionEdits
    }

    var hasMetadataEdits: Bool {
        metadataEntries != originalMetadataEntries
    }

    var hasFrameSelectionEdits: Bool {
        if selectedMediaKind == .video {
            return abs(videoFramePosition - 0.05) >= 0.001
        }

        if isLivePhoto {
            return abs(livePhotoKeyFramePosition) >= 0.001
        }

        return false
    }

    var estimatedExportSizeText: String {
        guard hasSelectedMedia else { return "Estimate appears after selecting media" }

        if let selectedVideoURL,
           let sourceBytes = try? selectedVideoURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
            guard outputMode == .framed || abs(hdrBoost) >= 0.01,
                  let thumbnail = selectedVideoThumbnail else {
                return "About \(Self.byteCountText(Int64(sourceBytes)))"
            }

            let sourcePixels = max(1, thumbnail.pixelDimensions.width * thumbnail.pixelDimensions.height)
            let targetSize = exportQuality.exportSize(
                for: thumbnail,
                aspectRatio: aspectRatio,
                outputMode: outputMode
            )
            let targetPixels = max(1, targetSize.width * targetSize.height)
            let multiplier = max(0.35, min(2.5, targetPixels / sourcePixels))
            return "About \(Self.byteCountText(Int64(CGFloat(sourceBytes) * multiplier)))"
        }

        if let image = selectedPreviewImage {
            let size = exportQuality.exportSize(
                for: image,
                aspectRatio: aspectRatio,
                outputMode: outputMode
            )
            let pixelCount = max(1, size.width * size.height)
            let bytesPerPixel: CGFloat

            switch exportQuality {
            case .instagram: bytesPerPixel = 0.32
            case .high: bytesPerPixel = 0.48
            case .original: bytesPerPixel = 0.62
            }

            let estimatedBytes = Int64(pixelCount * bytesPerPixel)

            if outputMode == .original,
               exportQuality == .original,
               abs(hdrBoost) < 0.01,
               let originalImageData {
                return "About \(Self.byteCountText(Int64(originalImageData.count)))"
            }

            return "About \(Self.byteCountText(estimatedBytes))"
        }

        return "Estimate unavailable"
    }

    var currentSettings: EditorSettings {
        EditorSettings(
            outputMode: outputMode,
            backgroundType: backgroundType,
            selectedGradient: selectedGradient,
            customBackgroundHex: customBackgroundHex,
            scale: scale,
            aspectRatio: aspectRatio,
            exportQuality: exportQuality,
            rotationDegrees: rotationDegrees,
            livePhotoKeyFramePosition: livePhotoKeyFramePosition,
            hdrBoost: hdrBoost
        )
    }

    var selectedBatchPreset: BatchPreset? {
        guard let selectedBatchPresetID else { return nil }
        return savedBatches.first { $0.id == selectedBatchPresetID }
    }

    // MARK: - Init

    init() {
        Self.cleanupStaleTemporaryFiles()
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

        mediaLoadGeneration += 1
        let generation = mediaLoadGeneration
        defer {
            if isCurrentMediaLoad(generation) {
                selectedItem = nil
            }
        }

        do {
            try await load(item: item, generation: generation)
        } catch is CancellationError {
            return
        } catch {
            guard isCurrentMediaLoad(generation) else { return }
            exportErrorMessage = error.localizedDescription
        }
    }

    private func load(item: PhotosPickerItem, generation: Int) async throws {
        try ensureCurrentMediaLoad(generation)

        exportErrorMessage = nil
        Self.clearRestorableSession()
        clearExportedBundle()
        clearSelectedTemporaryMediaURLs()
        resetLivePhotoState()
        resetVideoFrameState()
        originalMetadataEntries = []

        if isVideoItem(item),
           let pickedMovie = try await item.loadTransferable(type: PickedMovie.self) {
            try ensureCurrentMediaLoad(generation)
            let thumbnail = try await Self.videoThumbnail(from: pickedMovie.url)
            try ensureCurrentMediaLoad(generation)
            let duration = try await Self.videoDuration(from: pickedMovie.url)
            try ensureCurrentMediaLoad(generation)
            let videoMetadataEntries = await VideoMetadataReader.entries(from: pickedMovie.url)
            try ensureCurrentMediaLoad(generation)
            let previewFrames = (try? await Self.videoThumbnails(from: pickedMovie.url, count: 12)) ?? []
            try ensureCurrentMediaLoad(generation)

            selectedMediaKind = .video
            selectedVideoURL = pickedMovie.url
            selectedVideoThumbnail = thumbnail
            selectedVideoDuration = duration
            replaceSelectedTemporaryMediaURLs(with: [pickedMovie.url])
            selectedImage = nil
            originalImageData = nil
            metadataEntries = videoMetadataEntries
            originalMetadataEntries = metadataEntries
            videoPreviewFrames = previewFrames
            generateBlurPreview(from: selectedVideoThumbnail)
            persistRestorableSession()
            return
        }

        guard let data = try await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data) else {
            throw ExportError.mediaLoadingFailed
        }
        try ensureCurrentMediaLoad(generation)

        selectedMediaKind = .image
        selectedImage = uiImage
        selectedVideoURL = nil
        selectedVideoThumbnail = nil
        selectedVideoDuration = nil
        originalImageData = data
        metadataEntries = ImageMetadataReader.entries(from: data)
        originalMetadataEntries = metadataEntries
        generateBlurPreview(from: uiImage)

        if let itemIdentifier = item.itemIdentifier {
            await prepareLivePhotoFrames(
                assetIdentifier: itemIdentifier,
                generation: generation
            )
        }

        try ensureCurrentMediaLoad(generation)
        persistRestorableSession()
    }

    // MARK: - Presets

    func apply(settings: EditorSettings) {
        outputMode = settings.outputMode
        backgroundType = settings.backgroundType
        selectedGradient = settings.selectedGradient
        customBackgroundHex = settings.customBackgroundHex
        scale = settings.scale
        aspectRatio = settings.aspectRatio
        exportQuality = settings.exportQuality
        rotationDegrees = settings.rotationDegrees
        livePhotoKeyFramePosition = settings.livePhotoKeyFramePosition
        hdrBoost = settings.hdrBoost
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
            publishExportedURLs([fileURL])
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
            let keptMetadataGroups = preferences.keptMetadataGroups

            return try await SquareFitVideoRenderer.renderVideoFile(
                videoURL: selectedVideoURL,
                previewImage: previewImage,
                settings: settings,
                metadataEntries: metadataEntries,
                keptMetadataGroups: keptMetadataGroups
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
        let keptMetadataGroups = preferences.keptMetadataGroups
        var outputURLs: [URL] = []
        var failures: [BatchExportFailure] = []

        // Each picked video is imported into its own temporary copy. Unlike the
        // single-item load path, these were never cleaned up and accumulated
        // until the next-launch sweep (audit B04). Track and delete them here.
        // Output files use distinct UUIDs and are retained separately.
        var importedSourceURLs: [URL] = []
        defer { Self.removeTemporaryFiles(Set(importedSourceURLs.compactMap(Self.ownedTemporaryURL))) }

        for (index, item) in items.enumerated() {
            batchProgressText = "Processing \(index + 1) of \(items.count)"

            do {
                if isVideoItem(item),
                   let pickedMovie = try await item.loadTransferable(type: PickedMovie.self) {
                    importedSourceURLs.append(pickedMovie.url)
                    let thumbnail = try? await Self.videoThumbnail(from: pickedMovie.url)
                    let metadataEntries = await VideoMetadataReader.entries(from: pickedMovie.url)
                    let url = try await SquareFitVideoRenderer.renderVideoFile(
                        videoURL: pickedMovie.url,
                        previewImage: thumbnail,
                        settings: settings,
                        metadataEntries: metadataEntries,
                        keptMetadataGroups: keptMetadataGroups
                    )
                    outputURLs.append(url)
                    continue
                }

                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else {
                    failures.append(
                        BatchExportFailure(
                            index: index + 1,
                            reason: "The media could not be loaded."
                        )
                    )
                    continue
                }

                let metadataEntries = ImageMetadataReader.entries(from: data)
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
                failures.append(
                    BatchExportFailure(
                        index: index + 1,
                        reason: error.localizedDescription
                    )
                )
            }
        }

        batchProgressText = Self.batchCompletionText(
            exportedCount: outputURLs.count,
            failures: failures
        )

        if !outputURLs.isEmpty {
            publishExportedURLs(outputURLs)
        } else if !failures.isEmpty {
            exportErrorMessage = "Batch export failed. \(Self.batchFailureSummary(failures))"
        }
    }

    // MARK: - Rotation

    func rotateClockwise() {
        rotationDegrees = normalizedRotation(rotationDegrees + 90)
    }

    func rotateCounterClockwise() {
        rotationDegrees = normalizedRotation(rotationDegrees - 90)
    }

    // MARK: - Video Frames

    func refreshVideoFramePreview() async {
        guard let selectedVideoURL, selectedMediaKind == .video else { return }

        videoFrameRefreshGeneration += 1
        let generation = videoFrameRefreshGeneration
        let refreshURL = selectedVideoURL
        isLoadingVideoFrame = true
        defer {
            if generation == videoFrameRefreshGeneration {
                isLoadingVideoFrame = false
            }
        }

        do {
            let frame = try await Self.videoThumbnail(
                from: selectedVideoURL,
                at: videoFramePosition
            )
            guard generation == videoFrameRefreshGeneration,
                  self.selectedVideoURL == refreshURL else { return }
            selectedVideoThumbnail = frame
            generateBlurPreview(from: frame)
        } catch {
            guard generation == videoFrameRefreshGeneration,
                  self.selectedVideoURL == refreshURL else { return }
            exportErrorMessage = error.localizedDescription
        }
    }

    func exportCurrentVideoFrame() async {
        await exportCurrentStillFrame()
    }

    func exportCurrentStillFrame() async {
        let sourceURL: URL?
        let position: Double

        if selectedMediaKind == .video {
            sourceURL = selectedVideoURL
            position = videoFramePosition
        } else if isLivePhoto {
            sourceURL = livePhotoVideoURL
            position = livePhotoKeyFramePosition
        } else {
            sourceURL = nil
            position = 0
        }

        guard let sourceURL, !isExporting else { return }

        isExporting = true
        exportErrorMessage = nil
        defer { isExporting = false }

        do {
            let frame = try await Self.videoThumbnail(
                from: sourceURL,
                at: position
            )
            let settings = currentSettings

            let fileURL = try await Task.detached(priority: .userInitiated) {
                try SquareFitImageRenderer.renderJPEGFile(
                    image: frame,
                    settings: settings,
                    metadataEntries: [],
                    keptMetadataGroups: []
                )
            }.value

            publishExportedURLs([fileURL])
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }

    private func resetVideoFrameState() {
        invalidateVideoFrameRefreshes()
        selectedVideoDuration = nil
        videoFramePosition = 0.05
        isLoadingVideoFrame = false
        videoPreviewFrames = []
    }

    // MARK: - Metadata Editing

    var metadataLocationCoordinate: CLLocationCoordinate2D? {
        if let iso6709Entry = metadataEntries.first(where: {
            !$0.isRemoved && $0.path.localizedCaseInsensitiveContains("iso6709")
        }),
        let coordinate = Self.coordinate(fromISO6709: iso6709Entry.value) {
            return coordinate
        }

        guard let latitude = metadataCoordinateValue(
            names: ["latitude", "gpslatitude"],
            refNames: ["latituderef", "gpslatituderef"]
        ),
        let longitude = metadataCoordinateValue(
            names: ["longitude", "gpslongitude"],
            refNames: ["longituderef", "gpslongituderef"]
        ) else {
            return nil
        }

        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    func setMetadataLocation(latitude: Double, longitude: Double) {
        // Adding a location is an explicit, deliberate action, but export only
        // writes metadata groups the user opted to keep (default: none). Without
        // this, a location the user just added would be silently dropped on
        // export (audit B03). Keep the GPS group so the choice is honored.
        preferences.keptMetadataGroups.insert(.gps)

        let clampedLatitude = min(90, max(-90, latitude))
        let clampedLongitude = min(180, max(-180, longitude))

        if selectedMediaKind == .video {
            upsertMetadataEntry(
                path: "Video.com.apple.quicktime.location.ISO6709",
                label: "Location ISO6709",
                value: Self.iso6709String(latitude: clampedLatitude, longitude: clampedLongitude),
                group: .gps,
                metadataIdentifier: AVMetadataIdentifier.quickTimeMetadataLocationISO6709.rawValue
            )
            sortMetadataEntries()
            return
        }

        upsertMetadataEntry(
            path: "{GPS}.LatitudeRef",
            label: "Latitude Ref",
            value: clampedLatitude >= 0 ? "N" : "S",
            group: .gps
        )
        upsertMetadataEntry(
            path: "{GPS}.Latitude",
            label: "Latitude",
            value: String(format: "%.6f", abs(clampedLatitude)),
            group: .gps
        )
        upsertMetadataEntry(
            path: "{GPS}.LongitudeRef",
            label: "Longitude Ref",
            value: clampedLongitude >= 0 ? "E" : "W",
            group: .gps
        )
        upsertMetadataEntry(
            path: "{GPS}.Longitude",
            label: "Longitude",
            value: String(format: "%.6f", abs(clampedLongitude)),
            group: .gps
        )
        sortMetadataEntries()
    }

    func removeMetadataLocation() {
        for index in metadataEntries.indices where metadataEntries[index].group == .gps {
            metadataEntries[index].isRemoved = true
        }
    }

    // MARK: - Live Photo

    func applyLivePhotoKeyFrame() async {
        guard let livePhotoVideoURL else { return }

        livePhotoFrameRefreshGeneration += 1
        let generation = livePhotoFrameRefreshGeneration
        let refreshURL = livePhotoVideoURL

        do {
            let frame = try await Self.videoThumbnail(
                from: livePhotoVideoURL,
                at: livePhotoKeyFramePosition
            )
            guard generation == livePhotoFrameRefreshGeneration,
                  self.livePhotoVideoURL == refreshURL else { return }
            selectedImage = frame
            generateBlurPreview(from: frame)
        } catch {
            guard generation == livePhotoFrameRefreshGeneration,
                  self.livePhotoVideoURL == refreshURL else { return }
            exportErrorMessage = error.localizedDescription
        }
    }

    private func prepareLivePhotoFrames(assetIdentifier: String, generation: Int) async {
        isLoadingLivePhotoFrames = true
        defer {
            if isCurrentMediaLoad(generation) {
                isLoadingLivePhotoFrames = false
            }
        }

        do {
            guard let videoURL = try await livePhotoVideoURL(for: assetIdentifier) else {
                guard isCurrentMediaLoad(generation) else { return }
                resetLivePhotoState(keepingImage: true)
                return
            }
            try ensureCurrentMediaLoad(generation)

            let duration = try? await Self.videoDuration(from: videoURL)
            try ensureCurrentMediaLoad(generation)
            let frames = try await Self.videoThumbnails(from: videoURL, count: 7)
            try ensureCurrentMediaLoad(generation)

            isLivePhoto = true
            livePhotoVideoURL = videoURL
            livePhotoDuration = duration
            livePhotoPreviewFrames = frames
            replaceSelectedTemporaryMediaURLs(with: [videoURL])
        } catch {
            guard isCurrentMediaLoad(generation) else { return }
            resetLivePhotoState(keepingImage: true)
        }
    }

    private func resetLivePhotoState(keepingImage: Bool = false) {
        invalidateLivePhotoFrameRefreshes()
        isLivePhoto = false
        livePhotoVideoURL = nil
        livePhotoDuration = nil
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

    // MARK: - Restorable Session

    func restoreRestorableSessionIfNeeded() async {
        guard !didAttemptSessionRestore else { return }
        didAttemptSessionRestore = true

        guard !hasSelectedMedia,
              let session = Self.loadRestorableSession() else {
            return
        }

        // Participate in the media-load generation scheme so a media pick that
        // arrives while restore is awaiting cannot be clobbered by stale restore
        // writes, and vice versa (audit B05).
        mediaLoadGeneration += 1
        let generation = mediaLoadGeneration

        selectedItem = nil
        batchItems = []
        exportedBundle = nil
        exportErrorMessage = nil
        batchProgressText = nil
        metadataEntries = session.metadataEntries
        originalMetadataEntries = session.originalMetadataEntries ?? session.metadataEntries
        apply(settings: session.settings)
        videoFramePosition = session.videoFramePosition
        livePhotoKeyFramePosition = session.livePhotoKeyFramePosition

        switch session.mediaKind {
        case .image:
            guard let imageFilename = session.selectedImageFilename,
                  let imageData = try? Data(contentsOf: Self.restorableSessionFileURL(named: imageFilename)),
                  let image = UIImage(data: imageData) else {
                Self.clearRestorableSession()
                return
            }

            let restoredOriginalImageData = session.originalImageFilename.flatMap {
                try? Data(contentsOf: Self.restorableSessionFileURL(named: $0))
            }

            var restoredLivePhotoURL: URL?
            var restoredLivePhotoDuration: Double?
            var restoredLivePhotoFrames: [UIImage] = []
            if session.isLivePhoto,
               let livePhotoVideoFilename = session.livePhotoVideoFilename {
                let livePhotoURL = Self.restorableSessionFileURL(named: livePhotoVideoFilename)
                if FileManager.default.fileExists(atPath: livePhotoURL.path) {
                    restoredLivePhotoURL = livePhotoURL
                    restoredLivePhotoDuration = try? await Self.videoDuration(from: livePhotoURL)
                    restoredLivePhotoFrames = (try? await Self.videoThumbnails(from: livePhotoURL, count: 7)) ?? []
                }
            }

            // A media pick may have started during the awaits above; only apply
            // restore if this is still the current load (audit B05).
            guard isCurrentMediaLoad(generation) else { return }

            selectedMediaKind = .image
            selectedImage = image
            selectedVideoURL = nil
            selectedVideoThumbnail = nil
            selectedVideoDuration = nil
            originalImageData = restoredOriginalImageData

            if let restoredLivePhotoURL {
                isLivePhoto = true
                livePhotoVideoURL = restoredLivePhotoURL
                livePhotoDuration = restoredLivePhotoDuration
                livePhotoPreviewFrames = restoredLivePhotoFrames
            } else {
                resetLivePhotoState(keepingImage: true)
            }

            generateBlurPreview(from: image)

        case .video:
            guard let videoFilename = session.videoFilename else {
                Self.clearRestorableSession()
                return
            }

            let videoURL = Self.restorableSessionFileURL(named: videoFilename)
            guard FileManager.default.fileExists(atPath: videoURL.path) else {
                Self.clearRestorableSession()
                return
            }

            let restoredDuration: Double?
            if let savedDuration = session.selectedVideoDuration {
                restoredDuration = savedDuration
            } else {
                restoredDuration = try? await Self.videoDuration(from: videoURL)
            }
            let restoredThumbnail = try? await Self.videoThumbnail(from: videoURL, at: videoFramePosition)
            let restoredFrames = (try? await Self.videoThumbnails(from: videoURL, count: 12)) ?? []

            // A media pick may have started during the awaits above; only apply
            // restore if this is still the current load (audit B05).
            guard isCurrentMediaLoad(generation) else { return }

            selectedMediaKind = .video
            selectedImage = nil
            selectedVideoURL = videoURL
            selectedVideoDuration = restoredDuration
            selectedVideoThumbnail = restoredThumbnail
            videoPreviewFrames = restoredFrames
            resetLivePhotoState(keepingImage: true)
            generateBlurPreview(from: selectedVideoThumbnail)
        }
    }

    func persistRestorableSession() {
        guard hasSelectedMedia else {
            Self.clearRestorableSession()
            return
        }

        do {
            let directory = try Self.prepareRestorableSessionDirectory()
            var session = RestorableEditorSession(
                mediaKind: selectedVideoURL == nil ? .image : .video,
                settings: currentSettings,
                metadataEntries: metadataEntries,
                originalMetadataEntries: originalMetadataEntries,
                selectedVideoDuration: selectedVideoDuration,
                videoFramePosition: videoFramePosition,
                isLivePhoto: isLivePhoto,
                livePhotoKeyFramePosition: livePhotoKeyFramePosition
            )

            if let selectedImage,
               let imageData = selectedImage.jpegData(compressionQuality: 0.98) {
                session.selectedImageFilename = RestorableSessionFilenames.selectedImage
                try imageData.write(
                    to: directory.appendingPathComponent(RestorableSessionFilenames.selectedImage),
                    options: [.atomic]
                )
            }

            if let originalImageData {
                session.originalImageFilename = RestorableSessionFilenames.originalImage
                try originalImageData.write(
                    to: directory.appendingPathComponent(RestorableSessionFilenames.originalImage),
                    options: [.atomic]
                )
            }

            if let selectedVideoURL {
                session.videoFilename = try Self.copyRestorableMedia(
                    from: selectedVideoURL,
                    fallbackFilename: RestorableSessionFilenames.video,
                    to: directory
                )
            }

            if let livePhotoVideoURL {
                session.livePhotoVideoFilename = try Self.copyRestorableMedia(
                    from: livePhotoVideoURL,
                    fallbackFilename: RestorableSessionFilenames.livePhotoVideo,
                    to: directory
                )
            }

            Self.storeCodable(session, key: StorageKeys.restorableSession)
        } catch {
            exportErrorMessage = "Could not save the current edit for restore: \(error.localizedDescription)"
        }
    }

    // MARK: - Reset

    func reset() {
        resetEditorSettings()
        metadataEntries = originalMetadataEntries

        if selectedMediaKind == .image,
           let originalImageData,
           let originalImage = UIImage(data: originalImageData) {
            selectedImage = originalImage
            generateBlurPreview(from: originalImage)
        }

        if selectedMediaKind == .video {
            Task { await refreshVideoFramePreview() }
        }

        exportedBundle = nil
        exportErrorMessage = nil
        batchProgressText = nil
        persistRestorableSession()
    }

    func clearSelectedMedia() {
        mediaLoadGeneration += 1
        invalidateFrameRefreshes()
        selectedItem = nil
        batchItems = []
        selectedMediaKind = nil
        selectedImage = nil
        selectedVideoURL = nil
        selectedVideoThumbnail = nil
        selectedVideoDuration = nil
        originalImageData = nil
        originalMetadataEntries = []
        blurredPreview = nil
        metadataEntries = []
        resetLivePhotoState()
        resetVideoFrameState()
        resetEditorSettings()
        exportErrorMessage = nil
        batchProgressText = nil
        clearExportedBundle()
        clearSelectedTemporaryMediaURLs()
        Self.clearRestorableSession()
    }

    func clearExportedBundle() {
        cleanupExportedTemporaryFiles()
        exportedBundle = nil
    }

    private func isCurrentMediaLoad(_ generation: Int) -> Bool {
        generation == mediaLoadGeneration && !Task.isCancelled
    }

    private func ensureCurrentMediaLoad(_ generation: Int) throws {
        guard isCurrentMediaLoad(generation) else {
            throw CancellationError()
        }
    }

    private func invalidateFrameRefreshes() {
        invalidateVideoFrameRefreshes()
        invalidateLivePhotoFrameRefreshes()
    }

    private func invalidateVideoFrameRefreshes() {
        videoFrameRefreshGeneration += 1
    }

    private func invalidateLivePhotoFrameRefreshes() {
        livePhotoFrameRefreshGeneration += 1
    }

    private func publishExportedURLs(_ urls: [URL]) {
        cleanupExportedTemporaryFiles()
        exportedBundle = ExportedAssetBundle(urls: urls)
        exportedTemporaryURLs = Set(urls.compactMap(Self.ownedTemporaryURL))
    }

    private func cleanupExportedTemporaryFiles() {
        Self.removeTemporaryFiles(exportedTemporaryURLs)
        exportedTemporaryURLs = []
    }

    private func replaceSelectedTemporaryMediaURLs(with urls: [URL]) {
        let ownedURLs = Set(urls.compactMap(Self.ownedTemporaryURL))
        Self.removeTemporaryFiles(selectedTemporaryMediaURLs.subtracting(ownedURLs))
        selectedTemporaryMediaURLs = ownedURLs
    }

    private func clearSelectedTemporaryMediaURLs() {
        Self.removeTemporaryFiles(selectedTemporaryMediaURLs)
        selectedTemporaryMediaURLs = []
    }

    private func resetEditorSettings() {
        outputMode = .framed
        backgroundType = .white
        selectedGradient = .sunset
        customBackgroundHex = "F2F2F7"
        scale = 0.85
        aspectRatio = .square
        exportQuality = .original
        rotationDegrees = 0
        hdrBoost = 0
        videoFramePosition = 0.05
        livePhotoKeyFramePosition = 0
    }

    // MARK: - Private

    private static let blurCIContext = CIContext()

    private func isVideoItem(_ item: PhotosPickerItem) -> Bool {
        item.supportedContentTypes.contains { type in
            type.conforms(to: .movie) || type.conforms(to: .video)
        }
    }

    private func generateBlurPreview(from image: UIImage?) {
        guard let image,
              let ciImage = CIImage(image: Self.blurPreviewSource(from: image)) else {
            blurredPreview = nil
            return
        }

        let filter = CIFilter.gaussianBlur()
        filter.inputImage = ciImage
        filter.radius = 40

        guard let output = filter.outputImage else { return }
        guard let cgImage = Self.blurCIContext.createCGImage(output, from: ciImage.extent) else { return }
        blurredPreview = UIImage(cgImage: cgImage)
    }

    private static func blurPreviewSource(from image: UIImage) -> UIImage {
        let maxLongEdge: CGFloat = 900
        let longEdge = max(image.size.width, image.size.height)

        guard longEdge > maxLongEdge, longEdge > 0 else {
            return image
        }

        let scale = maxLongEdge / longEdge
        let targetSize = CGSize(
            width: image.size.width * scale,
            height: image.size.height * scale
        )
        let renderer = UIGraphicsImageRenderer(size: targetSize)

        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    private func normalizedRotation(_ degrees: Double) -> Double {
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        return normalized < 0 ? normalized + 360 : normalized
    }

    private static func isQuarterTurn(_ degrees: Double) -> Bool {
        let rawDegrees = Int(degrees.rounded())
        let normalized = (rawDegrees % 360 + 360) % 360
        return normalized == 90 || normalized == 270
    }

    private func metadataCoordinateValue(names: [String], refNames: [String]) -> Double? {
        guard let valueEntry = metadataEntries.first(where: { entry in
            let normalizedPath = Self.normalizedMetadataPath(entry.path)
            return !entry.isRemoved && names.contains { normalizedPath.hasSuffix($0) }
        }),
        let rawValue = Double(valueEntry.value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }

        let ref = metadataEntries.first { entry in
            let normalizedPath = Self.normalizedMetadataPath(entry.path)
            return !entry.isRemoved && refNames.contains { normalizedPath.hasSuffix($0) }
        }?.value.uppercased()

        if ref == "S" || ref == "W" {
            return -abs(rawValue)
        }

        return rawValue
    }

    private func upsertMetadataEntry(
        path: String,
        label: String,
        value: String,
        group: MetadataKeepGroup,
        metadataIdentifier: String? = nil
    ) {
        if let index = metadataEntries.firstIndex(where: { $0.path == path }) {
            metadataEntries[index].value = value
            metadataEntries[index].isRemoved = false
            if let metadataIdentifier {
                metadataEntries[index].metadataIdentifier = metadataIdentifier
            }
            return
        }

        metadataEntries.append(
            MetadataEntry(
                path: path,
                label: label,
                value: value,
                group: group,
                isRemoved: false,
                metadataIdentifier: metadataIdentifier
            )
        )
    }

    private func sortMetadataEntries() {
        metadataEntries.sort(by: Self.metadataSort)
    }

    private static func metadataSort(_ lhs: MetadataEntry, _ rhs: MetadataEntry) -> Bool {
        if lhs.displayPriority != rhs.displayPriority {
            return lhs.displayPriority < rhs.displayPriority
        }

        if lhs.group.label != rhs.group.label {
            return lhs.group.label < rhs.group.label
        }

        return lhs.label < rhs.label
    }

    private static func normalizedMetadataPath(_ path: String) -> String {
        path
            .replacingOccurrences(of: "{", with: "")
            .replacingOccurrences(of: "}", with: "")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "_", with: "")
            .lowercased()
    }

    private static func coordinate(fromISO6709 value: String) -> CLLocationCoordinate2D? {
        let trimmed = value.trimmingCharacters(in: CharacterSet(charactersIn: "/").union(.whitespacesAndNewlines))
        guard !trimmed.isEmpty else { return nil }

        var components: [Double] = []
        var current = ""

        for character in trimmed {
            if character == "+" || character == "-" {
                if let number = Double(current) {
                    components.append(number)
                }
                current = String(character)
            } else {
                current.append(character)
            }
        }

        if let number = Double(current) {
            components.append(number)
        }

        guard components.count >= 2 else { return nil }
        return CLLocationCoordinate2D(latitude: components[0], longitude: components[1])
    }

    private static func iso6709String(latitude: Double, longitude: Double) -> String {
        String(format: "%+.6f%+.6f/", latitude, longitude)
    }

    private static func byteCountText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(
            fromByteCount: max(0, bytes),
            countStyle: .file
        )
    }

    private static func formattedTimestamp(seconds: Double) -> String {
        let clampedSeconds = max(0, seconds)
        let minutes = Int(clampedSeconds) / 60
        let seconds = Int(clampedSeconds) % 60
        let tenths = Int((clampedSeconds - floor(clampedSeconds)) * 10)
        return String(format: "%d:%02d.%d", minutes, seconds, tenths)
    }

    private static func batchCompletionText(
        exportedCount: Int,
        failures: [BatchExportFailure]
    ) -> String {
        let exportedText = "\(exportedCount) file\(exportedCount == 1 ? "" : "s")"

        if failures.isEmpty {
            return exportedCount == 0
                ? "No files were exported."
                : "Finished \(exportedText)."
        }

        let failedText = "\(failures.count) failed"
        guard exportedCount > 0 else {
            return "No files were exported; \(failedText). \(batchFailureSummary(failures))"
        }

        return "Finished \(exportedText); \(failedText). \(batchFailureSummary(failures))"
    }

    private static func batchFailureSummary(_ failures: [BatchExportFailure]) -> String {
        guard let firstFailure = failures.first else { return "" }

        if failures.count == 1 {
            return "Item \(firstFailure.index): \(firstFailure.reason)"
        }

        return "First failure, item \(firstFailure.index): \(firstFailure.reason)"
    }

    private func persistPreferences() {
        Self.storeCodable(preferences, key: StorageKeys.preferences)
    }

    private func persistSavedBatches() {
        Self.storeCodable(savedBatches, key: StorageKeys.batchPresets)
    }

    private static func loadRestorableSession() -> RestorableEditorSession? {
        loadCodable(
            RestorableEditorSession?.self,
            key: StorageKeys.restorableSession,
            fallback: nil
        )
    }

    private static func clearRestorableSession() {
        UserDefaults.standard.removeObject(forKey: StorageKeys.restorableSession)
        try? FileManager.default.removeItem(at: restorableSessionDirectoryURL)
    }

    private static func prepareRestorableSessionDirectory() throws -> URL {
        let directory = restorableSessionDirectoryURL
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }

    private static func restorableSessionFileURL(named filename: String) -> URL {
        restorableSessionDirectoryURL.appendingPathComponent(filename)
    }

    private static func copyRestorableMedia(
        from sourceURL: URL,
        fallbackFilename: String,
        to directory: URL
    ) throws -> String {
        let extensionName = sourceURL.pathExtension.isEmpty
            ? URL(fileURLWithPath: fallbackFilename).pathExtension
            : sourceURL.pathExtension
        let baseName = URL(fileURLWithPath: fallbackFilename).deletingPathExtension().lastPathComponent
        let filename = "\(baseName).\(extensionName)"
        let destinationURL = directory.appendingPathComponent(filename)

        if sourceURL.standardizedFileURL == destinationURL.standardizedFileURL {
            return filename
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }

        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        return filename
    }

    private static var restorableSessionDirectoryURL: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SquareFit", isDirectory: true)
            .appendingPathComponent("RestorableSession", isDirectory: true)
    }

    private static func ownedTemporaryURL(_ url: URL) -> URL? {
        let standardizedURL = url.standardizedFileURL
        let temporaryDirectoryPath = FileManager.default.temporaryDirectory.standardizedFileURL.path

        guard standardizedURL.path.hasPrefix(temporaryDirectoryPath),
              standardizedURL.lastPathComponent.hasPrefix("SquareFit-") else {
            return nil
        }

        return standardizedURL
    }

    private static func removeTemporaryFiles(_ urls: Set<URL>) {
        for url in urls {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private static func cleanupStaleTemporaryFiles(
        olderThan maxAge: TimeInterval = 24 * 60 * 60
    ) {
        let fileManager = FileManager.default
        let temporaryDirectory = fileManager.temporaryDirectory
        let cutoffDate = Date().addingTimeInterval(-maxAge)

        guard let urls = try? fileManager.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for url in urls {
            guard let ownedURL = ownedTemporaryURL(url),
                  let modificationDate = try? ownedURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  modificationDate < cutoffDate else {
                continue
            }

            try? fileManager.removeItem(at: ownedURL)
        }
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
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)

            let duration = try await asset.load(.duration)
            let durationSeconds = max(CMTimeGetSeconds(duration), 0.1)
            let clampedProgress = min(max(progress, 0), 1)
            let frameSeconds = min(
                durationSeconds * clampedProgress,
                max(0, durationSeconds - 0.001)
            )
            let time = CMTime(
                seconds: frameSeconds,
                preferredTimescale: 600
            )

            let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
            return UIImage(cgImage: cgImage)
        }.value
    }

    private static func videoDuration(from url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        return max(CMTimeGetSeconds(duration), 0.1)
    }

    private static func videoThumbnails(from url: URL, count: Int) async throws -> [UIImage] {
        try await Task.detached(priority: .userInitiated) { () async throws -> [UIImage] in
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 160, height: 160)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.12, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.12, preferredTimescale: 600)

            let duration = try await asset.load(.duration)
            let durationSeconds = max(CMTimeGetSeconds(duration), 0.1)
            let frameCount = max(1, count)

            return try (0..<frameCount).map { index in
                let progress = frameCount == 1
                    ? 0
                    : Double(index) / Double(frameCount - 1)
                let frameSeconds = min(
                    durationSeconds * progress,
                    max(0, durationSeconds - 0.001)
                )
                let time = CMTime(
                    seconds: frameSeconds,
                    preferredTimescale: 600
                )
                let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
                return UIImage(cgImage: cgImage)
            }
        }.value
    }
}

private struct RestorableEditorSession: Codable {
    var mediaKind: EditableMediaKind
    var settings: EditorSettings
    var metadataEntries: [MetadataEntry]
    var originalMetadataEntries: [MetadataEntry]?
    var selectedImageFilename: String?
    var originalImageFilename: String?
    var videoFilename: String?
    var livePhotoVideoFilename: String?
    var selectedVideoDuration: Double?
    var videoFramePosition: Double
    var isLivePhoto: Bool
    var livePhotoKeyFramePosition: Double

    init(
        mediaKind: EditableMediaKind,
        settings: EditorSettings,
        metadataEntries: [MetadataEntry],
        originalMetadataEntries: [MetadataEntry],
        selectedVideoDuration: Double?,
        videoFramePosition: Double,
        isLivePhoto: Bool,
        livePhotoKeyFramePosition: Double
    ) {
        self.mediaKind = mediaKind
        self.settings = settings
        self.metadataEntries = metadataEntries
        self.originalMetadataEntries = originalMetadataEntries
        self.selectedVideoDuration = selectedVideoDuration
        self.videoFramePosition = videoFramePosition
        self.isLivePhoto = isLivePhoto
        self.livePhotoKeyFramePosition = livePhotoKeyFramePosition
    }
}

private struct BatchExportFailure {
    let index: Int
    let reason: String
}

private enum RestorableSessionFilenames {
    static let selectedImage = "selected-image.jpg"
    static let originalImage = "original-image.dat"
    static let video = "selected-video.mov"
    static let livePhotoVideo = "live-photo-video.mov"
}

private enum StorageKeys {
    static let preferences = "SquareFit.AppPreferences"
    static let batchPresets = "SquareFit.BatchPresets"
    static let restorableSession = "SquareFit.RestorableEditorSession"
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
                if $0.displayPriority != $1.displayPriority {
                    return $0.displayPriority < $1.displayPriority
                }

                if $0.group.label != $1.group.label {
                    return $0.group.label < $1.group.label
                }

                return $0.label < $1.label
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

enum VideoMetadataReader {
    static func entries(from url: URL) async -> [MetadataEntry] {
        let asset = AVURLAsset(url: url)

        do {
            let metadata = try await asset.load(.metadata)
            let commonMetadata = try await asset.load(.commonMetadata)
            let allMetadata = metadata + commonMetadata

            let entries = await allMetadata.asyncCompactMap { item -> MetadataEntry? in
                guard let value = try? await readableValue(for: item),
                      !value.isEmpty else {
                    return nil
                }

                let identifier = item.identifier?.rawValue
                let keyText = item.key.map { String(describing: $0) } ?? ""
                let rawKey = item.commonKey?.rawValue ??
                    item.identifier?.rawValue ??
                    keyText
                let label = label(for: rawKey)
                let path = "Video.\(rawKey)"

                return MetadataEntry(
                    path: path,
                    label: label,
                    value: value,
                    group: MetadataKeepGroup.group(for: path),
                    metadataIdentifier: identifier
                )
            }

            var uniqueEntries: [String: MetadataEntry] = [:]
            for entry in entries {
                uniqueEntries[entry.path] = entry
            }

            return uniqueEntries.values.sorted {
                if $0.displayPriority != $1.displayPriority {
                    return $0.displayPriority < $1.displayPriority
                }

                if $0.group.label != $1.group.label {
                    return $0.group.label < $1.group.label
                }

                return $0.label < $1.label
            }
        } catch {
            return []
        }
    }

    private static func readableValue(for item: AVMetadataItem) async throws -> String {
        if let stringValue = try await item.load(.stringValue) {
            return stringValue
        }

        if let numberValue = try await item.load(.numberValue) {
            return numberValue.stringValue
        }

        if let dateValue = try await item.load(.dateValue) {
            return MetadataDateFormatter.string(from: dateValue)
        }

        if let dataValue = try await item.load(.dataValue),
           let string = String(data: dataValue, encoding: .utf8) {
            return string
        }

        return ""
    }

    private static func label(for rawKey: String) -> String {
        rawKey
            .replacingOccurrences(of: "com.apple.quicktime.", with: "")
            .replacingOccurrences(of: "quicktime.", with: "")
            .replacingOccurrences(of: "mdta/", with: "")
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .split(separator: " ")
            .map { word in
                word.prefix(1).uppercased() + word.dropFirst()
            }
            .joined(separator: " ")
    }
}

enum MetadataDateFormatter {
    static func date(from value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)

        for formatter in dateFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        return ISO8601DateFormatter().date(from: trimmed)
    }

    static func string(from date: Date) -> String {
        exifFormatter.string(from: date)
    }

    private static let exifFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter
    }()

    private static let dateFormatters: [DateFormatter] = {
        let formats = [
            "yyyy:MM:dd HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
        ]

        return formats.map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            return formatter
        }
    }()
}

private extension Array {
    func asyncCompactMap<T>(_ transform: (Element) async -> T?) async -> [T] {
        var values: [T] = []
        values.reserveCapacity(count)

        for element in self {
            if let value = await transform(element) {
                values.append(value)
            }
        }

        return values
    }
}
