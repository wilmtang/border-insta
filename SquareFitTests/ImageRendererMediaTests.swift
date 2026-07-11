// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import ImageIO
import XCTest
@testable import SquareFit

final class ImageRendererMediaTests: XCTestCase {
    func testJPEGExportStripsFakePictureMetadataByDefault() throws {
        let image = MediaFixtureFactory.makeImage(width: 320, height: 180, color: .systemTeal)
        let url = try SquareFitImageRenderer.renderJPEGFile(
            image: image,
            settings: EditorSettings(
                outputMode: .framed,
                backgroundType: .white,
                scale: 0.8,
                aspectRatio: .square,
                exportQuality: .instagram
            ),
            metadataEntries: fakeMetadataEntries,
            keptMetadataGroups: []
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        let properties = try exportedImageProperties(at: url)

        XCTAssertEqual(properties[kCGImagePropertyPixelWidth as String] as? Int, 1080)
        XCTAssertEqual(properties[kCGImagePropertyPixelHeight as String] as? Int, 1080)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary as String])
        XCTAssertNil((properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any])?[kCGImagePropertyTIFFMake as String])
    }

    func testJPEGExportKeepsSelectedFakePictureMetadataAndNormalizesDimensions() throws {
        let image = MediaFixtureFactory.makeImage(width: 320, height: 180, color: .systemIndigo)
        let url = try SquareFitImageRenderer.renderJPEGFile(
            image: image,
            settings: EditorSettings(
                outputMode: .framed,
                backgroundType: .custom,
                customBackgroundHex: "112233",
                scale: 0.75,
                aspectRatio: .square,
                exportQuality: .instagram
            ),
            metadataEntries: fakeMetadataEntries,
            keptMetadataGroups: [.camera, .dimensions]
        )
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        let properties = try exportedImageProperties(at: url)
        let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]

        XCTAssertEqual(tiff?[kCGImagePropertyTIFFMake as String] as? String, "FixtureCam")
        XCTAssertEqual(exif?[kCGImagePropertyExifPixelXDimension as String] as? Int, 1080)
        XCTAssertEqual(exif?[kCGImagePropertyExifPixelYDimension as String] as? Int, 1080)
        XCTAssertEqual(properties[kCGImagePropertyOrientation as String] as? Int, 1)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary as String])
    }

    private var fakeMetadataEntries: [MetadataEntry] {
        [
            MetadataEntry(
                path: "{GPS}.Latitude",
                label: "Latitude",
                value: "37.3317",
                group: .gps
            ),
            MetadataEntry(
                path: "{GPS}.Longitude",
                label: "Longitude",
                value: "-122.0307",
                group: .gps
            ),
            MetadataEntry(
                path: "{TIFF}.Make",
                label: "Make",
                value: "FixtureCam",
                group: .camera
            ),
            MetadataEntry(
                path: "{Exif}.PixelXDimension",
                label: "Pixel X Dimension",
                value: "9999",
                group: .dimensions
            ),
            MetadataEntry(
                path: "{Exif}.PixelYDimension",
                label: "Pixel Y Dimension",
                value: "9999",
                group: .dimensions
            ),
            MetadataEntry(
                path: "Orientation",
                label: "Orientation",
                value: "6",
                group: .dimensions
            )
        ]
    }

    private func exportedImageProperties(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        )
    }
}
