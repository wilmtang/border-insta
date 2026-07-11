// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
@testable import SquareFit

/// Covers `MetadataKeepGroup.group(for:)` — the classifier that decides which
/// privacy group a metadata path belongs to, and therefore what gets kept or
/// stripped on export. (Audit B08; supports A01/B01/B02.)
final class MetadataClassificationTests: XCTestCase {

    func testGPSPaths() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{GPS}.Latitude"), .gps)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{GPS}.Longitude"), .gps)
        XCTAssertEqual(
            MetadataKeepGroup.group(for: "Video.com.apple.quicktime.location.ISO6709"),
            .gps
        )
    }

    func testCaptureDatePaths() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.DateTimeOriginal"), .captureDate)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.OffsetTimeOriginal"), .captureDate)
    }

    func testCameraIdentityPaths() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{TIFF}.Make"), .camera)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{TIFF}.Model"), .camera)
    }

    func testLensExposureDimensionPaths() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.LensModel"), .lens)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.FocalLength"), .lens)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.ExposureTime"), .exposure)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.FNumber"), .exposure)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.PixelXDimension"), .dimensions)
        XCTAssertEqual(MetadataKeepGroup.group(for: "Orientation"), .dimensions)
    }

    func testColorSoftwareAndOther() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.ColorSpace"), .colorProfile)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{TIFF}.Software"), .software)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.SomethingUnknown"), .other)
    }

    /// Apple maker-note fields are opaque/vendor-specific and must land in
    /// `.other` rather than being mistaken for camera identity.
    func testAppleMakerNoteIsOther() {
        XCTAssertEqual(MetadataKeepGroup.group(for: "{MakerApple}.1"), .other)
        XCTAssertEqual(MetadataKeepGroup.group(for: "{Exif}.MakerNote"), .other)
    }
}
