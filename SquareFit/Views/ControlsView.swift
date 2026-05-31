import SwiftUI

struct ControlsView: View {
    @Bindable var viewModel: EditorViewModel

    var body: some View {
        VStack(spacing: 24) {

            // MARK: - Background Type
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

            // MARK: - Gradient Presets
            if viewModel.backgroundType == .gradient {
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
                        .padding(.horizontal, 4)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // MARK: - Scale Slider
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Scale", systemImage: "arrow.up.left.and.arrow.down.right")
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

                    Image(systemName: "photo")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                }
            }

            // MARK: - Aspect Ratio
            VStack(alignment: .leading, spacing: 12) {
                Label("Aspect Ratio", systemImage: "aspectratio")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    ForEach(AspectRatio.allCases) { ratio in
                        Button {
                            withAnimation(.spring(response: 0.3)) {
                                viewModel.aspectRatio = ratio
                            }
                        } label: {
                            Text(ratio.rawValue)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    viewModel.aspectRatio == ratio
                                        ? Color.blue
                                        : Color.clear
                                )
                                .foregroundStyle(
                                    viewModel.aspectRatio == ratio
                                        ? .white
                                        : .primary
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(
                                            viewModel.aspectRatio == ratio
                                                ? Color.blue
                                                : Color.gray.opacity(0.3),
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // MARK: - Export Quality
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Quality", systemImage: "slider.horizontal.3")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text(viewModel.exportQuality.resolutionText(
                        for: viewModel.selectedImage,
                        aspectRatio: viewModel.aspectRatio
                    ))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.blue)
                    .monospacedDigit()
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
            }
        }
        .padding(20)
        .glassPanel()
    }
}

// MARK: - Background Type Button

struct BackgroundButton: View {
    let type: BackgroundType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                backgroundPreview
                    .frame(width: 48, height: 48)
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
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.05 : 1.0)
        .animation(.spring(response: 0.3), value: isSelected)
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

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: preset.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .stroke(.white, lineWidth: isSelected ? 2 : 0)
                )
                .overlay(
                    Circle()
                        .stroke(
                            isSelected ? Color.blue : Color.clear,
                            lineWidth: 2.5
                        )
                        .padding(-3)
                )
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.1 : 1.0)
        .animation(.spring(response: 0.3), value: isSelected)
    }
}
