import SwiftUI
import UIKit

// MARK: - Background Type

enum BackgroundType: String, CaseIterable, Identifiable {
    case white, black, blur, gradient

    var id: String { rawValue }

    var label: String {
        rawValue.capitalized
    }

    var icon: String {
        switch self {
        case .white: return "circle"
        case .black: return "circle.fill"
        case .blur: return "drop.fill"
        case .gradient: return "paintpalette.fill"
        }
    }
}

// MARK: - Gradient Presets

enum GradientPreset: String, CaseIterable, Identifiable {
    case sunset, ocean, lavender, peach, forest, midnight

    var id: String { rawValue }

    var colors: [Color] {
        switch self {
        case .sunset:   return [Color(hex: "FF6B6B"), Color(hex: "FFA500")]
        case .ocean:    return [Color(hex: "667EEA"), Color(hex: "764BA2")]
        case .lavender: return [Color(hex: "A855F7"), Color(hex: "EC4899")]
        case .peach:    return [Color(hex: "FFB88C"), Color(hex: "DE6262")]
        case .forest:   return [Color(hex: "134E5E"), Color(hex: "71B280")]
        case .midnight: return [Color(hex: "0F2027"), Color(hex: "2C5364")]
        }
    }

    var uiColors: [UIColor] {
        colors.map { UIColor($0) }
    }
}

// MARK: - Aspect Ratio

enum AspectRatio: String, CaseIterable, Identifiable {
    case square = "1:1"
    case portrait = "4:5"
    case landscape = "16:9"

    var id: String { rawValue }

    var value: CGFloat {
        switch self {
        case .square:    return 1.0
        case .portrait:  return 4.0 / 5.0
        case .landscape: return 16.0 / 9.0
        }
    }

    var exportSize: CGSize {
        instagramExportSize
    }

    var instagramExportSize: CGSize {
        switch self {
        case .square:    return CGSize(width: 1080, height: 1080)
        case .portrait:  return CGSize(width: 1080, height: 1350)
        case .landscape: return CGSize(width: 1080, height: 608)
        }
    }

    func sourcePreservingExportSize(for image: UIImage) -> CGSize {
        let sourceSize = image.pixelDimensions
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return instagramExportSize
        }

        let sourceRatio = sourceSize.width / sourceSize.height
        let targetRatio = value

        if sourceRatio > targetRatio {
            return CGSize(
                width: sourceSize.width,
                height: sourceSize.width / targetRatio
            ).roundedToPixels
        } else {
            return CGSize(
                width: sourceSize.height * targetRatio,
                height: sourceSize.height
            ).roundedToPixels
        }
    }
}

// MARK: - Export Quality

enum ExportQuality: String, CaseIterable, Identifiable {
    case instagram
    case high
    case original

    var id: String { rawValue }

    var label: String {
        switch self {
        case .instagram: return "Instagram"
        case .high: return "High"
        case .original: return "Original"
        }
    }

    var detail: String {
        switch self {
        case .instagram:
            return "Feed-ready size"
        case .high:
            return "Up to 2x"
        case .original:
            return "Source pixels"
        }
    }

    var jpegCompressionQuality: CGFloat {
        switch self {
        case .instagram: return 0.9
        case .high: return 0.96
        case .original: return 1.0
        }
    }

    func exportSize(for image: UIImage, aspectRatio: AspectRatio) -> CGSize {
        let baseSize = aspectRatio.instagramExportSize
        let sourcePreservingSize = aspectRatio.sourcePreservingExportSize(for: image)

        switch self {
        case .instagram:
            return baseSize
        case .high:
            let multiplier = min(
                2,
                max(
                    1,
                    min(
                        sourcePreservingSize.width / baseSize.width,
                        sourcePreservingSize.height / baseSize.height
                    )
                )
            )
            return baseSize.scaled(by: multiplier).roundedToPixels
        case .original:
            return sourcePreservingSize
        }
    }

    func resolutionText(for image: UIImage?, aspectRatio: AspectRatio) -> String {
        guard let image else { return detail }
        let size = exportSize(for: image, aspectRatio: aspectRatio)
        return "\(Int(size.width)) x \(Int(size.height)) px"
    }
}

// MARK: - Image Metrics

extension UIImage {
    var pixelDimensions: CGSize {
        CGSize(width: size.width * scale, height: size.height * scale).roundedToPixels
    }
}

private extension CGSize {
    var roundedToPixels: CGSize {
        CGSize(width: max(1, width.rounded()), height: max(1, height.rounded()))
    }

    func scaled(by multiplier: CGFloat) -> CGSize {
        CGSize(width: width * multiplier, height: height * multiplier)
    }
}

// MARK: - Color Hex Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
