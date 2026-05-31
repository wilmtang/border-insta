import SwiftUI
import PhotosUI
import MapKit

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
                aspectRatio: viewModel.previewAspectRatio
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
                    .accessibilityLabel("Show media metadata")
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
            Section {
                AppSearchBar(text: $searchText, prompt: "Search settings")
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
            }

            if matches("grid overlay photo editor rule of thirds") {
                Section("Editor") {
                    Toggle("Show grid overlay", isOn: $viewModel.preferences.showGridOverlay)
                    Toggle("Show metadata info button", isOn: $viewModel.preferences.showInfoButton)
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
                        Label("View and edit metadata", systemImage: "info.circle")
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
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

                Picker("Batch setting", selection: $viewModel.selectedBatchPresetID) {
                    Text("Use current editor settings").tag(UUID?.none)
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
                        Label("Export Batch", systemImage: "wand.and.stars")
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
                Text("Batch Export")
            } footer: {
                Text("Choose Current Settings to reuse the editor as it is now, or select a saved batch setting you created earlier.")
            }

            Section("Save Current Settings") {
                TextField("Preset name", text: $newPresetName)

                Button {
                    viewModel.saveCurrentPreset(named: newPresetName)
                    newPresetName = ""
                } label: {
                    Label("Save as Batch Setting", systemImage: "plus")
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
    @State private var searchText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AppSearchBar(text: $searchText, prompt: "Search EXIF fields")

            if viewModel.metadataEntries.isEmpty {
                ContentUnavailableView(
                    "No EXIF Data",
                    systemImage: "info.circle",
                    description: Text("This media item does not include readable metadata.")
                )
            } else {
                    if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        "location gps map coordinates".localizedCaseInsensitiveContains(searchText) {
                        MetadataLocationEditor(viewModel: viewModel)
                    }

                    if filteredEntries.isEmpty {
                        ContentUnavailableView(
                            "No Matching Fields",
                            systemImage: "magnifyingglass",
                            description: Text("Try a field name, group, value, or privacy term.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else {
                        if !privacyEntries.isEmpty {
                            MetadataSectionHeader(
                                title: "Privacy Highlights",
                                subtitle: "Location, time, camera, lens, software, and ownership fields are shown first."
                            )

                            ForEach(privacyEntries) { entry in
                                if let binding = binding(for: entry) {
                                    MetadataEntryCard(entry: binding)
                                }
                            }
                        }

                        if !otherEntries.isEmpty {
                            MetadataSectionHeader(
                                title: "All Other Fields",
                                subtitle: "Less common EXIF, TIFF, color, and format fields."
                            )

                            ForEach(otherEntries) { entry in
                                if let binding = binding(for: entry) {
                                    MetadataEntryCard(entry: binding)
                                }
                            }
                        }
                    }

                    Text("Removed fields stay hidden from export. Edited values are used when their metadata group is enabled in Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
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

    private var filteredEntries: [MetadataEntry] {
        viewModel.metadataEntries.filter { $0.matches(searchText) }
    }

    private var privacyEntries: [MetadataEntry] {
        filteredEntries.filter(\.isPrivacySensitive)
    }

    private var otherEntries: [MetadataEntry] {
        filteredEntries.filter { !$0.isPrivacySensitive }
    }

    private func binding(for entry: MetadataEntry) -> Binding<MetadataEntry>? {
        guard let index = viewModel.metadataEntries.firstIndex(where: { $0.id == entry.id }) else {
            return nil
        }

        return Binding {
            viewModel.metadataEntries[index]
        } set: { updatedEntry in
            viewModel.metadataEntries[index] = updatedEntry
        }
    }
}

private struct MetadataSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.headline)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }
}

private struct MetadataEntryCard: View {
    @Binding var entry: MetadataEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.label)
                        .font(.headline)
                        .foregroundStyle(entry.isRemoved ? .secondary : .primary)

                    HStack(spacing: 6) {
                        MetadataChip(title: entry.group.label, tint: .blue)

                        if entry.isPrivacySensitive {
                            MetadataChip(title: "Private", tint: .orange)
                        }
                    }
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
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            if let description = entry.fieldDescription {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if entry.isDateTimeField {
                DatePicker(
                    "Date and Time",
                    selection: Binding {
                        MetadataDateFormatter.date(from: entry.value) ?? Date()
                    } set: { date in
                        entry.value = MetadataDateFormatter.string(from: date)
                    },
                    displayedComponents: [.date, .hourAndMinute]
                )
                .disabled(entry.isRemoved)
            }

            TextField("Value", text: $entry.value, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .disabled(entry.isRemoved)

            HStack {
                Button(entry.isRemoved ? "Restore Field" : "Remove Field") {
                    entry.isRemoved.toggle()
                }
                .font(.caption)
                .foregroundStyle(entry.isRemoved ? .blue : .red)

                Spacer()
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

private struct MetadataChip: View {
    let title: String
    let tint: Color

    var body: some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

private struct MetadataLocationEditor: View {
    @Bindable var viewModel: EditorViewModel
    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var locationSearchText = ""
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isSearching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Location", systemImage: "location")
                        .font(.headline)

                    Text("GPS coordinates can expose a home, workplace, school, or travel route.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if viewModel.metadataLocationCoordinate != nil {
                    MetadataChip(title: "Private", tint: .orange)
                }
            }

            Map(position: $cameraPosition) {
                if let coordinate = viewModel.metadataLocationCoordinate {
                    Marker("Photo Location", coordinate: coordinate)
                }
            }
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(.primary.opacity(0.08), lineWidth: 1)
            )

            AppSearchBar(text: $locationSearchText, prompt: "Search city or address")

            HStack(spacing: 10) {
                TextField("Latitude", text: $latitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .textFieldStyle(.roundedBorder)

                TextField("Longitude", text: $longitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 10) {
                Button {
                    Task { await findLocation() }
                } label: {
                    if isSearching {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Label("Find", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(locationSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)

                Button {
                    applyManualLocation()
                } label: {
                    Label("Apply", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(role: .destructive) {
                    viewModel.removeMetadataLocation()
                    syncFromMetadata()
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 34)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.metadataLocationCoordinate == nil)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.primary.opacity(0.06), lineWidth: 1)
        )
        .onAppear {
            syncFromMetadata()
        }
        .onChange(of: viewModel.metadataEntries) {
            syncFromMetadata()
        }
    }

    private func syncFromMetadata() {
        guard let coordinate = viewModel.metadataLocationCoordinate else {
            latitudeText = ""
            longitudeText = ""
            cameraPosition = .automatic
            return
        }

        latitudeText = String(format: "%.6f", coordinate.latitude)
        longitudeText = String(format: "%.6f", coordinate.longitude)
        cameraPosition = .region(
            MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
            )
        )
    }

    private func applyManualLocation() {
        guard let latitude = Double(latitudeText.trimmingCharacters(in: .whitespacesAndNewlines)),
              let longitude = Double(longitudeText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return
        }

        viewModel.setMetadataLocation(latitude: latitude, longitude: longitude)
    }

    private func findLocation() async {
        let query = locationSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        isSearching = true
        defer { isSearching = false }

        do {
            let placemarks = try await CLGeocoder().geocodeAddressString(query)
            guard let coordinate = placemarks.first?.location?.coordinate else { return }
            viewModel.setMetadataLocation(
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
        } catch {
            viewModel.exportErrorMessage = error.localizedDescription
        }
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

struct AppSearchBar: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(.body)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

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
