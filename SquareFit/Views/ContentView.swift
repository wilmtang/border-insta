import SwiftUI
import PhotosUI

struct ContentView: View {
    @State private var viewModel = EditorViewModel()

    var body: some View {
        NavigationStack {
            ZStack {
                AnimatedMeshBackground()

                ScrollView {
                    VStack(spacing: 20) {
                        if viewModel.selectedImage != nil {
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
        .onChange(of: viewModel.selectedItem) {
            Task { await viewModel.loadImage() }
        }
        .sheet(item: $viewModel.exportedImage) { exportedImage in
            ShareSheetView(items: [exportedImage.url])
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
        if viewModel.selectedImage != nil {
            ToolbarItem(placement: .topBarLeading) {
                Button("Reset", role: .destructive) {
                    viewModel.reset()
                }
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                PhotosPicker(
                    selection: $viewModel.selectedItem,
                    matching: .images
                ) {
                    Label("Change Photo", systemImage: "photo.on.rectangle.angled")
                }

                Button {
                    Task { await viewModel.exportImage() }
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

    var body: some View {
        GeometryReader { proxy in
            let canvasSize = fittedCanvasSize(
                in: proxy.size,
                aspectRatio: viewModel.aspectRatio.value
            )

            ImageEditorView(viewModel: viewModel)
                .frame(width: canvasSize.width, height: canvasSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(14)
        }
        .frame(height: stageHeight)
        .frame(maxWidth: .infinity)
        .glassPanel()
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

// MARK: - Preview

#Preview {
    ContentView()
}
