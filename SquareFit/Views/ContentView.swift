// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import PhotosUI
import MapKit
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = EditorViewModel()
    @State private var isSettingsPresented = false
    @State private var isBatchPresented = false
    @State private var isMetadataPresented = false
    @State private var isResetConfirmationPresented = false

    var body: some View {
        NavigationStack {
            ZStack {
                AnimatedMeshBackground()

                ScrollView {
                    VStack(spacing: 20) {
                        #if DEBUG
                        if SquareFitUITestMode.isEnabled {
                            UITestFixturePanel(viewModel: viewModel)
                        }
                        #endif

                        if viewModel.hasSelectedMedia {
                            PreviewStage(
                                viewModel: viewModel,
                                presentMetadataEditor: presentMetadataEditor
                            )
                            ControlsView(
                                viewModel: viewModel,
                                presentMetadataEditor: presentMetadataEditor
                            )
                        } else {
                            UploaderView(viewModel: viewModel)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 20)
                }
                .accessibilityIdentifier("content.scroll")
            }
            .navigationTitle("SquareFit")
            .toolbar { editorToolbar }
        }
        .task {
            #if DEBUG
            if SquareFitUITestMode.isEnabled {
                viewModel.resetForUITesting()
                return
            }
            #endif

            await viewModel.restoreRestorableSessionIfNeeded()
        }
        .onChange(of: viewModel.selectedItem) {
            Task { await viewModel.loadSelectedItem() }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase != .active else { return }
            viewModel.persistRestorableSession()
        }
        .onDisappear {
            viewModel.persistRestorableSession()
        }
        .sheet(
            item: $viewModel.exportedBundle,
            onDismiss: { viewModel.clearExportedBundle() }
        ) { exportedBundle in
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
        .sheet(isPresented: $isMetadataPresented) {
            NavigationStack {
                MetadataInfoView(viewModel: viewModel)
            }
        }
        .alert("Export Failed", isPresented: exportErrorIsPresented) {
            Button("OK", role: .cancel) {
                viewModel.exportErrorMessage = nil
            }
        } message: {
            Text(viewModel.exportErrorMessage ?? "Please try again.")
        }
        .alert("Reset Current Edit?", isPresented: $isResetConfirmationPresented) {
            Button("Reset", role: .destructive) {
                viewModel.reset()
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This restores edits to defaults and keeps the imported photo or video loaded.")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var editorToolbar: some ToolbarContent {
        if viewModel.hasSelectedMedia {
            ToolbarItem(placement: .topBarLeading) {
                Button("Reset", role: .destructive) {
                    if viewModel.hasEditedCurrentMedia {
                        isResetConfirmationPresented = true
                    } else {
                        viewModel.reset()
                    }
                }
                .accessibilityIdentifier("toolbar.reset")
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                isSettingsPresented = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("toolbar.settings")

            Button {
                isBatchPresented = true
            } label: {
                Label("Batch", systemImage: "tray.full")
            }
            .accessibilityIdentifier("toolbar.batch")

            if viewModel.hasSelectedMedia {
                PhotosPicker(
                    selection: $viewModel.selectedItem,
                    matching: .any(of: [.images, .videos, .livePhotos])
                ) {
                    Label("Change Media", systemImage: "photo.on.rectangle.angled")
                }
                .accessibilityIdentifier("toolbar.changeMedia")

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
                .accessibilityIdentifier("toolbar.export")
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

    private func presentMetadataEditor() {
        guard !viewModel.metadataEntries.isEmpty else { return }
        isMetadataPresented = true
    }
}

// MARK: - Preview Stage

struct PreviewStage: View {
    var viewModel: EditorViewModel
    let presentMetadataEditor: () -> Void
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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
                        presentMetadataEditor()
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
        .accessibilityIdentifier("preview.stage")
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
                        .accessibilityIdentifier("settings.gridOverlay")
                    Toggle("Show metadata info button", isOn: $viewModel.preferences.showInfoButton)
                        .accessibilityIdentifier("settings.metadataInfoButton")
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
    @State private var presetSearchText = ""
    @State private var expandedPresetIDs: Set<UUID> = []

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
                        CenteredButtonLabel("Export Batch", systemImage: "wand.and.stars")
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
                    .appTextFieldChrome()

                Button {
                    viewModel.saveCurrentPreset(named: newPresetName)
                    newPresetName = ""
                } label: {
                    CenteredButtonLabel("Save as Batch Setting", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            Section("Saved Batch Settings") {
                if viewModel.savedBatches.isEmpty {
                    Text("No saved batch settings yet.")
                        .foregroundStyle(.secondary)
                } else {
                    if viewModel.savedBatches.count > 5 {
                        AppSearchBar(text: $presetSearchText, prompt: "Search saved batches")
                    }

                    if filteredSavedBatches.isEmpty {
                        Text("No saved batch settings match that search.")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(filteredSavedBatches) { preset in
                        DisclosureGroup(
                            isExpanded: Binding {
                                expandedPresetIDs.contains(preset.id)
                            } set: { isExpanded in
                                if isExpanded {
                                    expandedPresetIDs.insert(preset.id)
                                } else {
                                    expandedPresetIDs.remove(preset.id)
                                }
                            }
                        ) {
                            TextField(
                                "Name",
                                text: Binding(
                                    get: {
                                        viewModel.savedBatches.first(where: { $0.id == preset.id })?.name ?? preset.name
                                    },
                                    set: { viewModel.renamePreset(id: preset.id, name: $0) }
                                )
                            )
                            .appTextFieldChrome()

                            PresetSummaryView(settings: preset.settings)

                            HStack(spacing: 8) {
                                PresetActionButton(
                                    title: "Use",
                                    systemImage: "arrow.down.circle.fill",
                                    tint: .blue,
                                    isProminent: true
                                ) {
                                    viewModel.apply(settings: preset.settings)
                                }

                                PresetActionButton(
                                    title: "Replace",
                                    systemImage: "arrow.triangle.2.circlepath",
                                    tint: .blue
                                ) {
                                    viewModel.updatePreset(id: preset.id)
                                }

                                PresetActionButton(
                                    title: "Delete",
                                    systemImage: "trash",
                                    tint: .red
                                ) {
                                    viewModel.deletePreset(id: preset.id)
                                    expandedPresetIDs.remove(preset.id)
                                }
                            }
                            .padding(.top, 4)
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
                    .onDelete(perform: deleteFilteredPresets)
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

    private var filteredSavedBatches: [BatchPreset] {
        let query = presetSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return viewModel.savedBatches }

        return viewModel.savedBatches.filter { preset in
            preset.name.localizedCaseInsensitiveContains(query) ||
                preset.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    private func deleteFilteredPresets(at offsets: IndexSet) {
        let presets = filteredSavedBatches
        for offset in offsets {
            guard presets.indices.contains(offset) else { continue }
            let id = presets[offset].id
            viewModel.deletePreset(id: id)
            expandedPresetIDs.remove(id)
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

private struct PresetActionButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))

                Text(title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .center)
            .foregroundStyle(isProminent ? .white : tint)
            .background(
                isProminent ? tint : tint.opacity(0.13),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isProminent ? Color.clear : tint.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct CenteredButtonLabel: View {
    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Metadata Info

struct MetadataInfoView: View {
    @Bindable var viewModel: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                AppSearchBar(text: $searchText, prompt: "Search EXIF fields")

                if viewModel.metadataEntries.isEmpty {
                    ContentUnavailableView(
                        "No EXIF Data",
                        systemImage: "info.circle",
                        description: Text("This media item does not include readable metadata.")
                    )
                } else {
                    if shouldShowLocationEditor {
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
                                subtitle: "Fields that can reveal where, when, how, or by whom this media was captured."
                            )

                            ForEach(groupedEntries(privacyEntries)) { group in
                                MetadataGroupHeader(group: group.group)

                                ForEach(group.entries) { entry in
                                    if let binding = binding(for: entry) {
                                        MetadataEntryCard(entry: binding)
                                    }
                                }
                            }
                        }

                        if !otherEntries.isEmpty {
                            MetadataSectionHeader(
                                title: "All Other Fields",
                                subtitle: "Less common EXIF, TIFF, color, and format fields. Remove fields you do not recognize or do not need in the export."
                            )

                            ForEach(groupedEntries(otherEntries)) { group in
                                MetadataGroupHeader(group: group.group)

                                ForEach(group.entries) { entry in
                                    if let binding = binding(for: entry) {
                                        MetadataEntryCard(entry: binding)
                                    }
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
        .scrollDismissesKeyboard(.interactively)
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

    private var shouldShowLocationEditor: Bool {
        if viewModel.metadataLocationCoordinate != nil {
            return searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                locationSearchTermsMatch
        }

        return locationSearchTermsMatch
    }

    private var locationSearchTermsMatch: Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return false }
        return "location gps map coordinates latitude longitude".localizedCaseInsensitiveContains(query)
    }

    private var privacyEntries: [MetadataEntry] {
        filteredEntries.filter(\.isPrivacySensitive)
    }

    private var otherEntries: [MetadataEntry] {
        filteredEntries.filter { !$0.isPrivacySensitive }
    }

    private func groupedEntries(_ entries: [MetadataEntry]) -> [MetadataEntryGroup] {
        MetadataKeepGroup.allCases.compactMap { group in
            let groupEntries = entries.filter { $0.group == group }
            guard !groupEntries.isEmpty else { return nil }
            return MetadataEntryGroup(group: group, entries: groupEntries)
        }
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

private struct MetadataEntryGroup: Identifiable {
    let group: MetadataKeepGroup
    let entries: [MetadataEntry]

    var id: String { group.rawValue }
}

private struct MetadataSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
        .padding(.horizontal, 2)
    }
}

private struct MetadataGroupHeader: View {
    let group: MetadataKeepGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(group.label)
                .font(.subheadline)
                .fontWeight(.semibold)

            Text(group.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
        .padding(.horizontal, 2)
    }
}

private struct MetadataEntryCard: View {
    @Binding var entry: MetadataEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.label)
                        .font(.headline)
                        .foregroundStyle(entry.isRemoved ? .secondary : .primary)

                    HStack(spacing: 6) {
                        MetadataChip(title: entry.group.label, tint: .blue)

                        if entry.isPrivacySensitive {
                            MetadataChip(title: "Can identify you", tint: .orange)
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
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            if let description = entry.fieldDescription {
                Text(description)
                    .font(.subheadline)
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
                .disabled(entry.isRemoved)
                .appTextFieldChrome()

            Divider()

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    entry.isRemoved.toggle()
                }
            } label: {
                Label(
                    entry.isRemoved ? "Restore Field" : "Remove Field",
                    systemImage: entry.isRemoved ? "arrow.uturn.backward" : "trash"
                )
                .font(.subheadline)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .tint(entry.isRemoved ? .blue : .red)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.07), lineWidth: 1)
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
            .lineLimit(1)
            .minimumScaleFactor(0.78)
    }
}

private struct MetadataLocationEditor: View {
    @Bindable var viewModel: EditorViewModel
    @StateObject private var searchCompleter = LocationSearchCompleter()
    @State private var latitudeText = ""
    @State private var longitudeText = ""
    @State private var locationSearchText = ""
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isSearching = false
    @State private var locationStatusText: String?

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
                    MetadataChip(title: "Precise location", tint: .orange)
                }
            }

            MapReader { proxy in
                Map(position: $cameraPosition) {
                    if let coordinate = viewModel.metadataLocationCoordinate {
                        Marker("Photo Location", coordinate: coordinate)
                    }
                }
                .onTapGesture(coordinateSpace: .local) { point in
                    guard let coordinate = proxy.convert(point, from: .local) else { return }
                    applyLocation(coordinate)
                }
            }
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(.primary.opacity(0.08), lineWidth: 1)
            )

            LocationSearchTextField(text: $locationSearchText, prompt: "Search city or address") {
                Task { await findLocation() }
            }
            .frame(height: 48)

            if !searchCompleter.completions.isEmpty {
                let suggestions = Array(searchCompleter.completions.prefix(4))
                VStack(spacing: 0) {
                    ForEach(Array(suggestions.enumerated()), id: \.offset) { offset, completion in
                        Button {
                            Task { await findLocation(for: completion) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(completion.title)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.primary)

                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)

                        if offset < suggestions.count - 1 {
                            Divider()
                                .padding(.leading, 12)
                        }
                    }
                }
                .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            HStack(spacing: 10) {
                TextField("Latitude", text: $latitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .appTextFieldChrome()

                TextField("Longitude", text: $longitudeText)
                    .keyboardType(.numbersAndPunctuation)
                    .appTextFieldChrome()
            }

            HStack(spacing: 10) {
                Button {
                    applyManualLocation()
                } label: {
                    CenteredButtonLabel("Apply", systemImage: "checkmark")
                }
                .buttonStyle(.borderedProminent)

                Button(role: .destructive) {
                    viewModel.removeMetadataLocation()
                    syncFromMetadata()
                    locationStatusText = nil
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 34)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.metadataLocationCoordinate == nil)
            }

            if let locationStatusText {
                Text(locationStatusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.07), lineWidth: 1)
        )
        .onAppear {
            syncFromMetadata()
        }
        .onChange(of: viewModel.metadataEntries) {
            syncFromMetadata()
        }
        .onChange(of: locationSearchText) { _, newValue in
            searchCompleter.update(query: newValue)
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
            locationStatusText = "Enter valid latitude and longitude values."
            return
        }

        applyLocation(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
    }

    private func findLocation() async {
        let query = locationSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            locationStatusText = "Enter a city or address to find."
            return
        }

        isSearching = true
        locationStatusText = nil
        defer { isSearching = false }

        do {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            let response = try await MKLocalSearch(request: request).start()
            guard let coordinate = response.mapItems.first?.placemark.coordinate else {
                locationStatusText = "No matching location found."
                return
            }
            applyLocation(coordinate)
        } catch {
            locationStatusText = error.localizedDescription
        }
    }

    private func findLocation(for completion: MKLocalSearchCompletion) async {
        locationSearchText = [completion.title, completion.subtitle]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        searchCompleter.clear()
        isSearching = true
        locationStatusText = nil
        defer { isSearching = false }

        do {
            let request = MKLocalSearch.Request(completion: completion)
            let response = try await MKLocalSearch(request: request).start()
            guard let coordinate = response.mapItems.first?.placemark.coordinate else {
                locationStatusText = "No matching location found."
                return
            }
            applyLocation(coordinate)
        } catch {
            locationStatusText = error.localizedDescription
        }
    }

    private func applyLocation(_ coordinate: CLLocationCoordinate2D) {
        latitudeText = String(format: "%.6f", coordinate.latitude)
        longitudeText = String(format: "%.6f", coordinate.longitude)
        cameraPosition = .region(
            MKCoordinateRegion(
                center: coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
            )
        )
        viewModel.setMetadataLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        searchCompleter.clear()
        locationStatusText = nil
    }
}

private struct LocationSearchTextField: UIViewRepresentable {
    @Binding var text: String
    let prompt: String
    let onSubmit: () -> Void

    func makeUIView(context: Context) -> UISearchTextField {
        let textField = UISearchTextField()
        textField.placeholder = prompt
        textField.returnKeyType = .search
        textField.clearButtonMode = .whileEditing
        textField.autocorrectionType = .no
        textField.autocapitalizationType = .none
        textField.backgroundColor = UIColor.secondarySystemGroupedBackground
        textField.layer.cornerRadius = 14
        textField.layer.masksToBounds = true
        textField.delegate = context.coordinator
        textField.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textDidChange(_:)),
            for: .editingChanged
        )
        return textField
    }

    func updateUIView(_ uiView: UISearchTextField, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
        uiView.placeholder = prompt
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: LocationSearchTextField

        init(parent: LocationSearchTextField) {
            self.parent = parent
        }

        @objc func textDidChange(_ textField: UITextField) {
            parent.text = textField.text ?? ""
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            textField.resignFirstResponder()
            return false
        }
    }
}

private final class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published private(set) var completions: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.resultTypes = [.address, .pointOfInterest]
        completer.delegate = self
    }

    func update(query: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            clear()
            return
        }

        completer.queryFragment = trimmedQuery
    }

    func clear() {
        completer.queryFragment = ""
        completions = []
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        DispatchQueue.main.async {
            self.completions = completer.results
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.completions = []
        }
    }
}

// MARK: - Animated Background

struct AnimatedMeshBackground: View {
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        Color(uiColor: colorScheme == .dark ? .black : .systemGroupedBackground)
            .overlay(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [
                            Color(uiColor: .systemGray6).opacity(0.20),
                            Color.blue.opacity(0.08),
                            Color(uiColor: .black)
                        ]
                        : [
                            Color.white.opacity(0.82),
                            Color.blue.opacity(0.07),
                            Color(uiColor: .systemGroupedBackground)
                        ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .ignoresSafeArea()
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
    var onSubmit: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit {
                    onSubmit?()
                }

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
        .padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

private struct AppTextFieldChrome: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(.body)
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            .tint(.accentColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                textFieldBackground.opacity(isEnabled ? 1 : 0.55),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.primary.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 1)
            )
    }

    private var textFieldBackground: Color {
        Color(uiColor: colorScheme == .dark ? .tertiarySystemGroupedBackground : .secondarySystemGroupedBackground)
    }
}

extension View {
    func appTextFieldChrome() -> some View {
        modifier(AppTextFieldChrome())
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}
