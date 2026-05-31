import SwiftUI
import UIKit

// MARK: - Background Type

enum BackgroundType: String, CaseIterable, Identifiable, Codable {
    case white, black, blur, gradient, custom

    var id: String { rawValue }

    var label: String {
        switch self {
        case .white, .black, .blur, .gradient:
            return rawValue.capitalized
        case .custom:
            return "Custom"
        }
    }

    var icon: String {
        switch self {
        case .white: return "circle"
        case .black: return "circle.fill"
        case .blur: return "drop.fill"
        case .gradient: return "paintpalette.fill"
        case .custom: return "eyedropper"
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

    var title: String {
        switch self {
        case .square: return "Square Post"
        case .portrait: return "Tall Feed Post"
        case .classicPortrait: return "Portrait"
        case .classicLandscape: return "Landscape"
        case .landscape: return "Wide Post"
        case .story: return "Story / Reel"
        case .tall: return "Tall Canvas"
        }
    }

    var description: String {
        switch self {
        case .square: return "Instagram square post"
        case .portrait: return "Instagram tallest feed photo"
        case .classicPortrait: return "Classic 3:4 portrait"
        case .classicLandscape: return "Classic 4:3 landscape"
        case .landscape: return "Instagram wide landscape post"
        case .story: return "Instagram Story and Reels"
        case .tall: return "Extra-tall vertical canvas"
        }
    }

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

// MARK: - Output Mode

enum ExportMode: String, CaseIterable, Identifiable, Codable {
    case framed
    case original

    var id: String { rawValue }

    var label: String {
        switch self {
        case .framed: return "Add Border"
        case .original: return "Original Frame"
        }
    }

    var detail: String {
        switch self {
        case .framed:
            return "Use padding, background, ratio, and rotate controls."
        case .original:
            return "Export the photo or video without adding padding."
        }
    }

    var icon: String {
        switch self {
        case .framed: return "square.dashed.inset.filled"
        case .original: return "photo"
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

    func exportSize(
        for image: UIImage,
        aspectRatio: AspectRatio,
        outputMode: ExportMode = .framed
    ) -> CGSize {
        if outputMode == .original {
            return sourceFrameExportSize(for: image)
        }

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

    func resolutionText(
        for image: UIImage?,
        aspectRatio: AspectRatio,
        outputMode: ExportMode = .framed
    ) -> String {
        guard let image else { return detail }
        let size = exportSize(
            for: image,
            aspectRatio: aspectRatio,
            outputMode: outputMode
        )
        return "\(Int(size.width)) x \(Int(size.height)) px"
    }

    private func sourceFrameExportSize(for image: UIImage) -> CGSize {
        let sourceSize = image.pixelDimensions
        guard sourceSize.width > 0, sourceSize.height > 0 else {
            return CGSize(width: 1080, height: 1080)
        }

        switch self {
        case .instagram:
            return sourceSize.scaledToFit(maxLongEdge: 1080).roundedToPixels
        case .high:
            return sourceSize.scaledToFit(maxLongEdge: 2160).roundedToPixels
        case .original:
            return sourceSize.roundedToPixels
        }
    }
}

// MARK: - Saved Edits

struct EditorSettings: Codable, Equatable {
    var outputMode: ExportMode = .framed
    var backgroundType: BackgroundType = .white
    var selectedGradient: GradientPreset = .sunset
    var customBackgroundHex: String = "F2F2F7"
    var scale: CGFloat = 0.85
    var aspectRatio: AspectRatio = .square
    var exportQuality: ExportQuality = .original
    var rotationDegrees: Double = 0
    var livePhotoKeyFramePosition: Double = 0
    var hdrBoost: Double = 0

    init(
        outputMode: ExportMode = .framed,
        backgroundType: BackgroundType = .white,
        selectedGradient: GradientPreset = .sunset,
        customBackgroundHex: String = "F2F2F7",
        scale: CGFloat = 0.85,
        aspectRatio: AspectRatio = .square,
        exportQuality: ExportQuality = .original,
        rotationDegrees: Double = 0,
        livePhotoKeyFramePosition: Double = 0,
        hdrBoost: Double = 0
    ) {
        self.outputMode = outputMode
        self.backgroundType = backgroundType
        self.selectedGradient = selectedGradient
        self.customBackgroundHex = customBackgroundHex
        self.scale = scale
        self.aspectRatio = aspectRatio
        self.exportQuality = exportQuality
        self.rotationDegrees = rotationDegrees
        self.livePhotoKeyFramePosition = livePhotoKeyFramePosition
        self.hdrBoost = hdrBoost
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        outputMode = try container.decodeIfPresent(ExportMode.self, forKey: .outputMode) ?? .framed
        backgroundType = try container.decodeIfPresent(BackgroundType.self, forKey: .backgroundType) ?? .white
        selectedGradient = try container.decodeIfPresent(GradientPreset.self, forKey: .selectedGradient) ?? .sunset
        customBackgroundHex = try container.decodeIfPresent(String.self, forKey: .customBackgroundHex) ?? "F2F2F7"
        scale = try container.decodeIfPresent(CGFloat.self, forKey: .scale) ?? 0.85
        aspectRatio = try container.decodeIfPresent(AspectRatio.self, forKey: .aspectRatio) ?? .square
        exportQuality = try container.decodeIfPresent(ExportQuality.self, forKey: .exportQuality) ?? .original
        rotationDegrees = try container.decodeIfPresent(Double.self, forKey: .rotationDegrees) ?? 0
        livePhotoKeyFramePosition = try container.decodeIfPresent(Double.self, forKey: .livePhotoKeyFramePosition) ?? 0
        hdrBoost = try container.decodeIfPresent(Double.self, forKey: .hdrBoost) ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case outputMode
        case backgroundType
        case selectedGradient
        case customBackgroundHex
        case scale
        case aspectRatio
        case exportQuality
        case rotationDegrees
        case livePhotoKeyFramePosition
        case hdrBoost
    }

    var summaryItems: [String] {
        var items = [
            "Output: \(outputMode.label)",
            "Quality: \(exportQuality.label)"
        ]

        if outputMode == .framed {
            let backgroundName = switch backgroundType {
            case .gradient:
                selectedGradient.label
            case .custom:
                "Custom Color"
            case .white, .black, .blur:
                backgroundType.label
            }

            items.insert(
                "Background: \(backgroundName)",
                at: 1
            )
            items.insert("Scale: \(Int(scale * 100))%", at: 2)
            items.insert("Ratio: \(aspectRatio.rawValue)", at: 3)
            items.insert("Rotate: \(Int(rotationDegrees)) deg", at: 4)
        }

        if abs(hdrBoost) >= 0.01 {
            items.append("HDR: \(hdrBoost > 0 ? "+" : "")\(String(format: "%.1f", hdrBoost)) EV")
        }

        return items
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

enum EditableMediaKind: String, Codable {
    case image
    case video
}

// MARK: - App Settings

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

        if lowercasedPath.contains("{gps}") ||
            lowercasedPath.contains("iso6709") ||
            lowercasedPath.contains("location") {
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
            lowercasedPath.contains("hdr") ||
            lowercasedPath.contains("dynamicrange") ||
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
    var metadataIdentifier: String?
}

extension MetadataEntry {
    var displayPriority: Int {
        let lowercasedPath = path.lowercased()

        if group == .gps { return 0 }
        if lowercasedPath.contains("datetimeoriginal") { return 1 }
        if lowercasedPath.contains("datetimedigitized") { return 2 }
        if lowercasedPath.contains("datetime") || lowercasedPath.contains("creationdate") { return 3 }
        if group == .camera { return 4 }
        if group == .lens { return 5 }
        if group == .software { return 6 }
        if group == .exposure { return 7 }
        if group == .dimensions { return 8 }
        if group == .colorProfile { return 9 }
        return 20
    }

    var isPrivacySensitive: Bool {
        let lowercasedPath = path.lowercased()

        return group == .gps ||
            group == .captureDate ||
            group == .camera ||
            group == .lens ||
            group == .software ||
            lowercasedPath.contains("serial") ||
            lowercasedPath.contains("owner") ||
            lowercasedPath.contains("artist") ||
            lowercasedPath.contains("copyright") ||
            lowercasedPath.contains("location")
    }

    var isDateTimeField: Bool {
        let lowercasedPath = path.lowercased()
        return lowercasedPath.contains("datetime") ||
            lowercasedPath.contains("datecreated") ||
            lowercasedPath.contains("creationdate") ||
            lowercasedPath.contains("contentcreationdate")
    }

    var isLocationField: Bool {
        group == .gps || path.localizedCaseInsensitiveContains("location")
    }

    var fieldDescription: String? {
        let lowercasedPath = path.lowercased()

        if lowercasedPath.contains("datetimeoriginal") {
            return "When the photo was originally captured by the camera."
        }

        if lowercasedPath.contains("datetimedigitized") {
            return "When the image became a digital file. This can differ from capture time for scanned or imported media."
        }

        if lowercasedPath.contains("datetime") || lowercasedPath.contains("creationdate") {
            return "A timestamp that can reveal when the media was captured, edited, or imported."
        }

        if lowercasedPath.contains("latitude") || lowercasedPath.contains("longitude") {
            return "GPS coordinates can reveal the exact place where the media was captured."
        }

        if lowercasedPath.contains("altitude") {
            return "GPS altitude records approximate elevation at the capture location."
        }

        if lowercasedPath.contains("make") || lowercasedPath.contains("model") {
            return "Camera or device model information can identify the hardware used."
        }

        if lowercasedPath.contains("lens") {
            return "Lens metadata describes the lens model or optical settings used for capture."
        }

        if lowercasedPath.contains("software") || lowercasedPath.contains("hostcomputer") {
            return "Software tags can reveal the app, OS, or computer that last processed the media."
        }

        if lowercasedPath.contains("orientation") {
            return "Orientation tells apps how to rotate the stored pixels for display."
        }

        if lowercasedPath.contains("icc") || lowercasedPath.contains("profile") ||
            lowercasedPath.contains("color") {
            return "Color profile data helps preserve color and brightness appearance across displays."
        }

        if lowercasedPath.contains("brightness") || lowercasedPath.contains("hdr") ||
            lowercasedPath.contains("dynamicrange") {
            return "Brightness and dynamic range tags help describe highlight detail and HDR-related capture behavior."
        }

        return nil
    }

    func matches(_ searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }

        return label.localizedCaseInsensitiveContains(query) ||
            path.localizedCaseInsensitiveContains(query) ||
            value.localizedCaseInsensitiveContains(query) ||
            group.label.localizedCaseInsensitiveContains(query) ||
            (fieldDescription?.localizedCaseInsensitiveContains(query) ?? false)
    }
}

struct AppPreferences: Codable, Equatable {
    var showGridOverlay = false
    var showInfoButton = true
    var enableLivePhotoKeyFramePicker = true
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

    func scaledToFit(maxLongEdge: CGFloat) -> CGSize {
        let longEdge = max(width, height)
        guard longEdge > maxLongEdge, longEdge > 0 else { return self }
        let scale = maxLongEdge / longEdge
        return scaled(by: scale)
    }
}

// MARK: - Color Hex Extension

extension Color {
    init(hex: String) {
        let hex = hex.normalizedHexColor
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

extension UIColor {
    convenience init(hex: String) {
        let hex = hex.normalizedHexColor
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)

        let r, g, b, a: CGFloat
        switch hex.count {
        case 3:
            r = CGFloat((int >> 8) * 17) / 255
            g = CGFloat((int >> 4 & 0xF) * 17) / 255
            b = CGFloat((int & 0xF) * 17) / 255
            a = 1
        case 8:
            a = CGFloat(int >> 24) / 255
            r = CGFloat(int >> 16 & 0xFF) / 255
            g = CGFloat(int >> 8 & 0xFF) / 255
            b = CGFloat(int & 0xFF) / 255
        default:
            r = CGFloat(int >> 16 & 0xFF) / 255
            g = CGFloat(int >> 8 & 0xFF) / 255
            b = CGFloat(int & 0xFF) / 255
            a = 1
        }

        self.init(red: r, green: g, blue: b, alpha: a)
    }

    var hexString: String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0

        let color = cgColor.converted(
            to: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            intent: .defaultIntent,
            options: nil
        ).map(UIColor.init(cgColor:)) ?? self

        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        return String(
            format: "%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
    }
}

private extension String {
    var normalizedHexColor: String {
        let hex = trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        return hex.isEmpty ? "000000" : hex
    }
}
