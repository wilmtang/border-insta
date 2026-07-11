// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import UIKit

struct ControlsView: View {
    @Bindable var viewModel: EditorViewModel
    let presentMetadataEditor: () -> Void
    @State private var selectedGroup: EditControlGroup = .media
    @State private var selectedMediaPanel: MediaEditPanel = .quality
    @State private var selectedBorderPanel: BorderEditPanel = .output
    @State private var resetTarget: EditControlResetTarget?
    @State private var isCustomColorPickerPresented = false
    @State private var customColorPickerDetent: PresentationDetent = .medium

    var body: some View {
        VStack(spacing: 16) {
            groupPicker
            groupHeader
            controlPanelBar
            panelContent
        }
        .padding(16)
        .glassPanel()
        .accessibilityIdentifier("controls.panel")
        .confirmationDialog(
            "Reset \(resetTarget?.label ?? "Edit")?",
            isPresented: Binding {
                resetTarget != nil
            } set: { isPresented in
                if !isPresented {
                    resetTarget = nil
                }
            },
            titleVisibility: .visible
        ) {
            if let resetTarget {
                Button("Reset \(resetTarget.label)", role: .destructive) {
                    reset(resetTarget)
                    self.resetTarget = nil
                }
            }

            Button("Cancel", role: .cancel) {
                resetTarget = nil
            }
        } message: {
            Text("Only this edit group will change.")
        }
        .sheet(isPresented: $isCustomColorPickerPresented) {
            SystemColorPicker(
                title: "Background Color",
                color: Binding {
                    viewModel.customBackgroundColor
                } set: { color in
                    viewModel.customBackgroundColor = color
                    viewModel.backgroundType = .custom
                }
            )
            .presentationDetents([.medium, .large], selection: $customColorPickerDetent)
            .presentationDragIndicator(.visible)
        }
        .onChange(of: viewModel.outputMode) {
            guard availableBorderPanels.contains(selectedBorderPanel) else {
                selectedBorderPanel = .output
                return
            }
        }
        .onChange(of: viewModel.selectedMediaKind) {
            guard availableMediaPanels.contains(selectedMediaPanel) else {
                selectedMediaPanel = .quality
                return
            }
        }
        .onChange(of: viewModel.isLivePhoto) {
            guard availableMediaPanels.contains(selectedMediaPanel) else {
                selectedMediaPanel = .quality
                return
            }
        }
    }

    // MARK: - Sections

    private var availableMediaPanels: [MediaEditPanel] {
        var panels: [MediaEditPanel] = [.quality, .rotate]

        if viewModel.selectedMediaKind == .video || viewModel.isLivePhoto {
            panels.append(.frame)
        }

        panels.append(.hdr)
        return panels
    }

    private var availableBorderPanels: [BorderEditPanel] {
        var panels: [BorderEditPanel] = [.output]

        if viewModel.outputMode == .framed {
            panels += [.background, .fit, .ratio]
        }

        return panels
    }

    private var groupPicker: some View {
        Picker("Edit Group", selection: $selectedGroup) {
            ForEach(EditControlGroup.allCases) { group in
                Text(group.label).tag(group)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("controls.editGroup")
    }

    private var groupHeader: some View {
        Label(selectedGroup.title, systemImage: selectedGroup.icon)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controlPanelBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                switch selectedGroup {
                case .media:
                    ForEach(availableMediaPanels.filter { $0 != .hdr }) { panel in
                        EditControlPanelButton(
                            label: panel.label,
                            icon: panel.icon,
                            isSelected: selectedMediaPanel == panel,
                            showsEditedDot: isEdited(panel),
                            longPressAction: { resetTarget = .media(panel) }
                        ) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                selectedMediaPanel = panel
                            }
                        }
                    }

                    if !viewModel.metadataEntries.isEmpty {
                        EditControlPanelButton(
                            label: "Metadata",
                            icon: "tag",
                            isSelected: false,
                            showsEditedDot: viewModel.hasMetadataEdits,
                            longPressAction: { resetTarget = .metadata },
                            action: presentMetadataEditor
                        )
                    }

                    if availableMediaPanels.contains(.hdr) {
                        EditControlPanelButton(
                            label: MediaEditPanel.hdr.label,
                            icon: MediaEditPanel.hdr.icon,
                            isSelected: selectedMediaPanel == .hdr,
                            showsEditedDot: isEdited(.hdr),
                            longPressAction: { resetTarget = .media(.hdr) }
                        ) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                selectedMediaPanel = .hdr
                            }
                        }
                    }

