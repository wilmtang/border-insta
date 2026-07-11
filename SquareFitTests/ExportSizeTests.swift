// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
import UIKit
@testable import SquareFit

/// Covers export-size math in `ExportQuality` / `AspectRatio` / `CGSize`, the
/// logic most prone to silent regression in the renderer paths. (Audit B08.)
final class ExportSizeTests: XCTestCase {

    private func makeImage(width: Int, height: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(
            size: CGSize(width: width, height: height),
            format: format
        )
        return renderer.image { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func testInstagramFramedUsesAspectRatioSize() {
        let image = makeImage(width: 4000, height: 4000)
        let size = ExportQuality.instagram.exportSize(
            for: image,
            aspectRatio: .square,
            outputMode: .framed
        )
        XCTAssertEqual(size, CGSize(width: 1080, height: 1080))
    }

    func testHighFramedScalesUpToTwoX() {
        let image = makeImage(width: 4000, height: 4000)
        let size = ExportQuality.high.exportSize(
            for: image,
            aspectRatio: .square,
            outputMode: .framed
        )
        XCTAssertEqual(size, CGSize(width: 2160, height: 2160))
    }

    func testOriginalModeOriginalQualityIsSourcePixels() {
        let image = makeImage(width: 1000, height: 500)
        let size = ExportQuality.original.exportSize(
            for: image,
            aspectRatio: .square,
            outputMode: .original
        )
        XCTAssertEqual(size, CGSize(width: 1000, height: 500))
    }

    func testOriginalModeHighClampsLongEdge() {
        let image = makeImage(width: 4000, height: 2000)
        let size = ExportQuality.high.exportSize(
            for: image,
            aspectRatio: .square,
            outputMode: .original
        )
        XCTAssertEqual(size, CGSize(width: 2160, height: 1080))
    }

    func testScaledToFitNoUpscale() {
        let small = CGSize(width: 200, height: 100)
        XCTAssertEqual(small.scaledToFit(maxLongEdge: 1080), small)
    }

    func testRoundedToPixelsClampsToAtLeastOne() {
        let tiny = CGSize(width: 0.2, height: 0.2)
        XCTAssertEqual(tiny.roundedToPixels, CGSize(width: 1, height: 1))
    }

    func testInstagramExportSizesAreKnownConstants() {
        XCTAssertEqual(AspectRatio.story.instagramExportSize, CGSize(width: 1080, height: 1920))
        XCTAssertEqual(AspectRatio.portrait.instagramExportSize, CGSize(width: 1080, height: 1350))
    }
}
