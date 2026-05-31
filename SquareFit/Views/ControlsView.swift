import SwiftUI

struct ControlsView: View {
    @Bindable var viewModel: EditorViewModel
    @State private var selectedPanel: EditControlPanel = .output

    var body: some View {
        VStack(spacing: 16) {
            outputModeSection
            controlPanelBar
            panelContent
            savePresetSection
        }
        .padding(16)
        .glassPanel()
        .onChange(of: viewModel.outputMode) {
            guard availablePanels.contains(selectedPanel) else {
                selectedPanel = .output
                return
            }
        }
        .onChange(of: viewModel.selectedMediaKind) {
            guard availablePanels.contains(selectedPanel) else {
                selectedPanel = .output
                return
            }
        }
    }

    // MARK: - Sections

    private var availablePanels: [EditControlPanel] {
        var panels: [EditControlPanel] = [.output]

        if viewModel.outputMode == .framed {
            panels += [.background, .fit, .ratio]
        }

        panels.append(.hdr)

        if viewModel.selectedMediaKind == .video ||
            (viewModel.preferences.enableLivePhotoKeyFramePicker && viewModel.isLivePhoto) {
            panels.append(.frame)
        }

        return panels
    }

    private var outputModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Output", systemImage: "square.and.arrow.up")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            Picker("Output Mode", selection: $viewModel.outputMode) {
                ForEach(ExportMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(viewModel.outputMode.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var controlPanelBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(availablePanels) { panel in
                    EditControlPanelButton(
                        panel: panel,
                        isSelected: selectedPanel == panel
                    ) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            selectedPanel = panel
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
        switch selectedPanel {
        case .output:
            qualitySection
        case .background:
            VStack(spacing: 18) {
                backgroundTypeSection

                if viewModel.backgroundType == .gradient {
                    gradientSection
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        case .fit:
            VStack(spacing: 18) {
                scaleSection
                rotationSection
            }
        case .ratio:
            aspectRatioSection
        case .hdr:
            hdrSection
        case .frame:
            frameSection
        }
    }

    private var backgroundTypeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Background", systemImage: "paintpalette")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            HStack(spacing: 0) {
                ForEach(BackgroundType.allCases) { type in
                    BackgroundButton(
                        type: type,
                        isSelected: viewModel.backgroundType == type
                    ) {
                        withAnimation(.spring(response: 0.3)) {
                            viewModel.backgroundType = type
                        }
                    }
                }
            }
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

                RotationButton(title: "Right", systemImage: "rotate.right") {
                    withAnimation(.spring(response: 0.3)) {
                        viewModel.rotateClockwise()
                    }
                }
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
                    ForEach(AspectRatio.allCases) { ratio in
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

            Text(viewModel.exportQuality.detail)
                .font(.caption)
                .foregroundStyle(.secondary)

            Label(viewModel.estimatedExportSizeText, systemImage: "externaldrive")
                .font(.caption)
                .foregroundStyle(.secondary)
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

            Text("Original Frame exports preserve source video dynamic range when no visual adjustment is applied. Use this slider only when you want to brighten or tame highlights.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var frameSection: some View {
        if viewModel.selectedMediaKind == .video {
            VideoFrameSelector(viewModel: viewModel)
        } else if viewModel.preferences.enableLivePhotoKeyFramePicker && viewModel.isLivePhoto {
            LivePhotoKeyFrameSelector(viewModel: viewModel)
        }
    }

    private var savePresetSection: some View {
        Button {
            viewModel.saveCurrentPreset()
        } label: {
            Label("Save Current Settings for Batch", systemImage: "tray.and.arrow.down")
                .font(.subheadline)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

private enum EditControlPanel: String, CaseIterable, Identifiable {
    case output
    case background
    case fit
    case ratio
    case hdr
    case frame

    var id: String { rawValue }

    var label: String {
        switch self {
        case .output: return "Output"
        case .background: return "Background"
        case .fit: return "Fit"
        case .ratio: return "Ratio"
        case .hdr: return "HDR"
        case .frame: return "Frame"
        }
    }

    var icon: String {
        switch self {
        case .output: return "slider.horizontal.3"
        case .background: return "paintpalette"
        case .fit: return "crop.rotate"
        case .ratio: return "aspectratio"
        case .hdr: return "sun.max"
        case .frame: return "film"
        }
    }
}

private struct EditControlPanelButton: View {
    let panel: EditControlPanel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: panel.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 30, height: 24)

                Text(panel.label)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .frame(width: 76, height: 62)
            .background(isSelected ? Color.blue : Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.blue : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(panel.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Background Type Button

struct BackgroundButton: View {
    let type: BackgroundType
    let isSelected: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var previewSize: CGFloat = 48

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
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
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.04 : 1.0)
        .animation(.spring(response: 0.3), value: isSelected)
        .accessibilityLabel(type.label)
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
        }
    }
}

// MARK: - Gradient Preset Button

struct GradientPresetButton: View {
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
        .controlSize(.large)
    }
}

private struct AspectRatioButton: View {
    let ratio: AspectRatio
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(ratio.rawValue)
                .font(.subheadline)
                .fontWeight(.semibold)
                .monospacedDigit()
                .frame(minWidth: 62)
                .padding(.vertical, 10)
                .padding(.horizontal, 8)
                .background(isSelected ? Color.blue : Color.clear)
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            isSelected ? Color.blue : Color.gray.opacity(0.3),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Aspect ratio \(ratio.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct VideoFrameSelector: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Video Frame Export", systemImage: "film")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                if viewModel.isLoadingVideoFrame {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(viewModel.videoFrameTimestampText)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.blue)
                        .monospacedDigit()
                }
            }

            Slider(value: $viewModel.videoFramePosition, in: 0...1, step: 0.001)
                .tint(.blue)
                .accessibilityLabel("Video frame position")
                .onChange(of: viewModel.videoFramePosition) {
                    Task { await viewModel.refreshVideoFramePreview() }
                }

            HStack(spacing: 12) {
                Button {
                    Task { await viewModel.refreshVideoFramePreview() }
                } label: {
                    Label("Preview Frame", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(viewModel.isLoadingVideoFrame)

                Button {
                    Task { await viewModel.exportCurrentVideoFrame() }
                } label: {
                    Label("Export Image", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(viewModel.isExporting || viewModel.isLoadingVideoFrame)
            }

            Text("The exported still uses the current output mode and quality setting.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct LivePhotoKeyFrameSelector: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Live Photo Key Frame", systemImage: "livephoto")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                Spacer()

                if viewModel.isLoadingLivePhotoFrames {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if !viewModel.livePhotoPreviewFrames.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(viewModel.livePhotoPreviewFrames.enumerated()), id: \.offset) { _, frame in
                        Image(uiImage: frame)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }

            Slider(value: $viewModel.livePhotoKeyFramePosition, in: 0...1, step: 0.01)
                .tint(.blue)
                .accessibilityLabel("Live Photo key frame")
                .onChange(of: viewModel.livePhotoKeyFramePosition) {
                    Task { await viewModel.applyLivePhotoKeyFrame() }
                }
        }
    }
}
