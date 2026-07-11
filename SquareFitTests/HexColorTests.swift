// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import XCTest
import UIKit
@testable import SquareFit

/// Covers the hex color round-trip and the B07 RRGGBBAA fix. (Audit B08.)
final class HexColorTests: XCTestCase {

    func testSixCharRoundTrip() {
        XCTAssertEqual(UIColor(hex: "FF0000").hexString, "FF0000")
        XCTAssertEqual(UIColor(hex: "00FF00").hexString, "00FF00")
        XCTAssertEqual(UIColor(hex: "F2F2F7").hexString, "F2F2F7")
    }

    func testThreeCharExpands() {
        XCTAssertEqual(UIColor(hex: "F00").hexString, "FF0000")
        XCTAssertEqual(UIColor(hex: "0F0").hexString, "00FF00")
    }

    func testEightCharParsedAsRRGGBBAA() {
        // 11=R, 22=G, 33=B, 44=A
        let color = UIColor(hex: "11223344")
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(r, CGFloat(0x11) / 255, accuracy: 0.001)
        XCTAssertEqual(g, CGFloat(0x22) / 255, accuracy: 0.001)
        XCTAssertEqual(b, CGFloat(0x33) / 255, accuracy: 0.001)
        XCTAssertEqual(a, CGFloat(0x44) / 255, accuracy: 0.001)
    }

    func testInvalidHexFallsBackToBlack() {
        // Non-hex input is sanitized; empty -> "000000".
        XCTAssertEqual(UIColor(hex: "").hexString, "000000")
    }
}