                case .border:
                    ForEach(availableBorderPanels) { panel in
                        EditControlPanelButton(
                            label: panel.label,
                            icon: panel.icon,
                            isSelected: selectedBorderPanel == panel,
                            showsEditedDot: isEdited(panel),
                            longPressAction: { resetTarget = .border(panel) }
                        ) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                selectedBorderPanel = panel
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private var panelContent: some View {
        switch selectedGroup {
        case .media:
            switch selectedMediaPanel {
            case .quality:
                qualitySection
            case .hdr:
                hdrSection
            case .rotate:
                rotationSection
            case .frame:
                frameSection
            }

        case .border:
            switch selectedBorderPanel {
            case .output:
                outputModeSection
            case .background:
                VStack(spacing: 18) {
                    backgroundTypeSection

                    if viewModel.backgroundType == .gradient {
                        gradientSection
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            case .fit:
                scaleSection
            case .ratio:
                aspectRatioSection
            }
        }
    }

    private var outputModeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Output Mode", selection: $viewModel.outputMode) {
                ForEach(ExportMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("outputModePicker")

            Label(viewModel.outputMode.detail, systemImage: viewModel.outputMode.icon)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var backgroundTypeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Background", systemImage: "paintpalette")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(BackgroundType.allCases.filter { $0 != .custom }) { type in
                        BackgroundButton(
                            type: type,
                            isSelected: viewModel.backgroundType == type,
                            customColor: viewModel.customBackgroundColor
                        ) {
                            withAnimation(.spring(response: 0.3)) {
                                viewModel.backgroundType = type
                            }
                        }
                    }

                    CustomBackgroundColorPicker(
                        color: viewModel.customBackgroundColor,
                        isSelected: viewModel.backgroundType == .custom
                    ) {
                        withAnimation(.spring(response: 0.3)) {
                            viewModel.backgroundType = .custom
                        }
                        customColorPickerDetent = .medium
                        isCustomColorPickerPresented = true
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 6)
            }
            .scrollClipDisabled()
        }
    }

    private var gradientSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Gradient", systemImage: "paintbrush.fill")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(GradientPreset.allCases) { preset in
                        GradientPresetButton(
                            preset: preset,
                            isSelected: viewModel.selectedGradient == preset
                        ) {
                            withAnimation(.spring(response: 0.3)) {
                                viewModel.selectedGradient = preset
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .scrollClipDisabled()
        }
    }

    private var scaleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(viewModel.selectedMediaKind == .video ? "Video Padding" : "Scale", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(Int(viewModel.scale * 100))%")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.blue)
                    .monospacedDigit()
            }

