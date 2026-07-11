// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
@testable import SquareFit

@MainActor
final class EditorViewModelMediaTests: XCTestCase {
    override func setUp() {
        super.setUp()
        clearPersistedEditorState()
    }

    override func tearDown() {
        clearPersistedEditorState()
        super.tearDown()
    }

    func testImageExportPublishesBundleForFakePicture() async throws {
        let viewModel = EditorViewModel()
        let image = MediaFixtureFactory.makeImage(width: 160, height: 90, color: .systemPurple)
        let imageData = try XCTUnwrap(image.jpegData(compressionQuality: 0.95))

        viewModel.selectedMediaKind = .image
        viewModel.selectedImage = image
        viewModel.originalImageData = imageData
        viewModel.outputMode = .framed
        viewModel.aspectRatio = .portrait
        viewModel.exportQuality = .instagram

        await viewModel.exportCurrentMedia()

        let exportedURL = try XCTUnwrap(viewModel.exportedBundle?.urls.first)
        addTeardownBlock { try? FileManager.default.removeItem(at: exportedURL) }

        XCTAssertNil(viewModel.exportErrorMessage)
        XCTAssertFalse(viewModel.isExporting)
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportedURL.path))
        XCTAssertEqual(exportedURL.pathExtension, "jpg")
        XCTAssertTrue(viewModel.estimatedExportSizeText.hasPrefix("About "))
    }

    func testResetRestoresOriginalFakePictureAndMetadata() throws {
        let viewModel = EditorViewModel()
        let originalImage = MediaFixtureFactory.makeImage(width: 80, height: 50, color: .systemBlue)
        let editedImage = MediaFixtureFactory.makeImage(width: 120, height: 90, color: .systemRed)
        let metadata = [
            MetadataEntry(path: "{TIFF}.Make", label: "Make", value: "FixtureCam", group: .camera)
        ]

        viewModel.selectedMediaKind = .image
        viewModel.selectedImage = editedImage
        viewModel.originalImageData = try XCTUnwrap(originalImage.jpegData(compressionQuality: 0.95))
        viewModel.originalMetadataEntries = metadata
        viewModel.metadataEntries = []
        viewModel.scale = 0.25
        viewModel.rotationDegrees = 90

        viewModel.reset()

        XCTAssertEqual(viewModel.selectedImage?.pixelDimensions, CGSize(width: 80, height: 50))
        XCTAssertEqual(viewModel.metadataEntries, metadata)
        XCTAssertEqual(viewModel.scale, 0.85, accuracy: 0.0001)
        XCTAssertEqual(viewModel.rotationDegrees, 0)
        XCTAssertNil(viewModel.exportErrorMessage)
    }

    func testVideoFrameRefreshAndStillFrameExportUseFakeVideo() async throws {
        let sourceURL = try await MediaFixtureFactory.makeVideo()
        addTeardownBlock { try? FileManager.default.removeItem(at: sourceURL) }

        let viewModel = EditorViewModel()
        viewModel.selectedMediaKind = .video
        viewModel.selectedVideoURL = sourceURL
        viewModel.selectedVideoThumbnail = MediaFixtureFactory.makeImage(width: 10, height: 10, color: .black)
        viewModel.selectedVideoDuration = 1
        viewModel.videoFramePosition = 0.75
        viewModel.outputMode = .framed
        viewModel.aspectRatio = .square
        viewModel.exportQuality = .original

        await viewModel.refreshVideoFramePreview()
        XCTAssertNil(viewModel.exportErrorMessage)
        XCTAssertFalse(viewModel.isLoadingVideoFrame)
        XCTAssertGreaterThan(viewModel.selectedVideoThumbnail?.pixelDimensions.width ?? 0, 10)

        await viewModel.exportCurrentStillFrame()
        let exportedURL = try XCTUnwrap(viewModel.exportedBundle?.urls.first)
        addTeardownBlock { try? FileManager.default.removeItem(at: exportedURL) }

        XCTAssertNil(viewModel.exportErrorMessage)
        XCTAssertFalse(viewModel.isExporting)
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportedURL.path))
        XCTAssertEqual(exportedURL.pathExtension, "jpg")
    }

    private func clearPersistedEditorState() {
        UserDefaults.standard.removeObject(forKey: "SquareFit.AppPreferences")
        UserDefaults.standard.removeObject(forKey: "SquareFit.BatchPresets")
        UserDefaults.standard.removeObject(forKey: "SquareFit.RestorableEditorSession")
    }
}
