import SwiftUI
import UIKit

// MARK: - Background Type

enum BackgroundType: String, CaseIterable, Identifiable, Codable {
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

enum GradientPreset: String, CaseIterable, Identifiable, Codable {
    case sunset, ocean, lavender, peach, forest, midnight

    var id: String { rawValue }

    var label: String {
        rawValue.capitalized
    }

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

enum AspectRatio: String, CaseIterable, Identifiable, Codable {
    case square = "1:1"
    case portrait = "4:5"
    case classicPortrait = "3:4"
    case classicLandscape = "4:3"
    case landscape = "16:9"
    case story = "9:16"
    case tall = "6:16"

    var id: String { rawValue }

    var value: CGFloat {
        switch self {
        case .square:           return 1.0
        case .portrait:         return 4.0 / 5.0
        case .classicPortrait:  return 3.0 / 4.0
        case .classicLandscape: return 4.0 / 3.0
        case .landscape:        return 16.0 / 9.0
        case .story:            return 9.0 / 16.0
        case .tall:             return 6.0 / 16.0
        }
    }

    var exportSize: CGSize {
        instagramExportSize
    }

    var instagramExportSize: CGSize {
        switch self {
        case .square:           return CGSize(width: 1080, height: 1080)
        case .portrait:         return CGSize(width: 1080, height: 1350)
        case .classicPortrait:  return CGSize(width: 1080, height: 1440)
        case .classicLandscape: return CGSize(width: 1080, height: 810)
        case .landscape:        return CGSize(width: 1080, height: 608)
        case .story:            return CGSize(width: 1080, height: 1920)
        case .tall:             return CGSize(width: 1080, height: 2880)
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

enum ExportQuality: String, CaseIterable, Identifiable, Codable {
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

// MARK: - Saved Edits

struct EditorSettings: Codable, Equatable {
    var backgroundType: BackgroundType = .white
    var selectedGradient: GradientPreset = .sunset
    var scale: CGFloat = 0.85
    var aspectRatio: AspectRatio = .square
    var exportQuality: ExportQuality = .instagram
    var rotationDegrees: Double = 0
    var livePhotoKeyFramePosition: Double = 0

    var summaryItems: [String] {
        [
            "Background: \(backgroundType == .gradient ? selectedGradient.label : backgroundType.label)",
            "Scale: \(Int(scale * 100))%",
            "Ratio: \(aspectRatio.rawValue)",
            "Rotate: \(Int(rotationDegrees)) deg",
            "Quality: \(exportQuality.label)"
        ]
    }
}

struct BatchPreset: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var settings: EditorSettings

    var subtitle: String {
        settings.summaryItems.joined(separator: " · ")
    }
}

struct ExportedAssetBundle: Identifiable, Equatable {
    let id = UUID()
    let urls: [URL]
}

enum EditableMediaKind: String {
    case image
    case video
}

// MARK: - App Settings

enum AppTextSize: String, CaseIterable, Identifiable, Codable {
    case system
    case large
    case extraLarge
    case accessibility

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        case .accessibility: return "Accessibility"
        }
    }

    var dynamicTypeSize: DynamicTypeSize? {
        switch self {
        case .system: return nil
        case .large: return .large
        case .extraLarge: return .xxLarge
        case .accessibility: return .accessibility2
        }
    }
}

enum MetadataKeepGroup: String, CaseIterable, Identifiable, Codable {
    case captureDate
    case camera
    case lens
    case exposure
    case gps
    case dimensions
    case colorProfile
    case software
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .captureDate: return "Capture Date"
        case .camera: return "Camera Make & Model"
        case .lens: return "Lens"
        case .exposure: return "Exposure"
        case .gps: return "Location GPS"
        case .dimensions: return "Dimensions"
        case .colorProfile: return "Color Profile"
        case .software: return "Software"
        case .other: return "Other EXIF"
        }
    }

    var detail: String {
        switch self {
        case .captureDate: return "Original date and time fields"
        case .camera: return "Manufacturer, model, and device fields"
        case .lens: return "Lens model and focal length details"
        case .exposure: return "ISO, aperture, shutter, and flash"
        case .gps: return "Latitude, longitude, altitude, and direction"
        case .dimensions: return "Pixel size and orientation metadata"
        case .colorProfile: return "Color model and profile information"
        case .software: return "Creator app and software tags"
        case .other: return "Any remaining metadata entries"
        }
    }

    static func group(for path: String) -> MetadataKeepGroup {
        let lowercasedPath = path.lowercased()

        if lowercasedPath.contains("{gps}") {
            return .gps
        }

        if lowercasedPath.contains("datetime") ||
            lowercasedPath.contains("date") ||
            lowercasedPath.contains("offsettime") {
            return .captureDate
        }

        if lowercasedPath.contains("make") ||
            lowercasedPath.contains("model") ||
            lowercasedPath.contains("camera") {
            return .camera
        }

        if lowercasedPath.contains("lens") ||
            lowercasedPath.contains("focallength") {
            return .lens
        }

        if lowercasedPath.contains("exposure") ||
            lowercasedPath.contains("fnumber") ||
            lowercasedPath.contains("ispeed") ||
            lowercasedPath.contains("iso") ||
            lowercasedPath.contains("flash") ||
            lowercasedPath.contains("brightness") ||
            lowercasedPath.contains("metering") ||
            lowercasedPath.contains("aperture") ||
            lowercasedPath.contains("shutter") {
            return .exposure
        }

        if lowercasedPath.contains("pixel") ||
            lowercasedPath.contains("orientation") ||
            lowercasedPath.contains("width") ||
            lowercasedPath.contains("height") {
            return .dimensions
        }

        if lowercasedPath.contains("color") ||
            lowercasedPath.contains("profile") {
            return .colorProfile
        }

        if lowercasedPath.contains("software") ||
            lowercasedPath.contains("hostcomputer") {
            return .software
        }

        return .other
    }
}

struct MetadataEntry: Identifiable, Codable, Equatable {
    var id: String { path }
    var path: String
    var label: String
    var value: String
    var group: MetadataKeepGroup
    var isRemoved: Bool = false
}

struct AppPreferences: Codable, Equatable {
    var showGridOverlay = false
    var showInfoButton = true
    var enableLivePhotoKeyFramePicker = false
    var textSize: AppTextSize = .system
    var keptMetadataGroups: Set<MetadataKeepGroup> = []
}

// MARK: - Image Metrics

extension UIImage {
    var pixelDimensions: CGSize {
        CGSize(width: size.width * scale, height: size.height * scale).roundedToPixels
    }
}

extension CGSize {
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