            HStack(spacing: 12) {
                Image(systemName: "photo")
                    .font(.caption)
                    .foregroundStyle(.tertiary)

                Slider(value: $viewModel.scale, in: 0.3...1.0, step: 0.01)
                    .tint(.blue)
                    .accessibilityLabel(viewModel.selectedMediaKind == .video ? "Video padding" : "Image scale")
                    .accessibilityIdentifier("scaleSlider")

                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var rotationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Rotate", systemImage: "rotate.right")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(Int(viewModel.rotationDegrees)) deg")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.blue)
                    .monospacedDigit()
            }

            HStack(spacing: 12) {
                RotationButton(title: "Left", systemImage: "rotate.left") {
                    withAnimation(.spring(response: 0.3)) {
                        viewModel.rotateCounterClockwise()
                    }
                }
                .accessibilityIdentifier("rotation.left")

                RotationButton(title: "Right", systemImage: "rotate.right") {
                    withAnimation(.spring(response: 0.3)) {
                        viewModel.rotateClockwise()
                    }
                }
                .accessibilityIdentifier("rotation.right")
            }
        }
    }

    private var aspectRatioSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Aspect Ratio", systemImage: "aspectratio")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(AspectRatio.popularOrder) { ratio in
                        AspectRatioButton(
                            ratio: ratio,
                            isSelected: viewModel.aspectRatio == ratio
                        ) {
                            withAnimation(.spring(response: 0.3)) {
                                viewModel.aspectRatio = ratio
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    private var qualitySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Quality", systemImage: "slider.horizontal.3")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text(viewModel.exportQuality.resolutionText(
                    for: viewModel.selectedPreviewImage,
                    aspectRatio: viewModel.aspectRatio,
                    outputMode: viewModel.outputMode
                ))
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.blue)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            }

            Picker("Export Quality", selection: $viewModel.exportQuality) {
                ForEach(ExportQuality.allCases) { quality in
                    Text(quality.label).tag(quality)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("exportQualityPicker")

            HStack {
                Text(viewModel.exportQuality.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Label(viewModel.estimatedExportSizeText, systemImage: "externaldrive")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hdrSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("HDR / Brightness", systemImage: "sun.max")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(viewModel.hdrBoost > 0 ? "+" : "")\(String(format: "%.1f", viewModel.hdrBoost)) EV")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.blue)
                    .monospacedDigit()
            }

            Slider(value: $viewModel.hdrBoost, in: -1.0...1.0, step: 0.1)
                .tint(.orange)
                .accessibilityLabel("HDR brightness adjustment")
                .accessibilityIdentifier("hdrSlider")

            Text("Original Frame preserves source video dynamic range when no visual adjustment is applied.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var frameSection: some View {
        if viewModel.selectedMediaKind == .video {
            VideoFrameSelector(viewModel: viewModel)
        } else if viewModel.isLivePhoto {
            LivePhotoKeyFrameSelector(viewModel: viewModel)
        }
    }

    private func isEdited(_ panel: MediaEditPanel) -> Bool {
        switch panel {
        case .quality:
            return viewModel.exportQuality != .original
        case .hdr:
            return abs(viewModel.hdrBoost) >= 0.01
        case .rotate:
            return abs(viewModel.rotationDegrees) >= 0.01
        case .frame:
            return viewModel.hasFrameSelectionEdits
        }
    }

    private func isEdited(_ panel: BorderEditPanel) -> Bool {
        switch panel {
        case .output:
            return viewModel.outputMode != .framed
        case .background:
            return viewModel.backgroundType != .white ||
                (viewModel.backgroundType == .gradient && viewModel.selectedGradient != .sunset) ||
                (viewModel.backgroundType == .custom && viewModel.customBackgroundHex != "F2F2F7")
        case .fit:
            return abs(viewModel.scale - 0.85) >= 0.001
        case .ratio:
            return viewModel.aspectRatio != .square
        }
    }

    private func reset(_ panel: MediaEditPanel) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            switch panel {
            case .quality:
                viewModel.exportQuality = .original
            case .hdr:
                viewModel.hdrBoost = 0
            case .rotate:
                viewModel.rotationDegrees = 0
            case .frame:
                resetFrameSelection()
            }
        }
    }

    private func reset(_ panel: BorderEditPanel) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            switch panel {
            case .output:
                viewModel.outputMode = .framed
            case .background:
                viewModel.backgroundType = .white
                viewModel.selectedGradient = .sunset
                viewModel.customBackgroundHex = "F2F2F7"
            case .fit:
                viewModel.scale = 0.85
            case .ratio:
                viewModel.aspectRatio = .square
            }
        }
    }

    private func resetMetadataEdits() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            viewModel.metadataEntries = viewModel.originalMetadataEntries
        }
    }

    private func resetFrameSelection() {
        if viewModel.selectedMediaKind == .video {
            viewModel.videoFramePosition = 0.05
            Task { await viewModel.refreshVideoFramePreview() }
        } else if viewModel.isLivePhoto {
            viewModel.livePhotoKeyFramePosition = 0
            Task { await viewModel.applyLivePhotoKeyFrame() }
        }
    }

    private func reset(_ target: EditControlResetTarget) {
        switch target {
        case .media(let panel):
            reset(panel)
        case .border(let panel):
            reset(panel)
        case .metadata:
            resetMetadataEdits()
        }
    }
}

