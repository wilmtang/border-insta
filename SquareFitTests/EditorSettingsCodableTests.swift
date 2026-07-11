// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
@testable import SquareFit

/// Covers `EditorSettings` Codable defaulting — important because presets and
/// the restorable session are persisted as JSON and must tolerate older or
/// partial payloads. (Audit B08.)
final class EditorSettingsCodableTests: XCTestCase {

    func testDecodingEmptyObjectYieldsDefaults() throws {
        let data = Data("{}".utf8)
        let settings = try JSONDecoder().decode(EditorSettings.self, from: data)

        XCTAssertEqual(settings.outputMode, .framed)
        XCTAssertEqual(settings.backgroundType, .white)
        XCTAssertEqual(settings.selectedGradient, .sunset)
        XCTAssertEqual(settings.customBackgroundHex, "F2F2F7")
        XCTAssertEqual(settings.scale, 0.85, accuracy: 0.0001)
        XCTAssertEqual(settings.aspectRatio, .square)
        XCTAssertEqual(settings.exportQuality, .original)
        XCTAssertEqual(settings.rotationDegrees, 0)
        XCTAssertEqual(settings.hdrBoost, 0)
    }

    func testRoundTripPreservesValues() throws {
        let original = EditorSettings(
            outputMode: .original,
            backgroundType: .gradient,
            selectedGradient: .ocean,
            customBackgroundHex: "112233",
            scale: 0.5,
            aspectRatio: .story,
            exportQuality: .high,
            rotationDegrees: 90,
            livePhotoKeyFramePosition: 0.4,
            hdrBoost: 0.5
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(EditorSettings.self, from: data)
        XCTAssertEqual(original, decoded)
    }

    func testPartialPayloadDefaultsMissingKeys() throws {
        let data = Data(#"{"scale":0.5,"aspectRatio":"9:16"}"#.utf8)
        let settings = try JSONDecoder().decode(EditorSettings.self, from: data)

        XCTAssertEqual(settings.scale, 0.5, accuracy: 0.0001)
        XCTAssertEqual(settings.aspectRatio, .story)
        XCTAssertEqual(settings.exportQuality, .original)  // defaulted
        XCTAssertEqual(settings.outputMode, .framed)       // defaulted
    }
}
