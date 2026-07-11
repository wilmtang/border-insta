// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import AVFoundation
import XCTest
@testable import SquareFit

final class VideoRendererMediaTests: XCTestCase {
    func testPassthroughVideoExportUsesMovAndRespectsMetadataKeepPreferences() async throws {
        let sourceURL = try await MediaFixtureFactory.makeVideo(
            metadata: [MediaFixtureFactory.quickTimeLocationMetadata()]
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: sourceURL) }

        let sourceEntries = await VideoMetadataReader.entries(from: sourceURL)
        XCTAssertTrue(sourceEntries.contains { $0.path.localizedCaseInsensitiveContains("location") })

        let strippedURL = try await SquareFitVideoRenderer.renderVideoFile(
            videoURL: sourceURL,
            previewImage: nil,
            settings: EditorSettings(outputMode: .original, exportQuality: .original),
            metadataEntries: sourceEntries,
            keptMetadataGroups: []
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: strippedURL) }

        let keptURL = try await SquareFitVideoRenderer.renderVideoFile(
            videoURL: sourceURL,
            previewImage: nil,
            settings: EditorSettings(outputMode: .original, exportQuality: .original),
            metadataEntries: sourceEntries,
            keptMetadataGroups: [.gps]
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: keptURL) }

        let strippedHasLocationMetadata = await hasLocationMetadata(at: strippedURL)
        let keptHasLocationMetadata = await hasLocationMetadata(at: keptURL)

        XCTAssertEqual(strippedURL.pathExtension, "mov")
        XCTAssertEqual(keptURL.pathExtension, "mov")
        XCTAssertFalse(strippedHasLocationMetadata)
        XCTAssertTrue(keptHasLocationMetadata)
    }

    func testFramedVideoExportCreatesSquareMp4FromFakeVideo() async throws {
        let sourceURL = try await MediaFixtureFactory.makeVideo()
        let previewImage = MediaFixtureFactory.makeImage(width: 64, height: 48, color: .systemOrange)
        addTeardownBlock { try? FileManager.default.removeItem(at: sourceURL) }

        let outputURL = try await SquareFitVideoRenderer.renderVideoFile(
            videoURL: sourceURL,
            previewImage: previewImage,
            settings: EditorSettings(
                outputMode: .framed,
                backgroundType: .black,
                scale: 0.7,
                aspectRatio: .square,
                exportQuality: .original
            )
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: outputURL) }

        let asset = AVURLAsset(url: outputURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let naturalSize = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let orientedSize = naturalSize.applying(transform)

        let durationSeconds = CMTimeGetSeconds(try await asset.load(.duration))

        XCTAssertEqual(outputURL.pathExtension, "mp4")
        XCTAssertEqual(abs(orientedSize.width), 64, accuracy: 1)
        XCTAssertEqual(abs(orientedSize.height), 64, accuracy: 1)
        XCTAssertGreaterThan(durationSeconds, 0)
    }

    private func hasLocationMetadata(at url: URL) async -> Bool {
        let entries = await VideoMetadataReader.entries(from: url)
        return entries.contains { $0.path.localizedCaseInsensitiveContains("location") }
    }
}