private enum EditControlGroup: String, CaseIterable, Identifiable {
    case media
    case border

    var id: String { rawValue }

    var label: String {
        switch self {
        case .media: return "Media"
        case .border: return "Border"
        }
    }

    var title: String {
        switch self {
        case .media: return "Media Edits"
        case .border: return "Border Edits"
        }
    }

    var icon: String {
        switch self {
        case .media: return "photo"
        case .border: return "square.dashed.inset.filled"
        }
    }
}

private enum MediaEditPanel: String, CaseIterable, Identifiable {
    case quality
    case hdr
    case rotate
    case frame

    var id: String { rawValue }

    var label: String {
        switch self {
        case .quality: return "Quality"
        case .hdr: return "HDR"
        case .rotate: return "Rotate"
        case .frame: return "Frame"
        }
    }

    var icon: String {
        switch self {
        case .quality: return "slider.horizontal.3"
        case .hdr: return "sun.max"
        case .rotate: return "rotate.right"
        case .frame: return "film"
        }
    }
}

private enum BorderEditPanel: String, CaseIterable, Identifiable {
    case output
    case background
    case fit
    case ratio

    var id: String { rawValue }

    var label: String {
        switch self {
        case .output: return "Mode"
        case .background: return "Background"
        case .fit: return "Fit"
        case .ratio: return "Ratio"
        }
    }

    var icon: String {
        switch self {
        case .output: return "square.on.square"
        case .background: return "paintpalette"
        case .fit: return "arrow.up.left.and.arrow.down.right"
        case .ratio: return "aspectratio"
        }
    }
}

private enum EditControlResetTarget: Identifiable {
    case media(MediaEditPanel)
    case border(BorderEditPanel)
    case metadata

    var id: String {
        switch self {
        case .media(let panel): return "media-\(panel.rawValue)"
        case .border(let panel): return "border-\(panel.rawValue)"
        case .metadata: return "metadata"
        }
    }

    var label: String {
        switch self {
        case .media(let panel): return panel.label
        case .border(let panel): return panel.label
        case .metadata: return "Metadata"
        }
    }
}

