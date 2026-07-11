// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import CoreImage
import AVFoundation

struct ImageEditorView: View {
    @Bindable var viewModel: EditorViewModel
    @State private var player = AVPlayer()
    @State private var playerURL: URL?
    @State private var isPlaying = false
    @State private var playbackTimeObserver: Any?

    private static let hdrCIContext = CIContext(
        options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB) ?? CGColorSpaceCreateDeviceRGB()
        ]
    )

    var body: some View {
        let backgroundType = viewModel.backgroundType
        let outputMode = viewModel.outputMode
        let scale = viewModel.scale
        let image = viewModel.selectedPreviewImage
        let blurred = viewModel.blurredPreview
        let gradient = viewModel.selectedGradient
        let customBackground = Color(hex: viewModel.customBackgroundHex)
        let rotationDegrees = viewModel.rotationDegrees
        let hdrBoost = viewModel.hdrBoost
        let showGrid = viewModel.preferences.showGridOverlay
        let isVideo = viewModel.selectedMediaKind == .video
        let playableURL = viewModel.playablePreviewURL

        GeometryReader { proxy in
            ZStack {
                Canvas { context, size in
                    guard let image else { return }

                    let rect = CGRect(origin: .zero, size: size)

                    if outputMode == .original {
                        drawForeground(
                            image: image,
                            scale: 1,
                            rotationDegrees: rotationDegrees,
                            hdrBoost: hdrBoost,
                            in: size,
                            context: &context
                        )
                        return
                    }

                    switch backgroundType {
                    case .white:
                        context.fill(Path(rect), with: .color(.white))

                    case .black:
                        context.fill(Path(rect), with: .color(.black))

                    case .blur:
                        if let blurred {
                            let resolved = context.resolve(Image(uiImage: blurred))
                            let fillScale = max(
                                size.width / blurred.size.width,
                                size.height / blurred.size.height
                            )
                            let width = blurred.size.width * fillScale
                            let height = blurred.size.height * fillScale
                            let x = (size.width - width) / 2
                            let y = (size.height - height) / 2
                            context.draw(resolved, in: CGRect(x: x, y: y, width: width, height: height))
                            context.fill(Path(rect), with: .color(.white.opacity(0.05)))
                        } else {
                            context.fill(Path(rect), with: .color(.gray.opacity(0.3)))
                        }

                    case .gradient:
                        context.fill(
                            Path(rect),
                            with: .linearGradient(
                                Gradient(colors: gradient.colors),
                                startPoint: .zero,
                                endPoint: CGPoint(x: size.width, y: size.height)
                            )
                        )

                    case .custom:
                        context.fill(Path(rect), with: .color(customBackground))
                    }

                    drawForeground(
                        image: image,
                        scale: scale,
                        rotationDegrees: rotationDegrees,
                        hdrBoost: hdrBoost,
                        in: size,
                        context: &context
                    )
                }

                if let playableURL, isPlaying, let image {
                    playerLayer(
                        imageSize: image.size,
                        canvasSize: proxy.size,
                        outputMode: outputMode,
                        scale: scale,
                        rotationDegrees: rotationDegrees
                    )
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .onAppear {
                        configurePlayer(for: playableURL)
                    }
                }

                if showGrid {
                    GridOverlayView()
                        .allowsHitTesting(false)
                }

                if playableURL != nil {
                    playbackButton(isCompact: isPlaying)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 18, x: 0, y: 10)
        .accessibilityLabel(isVideo ? "Video preview" : viewModel.isLivePhoto ? "Live Photo preview" : "Image preview")
        .accessibilityIdentifier(isVideo ? "preview.video" : viewModel.isLivePhoto ? "preview.livePhoto" : "preview.image")
        .onAppear {
            configurePlayer(for: playableURL)
        }
        .onChange(of: playableURL) { _, newURL in
            configurePlayer(for: newURL)
        }
        .onChange(of: isPlaying) { _, shouldPlay in
            if shouldPlay {
                startPlaybackPositionSync()
                player.play()
            } else {
                syncFramePositionFromPlayer()
                stopPlaybackPositionSync()
                player.pause()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { notification in
            guard let item = notification.object as? AVPlayerItem,
                  item == player.currentItem else {
                return
            }

            syncFramePosition(for: .zero)
            isPlaying = false
            player.seek(to: .zero)
        }
        .onDisappear {
            isPlaying = false
            stopPlaybackPositionSync()
            player.pause()
        }
    }

    private func drawForeground(
        image: UIImage,
        scale: CGFloat,
        rotationDegrees: Double,
        hdrBoost: Double,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let image = adjustedImage(image, hdrBoost: hdrBoost)
        let rotation = CGFloat(rotationDegrees * .pi / 180)
        let rotatedBounds = rotatedBoundingSize(for: image.size, radians: rotation)
        let scaleToFit = min(
            size.width / rotatedBounds.width,
            size.height / rotatedBounds.height
        )
        let finalScale = scaleToFit * scale
        let width = image.size.width * finalScale
        let height = image.size.height * finalScale

        context.translateBy(x: size.width / 2, y: size.height / 2)
        context.rotate(by: .radians(rotation))
        context.draw(
            context.resolve(Image(uiImage: image)),
            in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        )
    }

    private func rotatedBoundingSize(for size: CGSize, radians: CGFloat) -> CGSize {
        let sine = abs(sin(radians))
        let cosine = abs(cos(radians))

        return CGSize(
            width: size.width * cosine + size.height * sine,
            height: size.width * sine + size.height * cosine
        )
    }

    private func adjustedImage(_ image: UIImage, hdrBoost: Double) -> UIImage {
        guard abs(hdrBoost) >= 0.01,
              let ciImage = CIImage(image: image) else {
            return image
        }

        let adjusted = ciImage.applyingFilter(
            "CIExposureAdjust",
            parameters: [kCIInputEVKey: hdrBoost]
        )
        guard let cgImage = Self.hdrCIContext.createCGImage(adjusted, from: adjusted.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    @ViewBuilder
    private func playerLayer(
        imageSize: CGSize,
        canvasSize: CGSize,
        outputMode: ExportMode,
        scale: CGFloat,
        rotationDegrees: Double
    ) -> some View {
        if outputMode == .original {
            PlayerLayerView(player: player)
                .frame(width: canvasSize.width, height: canvasSize.height)
        } else {
            let rotation = CGFloat(rotationDegrees * .pi / 180)
            let rotatedBounds = rotatedBoundingSize(for: imageSize, radians: rotation)
            let scaleToFit = min(
                canvasSize.width / rotatedBounds.width,
                canvasSize.height / rotatedBounds.height
            )
            let finalScale = scaleToFit * scale
            let width = imageSize.width * finalScale
            let height = imageSize.height * finalScale

            PlayerLayerView(player: player)
                .frame(width: width, height: height)
                .rotationEffect(.degrees(rotationDegrees))
                .position(x: canvasSize.width / 2, y: canvasSize.height / 2)
        }
    }

    private func playbackButton(isCompact: Bool) -> some View {
        Button {
            isPlaying.toggle()
        } label: {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: isCompact ? 17 : 28, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: isCompact ? 42 : 62, height: isCompact ? 42 : 62)
                .background(.black.opacity(0.42), in: Circle())
                .overlay(
                    Circle()
                        .stroke(.white.opacity(0.18), lineWidth: 1)
                )
                .shadow(radius: 10)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isCompact ? .bottomTrailing : .center)
        .padding(isCompact ? 14 : 0)
        .accessibilityLabel(isPlaying ? "Pause preview" : "Play preview")
    }

    private func startPlaybackPositionSync() {
        guard playbackTimeObserver == nil else { return }

        playbackTimeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { time in
            syncFramePosition(for: time)
        }
    }

    private func stopPlaybackPositionSync() {
        guard let playbackTimeObserver else { return }
        player.removeTimeObserver(playbackTimeObserver)
        self.playbackTimeObserver = nil
    }

    private func syncFramePositionFromPlayer() {
        syncFramePosition(for: player.currentTime())
    }

    private func syncFramePosition(for time: CMTime) {
        let seconds = CMTimeGetSeconds(time)
        guard seconds.isFinite else { return }

        let duration: Double?
        if viewModel.selectedMediaKind == .video {
            duration = viewModel.selectedVideoDuration
        } else if viewModel.isLivePhoto {
            duration = viewModel.livePhotoDuration
        } else {
            duration = nil
        }

        guard let duration, duration > 0 else { return }

        let progress = min(1, max(0, seconds / duration))
        if viewModel.selectedMediaKind == .video {
            viewModel.videoFramePosition = progress
        } else if viewModel.isLivePhoto {
            viewModel.livePhotoKeyFramePosition = progress
        }
    }

    private func configurePlayer(for url: URL?) {
        guard playerURL != url else { return }

        playerURL = url
        isPlaying = false
        stopPlaybackPositionSync()
        player.pause()

        guard let url else {
            player.replaceCurrentItem(with: nil)
            return
        }

        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.actionAtItemEnd = .pause
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        uiView.playerLayer.player = player
    }
}

private final class PlayerContainerView: UIView {
    override static var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private struct GridOverlayView: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            Path { path in
                for index in 1...2 {
                    let x = size.width * CGFloat(index) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))

                    let y = size.height * CGFloat(index) / 3
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            }
            .stroke(.white.opacity(0.55), lineWidth: 1)
            .shadow(color: .black.opacity(0.35), radius: 1)
        }
    }

}
