import SwiftUI
import PhotosUI

struct ContentView: View {
    @State private var viewModel = EditorViewModel()
    @State private var isSettingsPresented = false
    @State private var isBatchPresented = false

    var body: some View {
        NavigationStack {
            ZStack {
                AnimatedMeshBackground()

                ScrollView {
                    VStack(spacing: 20) {
                        if viewModel.hasSelectedMedia {
                            PreviewStage(viewModel: viewModel)
                            ControlsView(viewModel: viewModel)
                        } else {
                            UploaderView(viewModel: viewModel)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
                }
            }
            .navigationTitle("SquareFit")
            .toolbar { editorToolbar }
        }
        .appTextSize(viewModel.preferences.textSize)
        .onChange(of: viewModel.selectedItem) {
            Task { await viewModel.loadSelectedItem() }
        }
        .sheet(item: $viewModel.exportedBundle) { exportedBundle in
            ShareSheetView(items: exportedBundle.urls)
        }
        .sheet(isPresented: $isSettingsPresented) {
            NavigationStack {
                SettingsView(viewModel: viewModel)
            }
        }
        .sheet(isPresented: $isBatchPresented) {
            NavigationStack {
                BatchCenterView(viewModel: viewModel)
            }
        }
        .alert("Export Failed", isPresented: exportErrorIsPresented) {
            Button("OK", role: .cancel) {
                viewModel.exportErrorMessage = nil
            }
        } message: {
            Text(viewModel.exportErrorMessage ?? "Please try again.")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        if viewModel.hasSelectedMedia {
            ToolbarItem(placement: .topBarLeading) {
                Button("Reset", role: .destructive) {
                    viewModel.reset()
                }
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                isSettingsPresented = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }

            Button {
                isBatchPresented = true
            } label: {
                Label("Batch", systemImage: "tray.full")
            }

            if viewModel.hasSelectedMedia {
                PhotosPicker(
                    selection: $viewModel.selectedItem,
                    matching: .any(of: [.images, .videos, .livePhotos])
                ) {
                    Label("Change Media", systemImage: "photo.on.rectangle.angled")
                }

                Button {
                    Task { await viewModel.exportCurrentMedia() }
                } label: {
                    if viewModel.isExporting {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Exporting")
                    } else {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(viewModel.isExporting)
            }
        }
    }

    private var exportErrorIsPresented: Binding<Bool> {
        Binding {
            viewModel.exportErrorMessage != nil
        } set: { isPresented in
            if !isPresented {
                viewModel.exportErrorMessage = nil
            }
        }
    }
}

// MARK: - Preview Stage

struct PreviewStage: View {
    var viewModel: EditorViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isMetadataPresented = false

    var body: some View {
        GeometryReader { proxy in
            let canvasSize = fittedCanvasSize(
                in: proxy.size,
                aspectRatio: viewModel.aspectRatio.value
            )

            ZStack(alignment: .topTrailing) {
                ImageEditorView(viewModel: viewModel)
                    .frame(width: canvasSize.width, height: canvasSize.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(14)

                if viewModel.preferences.showInfoButton && !viewModel.metadataEntries.isEmpty {
                    Button {
                        isMetadataPresented = true
                    } label: {
                        Image(systemName: "info.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                            .padding(10)
                            .background(.black.opacity(0.38), in: Circle())
                    }
                    .padding(24)
                    .accessibilityLabel("Show photo metadata")
                }
            }
        }
        .frame(height: stageHeight)
        .frame(maxWidth: .infinity)
        .glassPanel()
        .sheet(isPresented: $isMetadataPresented) {
            NavigationStack {
                MetadataInfoView(viewModel: viewModel)
            }
        }
    }

    private var stageHeight: CGFloat {
        horizontalSizeClass == .regular ? 520 : 370
    }

    private func fittedCanvasSize(in availableSize: CGSize, aspectRatio: CGFloat) -> CGSize {
        let maxWidth = max(1, availableSize.width - 28)
        let maxHeight = max(1, availableSize.height - 28)
        let heightForWidth = maxWidth / aspectRatio

        if heightForWidth <= maxHeight {
            return CGSize(width: maxWidth, height: heightForWidth)
        } else {
            return CGSize(width: maxHeight * aspectRatio, height: maxHeight)
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Bindable var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        List {
            if matches("grid overlay photo editor rule of thirds") {
                Section("Editor") {
                    Toggle("Show grid overlay", isOn: $viewModel.preferences.showGridOverlay)
                    Toggle("Show EXIF info button", isOn: $viewModel.preferences.showInfoButton)
                    Toggle("Live Photo key frame selector", isOn: $viewModel.preferences.enableLivePhotoKeyFramePicker)
                }
            }

            if matches("font text size accessibility dynamic type") {
                Section("Accessibility") {
                    Picker("Text size", selection: $viewModel.preferences.textSize) {
                        ForEach(AppTextSize.allCases) { textSize in
                            Text(textSize.label).tag(textSize)
                        }
                    }

                    Text("System follows the device setting. Larger options are available for this app only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if matches("exif metadata export keep remove gps camera date lens exposure") {
                Section {
                    ForEach(MetadataKeepGroup.allCases) { group in
                        Toggle(isOn: metadataGroupBinding(group)) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.label)
                                Text(group.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Export Metadata")
                } footer: {
                    Text("By default exports remove all original EXIF metadata. Enable only the groups you want to keep.")
                }
            }

            if !viewModel.metadataEntries.isEmpty && matches("current photo exif metadata edit remove") {
                Section("Current Photo Metadata") {
                    NavigationLink {
                        MetadataInfoView(viewModel: viewModel)
                    } label: {
                        Label("View and edit EXIF data", systemImage: "info.circle")
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search settings")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func metadataGroupBinding(_ group: MetadataKeepGroup) -> Binding<Bool> {
        Binding {
            viewModel.preferences.keptMetadataGroups.contains(group)
        } set: { isEnabled in
            if isEnabled {
                viewModel.preferences.keptMetadataGroups.insert(group)
            } else {
                viewModel.preferences.keptMetadataGroups.remove(group)
            }
        }
    }

    private func matches(_ keywords: String) -> Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            keywords.localizedCaseInsensitiveContains(searchText)
    }
}

// MARK: - Batch Center

struct BatchCenterView: View {
    @Bindable var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newPresetName = ""

    var body: some View {
        List {
            Section {
                PhotosPicker(
                    selection: $viewModel.batchItems,
                    maxSelectionCount: 50,
                    matching: .any(of: [.images, .videos, .livePhotos])
                ) {
                    Label("Select Photos or Videos", systemImage: "photo.stack")
                }

                if !viewModel.batchItems.isEmpty {
                    Text("\(viewModel.batchItems.count) item\(viewModel.batchItems.count == 1 ? "" : "s") selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Picker("Saved edit", selection: $viewModel.selectedBatchPresetID) {
                    Text("Current editor settings").tag(UUID?.none)
                    ForEach(viewModel.savedBatches) { preset in
                        Text(preset.name).tag(Optional(preset.id))
                    }
                }

                if let preset = viewModel.selectedBatchPreset {
                    PresetSummaryView(settings: preset.settings)
                } else {
                    PresetSummaryView(settings: viewModel.currentSettings)
                }

                Button {
                    Task { await viewModel.processBatch() }
                } label: {
                    if viewModel.isBatchProcessing {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Process Batch", systemImage: "wand.and.stars")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(viewModel.batchItems.isEmpty || viewModel.isBatchProcessing)

                if let batchProgressText = viewModel.batchProgressText {
                    Text(batchProgressText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Batch Process")
            } footer: {
                Text("Photos and videos use the selected saved edit. Video padding follows the same scale control as photos.")
            }

            Section("Save Current Edit") {
                TextField("Preset name", text: $newPresetName)

                Button {
                    viewModel.saveCurrentPreset(named: newPresetName)
                    newPresetName = ""
                } label: {
                    Label("Save as New Batch Setting", systemImage: "plus")
                }
            }

            Section("Saved Batch Settings") {
                if viewModel.savedBatches.isEmpty {
                    Text("No saved batch settings yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.savedBatches) { preset in
                        DisclosureGroup {
                            TextField(
                                "Name",
                                text: Binding(
                                    get: {
                                        viewModel.savedBatches.first(where: { $0.id == preset.id })?.name ?? preset.name
                                    },
                                    set: { viewModel.renamePreset(id: preset.id, name: $0) }
                                )
                            )

                            PresetSummaryView(settings: preset.settings)

                            HStack {
                                Button("Apply") {
                                    viewModel.apply(settings: preset.settings)
                                }

                                Button("Update From Current Edit") {
                                    viewModel.updatePreset(id: preset.id)
                                }

                                Button("Delete", role: .destructive) {
                                    viewModel.deletePreset(id: preset.id)
                                }
                            }
                            .font(.caption)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(preset.name)
                                    .font(.headline)
                                Text(preset.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .onDelete(perform: viewModel.deletePresets)
                }
            }
        }
        .navigationTitle("Batch")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

private struct PresetSummaryView: View {
    let settings: EditorSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(settings.summaryItems, id: \.self) { item in
                Label(item, systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Metadata Info

struct MetadataInfoView: View {
    @Bindable var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if viewModel.metadataEntries.isEmpty {
                ContentUnavailableView(
                    "No EXIF Data",
                    systemImage: "info.circle",
                    description: Text("This photo does not include readable metadata.")
                )
            } else {
                Section {
                    ForEach($viewModel.metadataEntries) { $entry in
                        MetadataEntryRow(entry: $entry)
                    }
                } footer: {
                    Text("Removed fields stay hidden from export. Edited values are used only when their metadata group is enabled in Settings.")
                }
            }
        }
        .navigationTitle("EXIF Data")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Remove All") {
                    for index in viewModel.metadataEntries.indices {
                        viewModel.metadataEntries[index].isRemoved = true
                    }
                }
                .disabled(viewModel.metadataEntries.isEmpty)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
    }
}

private struct MetadataEntryRow: View {
    @Binding var entry: MetadataEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.label)
                        .font(.headline)
                        .foregroundStyle(entry.isRemoved ? .secondary : .primary)

                    Text(entry.group.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if entry.isRemoved {
                    Text("Removed")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.secondary.opacity(0.12), in: Capsule())
                }
            }

            Text(entry.path)
                .font(.caption2)
                .foregroundStyle(.tertiary)

            TextField("Value", text: $entry.value, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .disabled(entry.isRemoved)

            Button(entry.isRemoved ? "Restore Field" : "Remove Field") {
                entry.isRemoved.toggle()
            }
            .font(.caption)
            .foregroundStyle(entry.isRemoved ? .blue : .red)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Animated Background

struct AnimatedMeshBackground: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        ZStack {
            (colorScheme == .dark
                ? Color.black
                : Color(uiColor: .systemGray6))
                .ignoresSafeArea()

            Circle()
                .fill(colorScheme == .dark
                    ? Color.purple.opacity(0.35)
                    : Color.pink.opacity(0.25))
                .frame(width: 350, height: 350)
                .blur(radius: 100)
                .offset(
                    x: animate ? 120 : -80,
                    y: animate ? -150 : 80
                )

            Circle()
                .fill(colorScheme == .dark
                    ? Color.blue.opacity(0.35)
                    : Color.mint.opacity(0.25))
                .frame(width: 400, height: 400)
                .blur(radius: 100)
                .offset(
                    x: animate ? -100 : 150,
                    y: animate ? 200 : -50
                )

            Circle()
                .fill(colorScheme == .dark
                    ? Color.indigo.opacity(0.25)
                    : Color.orange.opacity(0.15))
                .frame(width: 300, height: 300)
                .blur(radius: 100)
                .offset(
                    x: animate ? 50 : -120,
                    y: animate ? 100 : 200
                )
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(
                .easeInOut(duration: 10)
                .repeatForever(autoreverses: true)
            ) {
                animate = true
            }
        }
    }
}

// MARK: - Share Sheet (UIKit bridge)

struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - View Helpers

private extension View {
    @ViewBuilder
    func appTextSize(_ textSize: AppTextSize) -> some View {
        if let dynamicTypeSize = textSize.dynamicTypeSize {
            self.dynamicTypeSize(dynamicTypeSize)
        } else {
            self
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