private struct EditControlPanelButton: View {
    let label: String
    let icon: String
    let isSelected: Bool
    let showsEditedDot: Bool
    var longPressAction: (() -> Void)?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 30, height: 24)

                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .allowsTightening(true)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .frame(width: 78, height: 62)
            .background(isSelected ? Color.blue : Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.blue : Color.primary.opacity(0.08), lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) {
                if showsEditedDot {
                    Circle()
                        .fill(.red)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1.5))
                        .padding(5)
                        .transaction { transaction in
                            transaction.animation = nil
                        }
                }
            }
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    guard showsEditedDot else { return }
                    longPressAction?()
                }
        )
        .accessibilityLabel(label)
        .accessibilityIdentifier("panel.\(label)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Background Type Button

private struct BackgroundButton: View {
    let type: BackgroundType
    let isSelected: Bool
    let customColor: Color
    let action: () -> Void

    private let previewSize: CGFloat = 42
    private let itemWidth: CGFloat = 52

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                backgroundPreview
                    .frame(width: previewSize, height: previewSize)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(
                                isSelected ? Color.blue : Color.gray.opacity(0.3),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .shadow(
                        color: isSelected ? .blue.opacity(0.3) : .clear,
                        radius: 8
                    )

                Text(type.label)
                    .font(.caption2)
                    .fontWeight(isSelected ? .bold : .medium)
                    .foregroundStyle(isSelected ? .blue : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: itemWidth)
            }
            .frame(width: itemWidth)
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.04 : 1.0)
        .animation(.spring(response: 0.3), value: isSelected)
        .accessibilityLabel(type.label)
        .accessibilityIdentifier("background.\(type.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var backgroundPreview: some View {
        switch type {
        case .white:
            Circle()
                .fill(.white)
                .overlay(Circle().stroke(Color.gray.opacity(0.2), lineWidth: 0.5))
        case .black:
            Circle().fill(.black)
        case .blur:
            ZStack {
                Circle().fill(
                    LinearGradient(
                        colors: [.pink.opacity(0.5), .blue.opacity(0.5)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                Circle().fill(.ultraThinMaterial)
            }
        case .gradient:
            Circle().fill(
                LinearGradient(
                    colors: [.blue, .purple],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
        case .custom:
            Circle().fill(customColor)
        }
    }
}

private struct CustomBackgroundColorPicker: View {
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    private let previewSize: CGFloat = 42
    private let itemWidth: CGFloat = 52

    var body: some View {
        Button(action: action) {
            VStack(spacing: 9) {
                Circle()
                    .fill(color)
                    .frame(width: previewSize, height: previewSize)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: isSelected ? 2.5 : 1)
                    )
                    .overlay {
                        Image(systemName: "eyedropper")
                            .font(.caption)
                            .foregroundStyle(.white)
                            .shadow(radius: 2)
                    }

                Text("Color")
                    .font(.caption2)
                    .fontWeight(isSelected ? .bold : .medium)
                    .foregroundStyle(isSelected ? .blue : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: itemWidth)
            }
            .frame(width: itemWidth)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("Custom background color")
        .accessibilityIdentifier("background.custom")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SystemColorPicker: UIViewControllerRepresentable {
    let title: String
    @Binding var color: Color

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        picker.title = title
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(color)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {
        picker.title = title
        picker.supportsAlpha = false
        picker.delegate = context.coordinator

        let selectedColor = UIColor(color)
        if picker.selectedColor.hexString != selectedColor.hexString {
            picker.selectedColor = selectedColor
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(color: $color)
    }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        @Binding private var color: Color

        init(color: Binding<Color>) {
            _color = color
        }

        func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {
            color = Color(uiColor: viewController.selectedColor)
        }

        func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
            color = Color(uiColor: viewController.selectedColor)
        }
    }
}

// MARK: - Gradient Preset Button

private struct GradientPresetButton: View {
    let preset: GradientPreset
    let isSelected: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var swatchSize: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var hitSize: CGFloat = 58

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(
                        isSelected ? Color.blue : Color.clear,
                        lineWidth: 3
                    )
                    .frame(width: swatchSize + 10, height: swatchSize + 10)

                Circle()
                    .strokeBorder(.white.opacity(isSelected ? 0.95 : 0), lineWidth: 2)
                    .frame(width: swatchSize + 3, height: swatchSize + 3)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: preset.colors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: swatchSize, height: swatchSize)
            }
            .frame(width: hitSize, height: hitSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.label)
        .accessibilityIdentifier("gradient.\(preset.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Supporting Controls

private struct RotationButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
    }
}

private struct AspectRatioButton: View {
    let ratio: AspectRatio
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(ratio.rawValue)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .monospacedDigit()

                Text(ratio.title)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 112, height: 68)
            .background(isSelected ? Color.blue : Color.primary.opacity(0.05))
            .foregroundStyle(isSelected ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        isSelected ? Color.blue : Color.gray.opacity(0.25),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ratio.rawValue), \(ratio.description)")
        .accessibilityIdentifier("ratio.\(ratio.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct VideoFrameSelector: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            frameHeader(
                title: "Video Frame",
                systemImage: "film",
                timestamp: viewModel.videoFrameTimestampText,
                isLoading: viewModel.isLoadingVideoFrame
            )

            FrameTimelineScrubber(
                frames: viewModel.videoPreviewFrames,
                position: $viewModel.videoFramePosition,
                isLoading: viewModel.isLoadingVideoFrame,
                onScrubEnded: { Task { await viewModel.refreshVideoFramePreview() } }
            )

            frameActions(
                refreshAction: { Task { await viewModel.refreshVideoFramePreview() } },
                exportAction: { Task { await viewModel.exportCurrentStillFrame() } },
                isDisabled: viewModel.isExporting || viewModel.isLoadingVideoFrame
            )
        }
    }
}

