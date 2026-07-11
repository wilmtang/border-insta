// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
@testable import SquareFit

/// Covers `MetadataEntry` computed properties used for ordering, privacy
/// highlighting, and search. (Audit B08.)
final class MetadataEntryTests: XCTestCase {

    private func entry(
        path: String,
        value: String = "x",
        group: MetadataKeepGroup
    ) -> MetadataEntry {
        MetadataEntry(path: path, label: path, value: value, group: group)
    }

    func testGPSHasHighestDisplayPriority() {
        let gps = entry(path: "{GPS}.Latitude", group: .gps)
        let exposure = entry(path: "{Exif}.ExposureTime", group: .exposure)
        XCTAssertLessThan(gps.displayPriority, exposure.displayPriority)
    }

    func testPrivacySensitiveGroups() {
        XCTAssertTrue(entry(path: "{GPS}.Latitude", group: .gps).isPrivacySensitive)
        XCTAssertTrue(entry(path: "{TIFF}.Make", group: .camera).isPrivacySensitive)
        XCTAssertFalse(entry(path: "{Exif}.ColorSpace", group: .colorProfile).isPrivacySensitive)
    }

    func testDateTimeAndLocationFlags() {
        XCTAssertTrue(entry(path: "{Exif}.DateTimeOriginal", group: .captureDate).isDateTimeField)
        XCTAssertTrue(entry(path: "Video.com.apple.quicktime.location.ISO6709", group: .gps).isLocationField)
        XCTAssertFalse(entry(path: "{Exif}.FNumber", group: .exposure).isDateTimeField)
    }

    func testMatchesSearch() {
        let lens = entry(path: "{Exif}.LensModel", value: "50mm", group: .lens)
        XCTAssertTrue(lens.matches("lens"))
        XCTAssertTrue(lens.matches("50mm"))
        XCTAssertTrue(lens.matches(""))          // empty query matches everything
        XCTAssertFalse(lens.matches("gps"))
    }
}