private struct LivePhotoKeyFrameSelector: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            frameHeader(
                title: "Live Photo Key Frame",
                systemImage: "livephoto",
                timestamp: viewModel.livePhotoFrameTimestampText,
                isLoading: viewModel.isLoadingLivePhotoFrames
            )

            FrameTimelineScrubber(
                frames: viewModel.livePhotoPreviewFrames,
                position: $viewModel.livePhotoKeyFramePosition,
                isLoading: viewModel.isLoadingLivePhotoFrames,
                onScrubEnded: { Task { await viewModel.applyLivePhotoKeyFrame() } }
            )

            frameActions(
                refreshAction: { Task { await viewModel.applyLivePhotoKeyFrame() } },
                exportAction: { Task { await viewModel.exportCurrentStillFrame() } },
                isDisabled: viewModel.isExporting || viewModel.isLoadingLivePhotoFrames
            )
        }
    }
}

private func frameHeader(
    title: String,
    systemImage: String,
    timestamp: String,
    isLoading: Bool
) -> some View {
    HStack {
        Label(title, systemImage: systemImage)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)

        Spacer()

        if isLoading {
            ProgressView()
                .controlSize(.small)
        } else {
            Text(timestamp)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.blue)
                .monospacedDigit()
        }
    }
}

private func frameActions(
    refreshAction: @escaping () -> Void,
    exportAction: @escaping () -> Void,
    isDisabled: Bool
) -> some View {
    HStack(spacing: 10) {
        Button(action: refreshAction) {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .disabled(isDisabled)
        .accessibilityIdentifier("frame.refresh")

        Button(action: exportAction) {
            Label("Export Still", systemImage: "photo")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.regular)
        .disabled(isDisabled)
        .accessibilityIdentifier("frame.exportStill")
    }
}

private struct FrameTimelineScrubber: View {
    let frames: [UIImage]
    @Binding var position: Double
    let isLoading: Bool
    let onScrubEnded: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let handleX = CGFloat(position) * width

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(.primary.opacity(0.08))

                if frames.isEmpty {
                    LinearGradient(
                        colors: [.secondary.opacity(0.18), .secondary.opacity(0.05)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                } else {
                    HStack(spacing: 0) {
                        ForEach(Array(frames.enumerated()), id: \.offset) { _, frame in
                            Image(uiImage: frame)
                                .resizable()
                                .scaledToFill()
                                .frame(width: width / CGFloat(frames.count), height: proxy.size.height)
                                .clipped()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }

                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(.white.opacity(0.22), lineWidth: 1)

                Capsule()
                    .fill(.white)
                    .frame(width: 5, height: proxy.size.height + 10)
                    .shadow(color: .black.opacity(0.22), radius: 4, x: 0, y: 1)
                    .offset(x: min(max(0, handleX - 2.5), width - 5), y: -5)

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: width, height: proxy.size.height)
                        .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        position = min(1, max(0, Double(value.location.x / width)))
                    }
                    .onEnded { value in
                        position = min(1, max(0, Double(value.location.x / width)))
                        onScrubEnded()
                    }
            )
        }
        .frame(height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Frame position")
        .accessibilityValue("\(Int(position * 100)) percent")
        .accessibilityIdentifier("frame.position")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                position = min(1, position + 0.1)
            case .decrement:
                position = max(0, position - 0.1)
            @unknown default:
                break
            }
            onScrubEnded()
        }
    }
}
