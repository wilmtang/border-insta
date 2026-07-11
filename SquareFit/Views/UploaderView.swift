// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI
import PhotosUI

struct UploaderView: View {
    @Bindable var viewModel: EditorViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        PhotosPicker(
            selection: $viewModel.selectedItem,
            matching: .any(of: [.images, .videos, .livePhotos])
        ) {
            VStack(spacing: 24) {
                ZStack {
                    if !reduceMotion {
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [.blue.opacity(0.3), .purple.opacity(0.3)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2
                            )
                            .frame(width: 100, height: 100)
                            .scaleEffect(isPulsing ? 1.2 : 1.0)
                            .opacity(isPulsing ? 0 : 1)
                    }

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.blue.opacity(0.15), .purple.opacity(0.15)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 80, height: 80)

                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 34))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.blue, .purple],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                }

                VStack(spacing: 8) {
                    Text("Upload Photo or Video")
                        .font(.title3)
                        .fontWeight(.semibold)

                    Text("Choose media from your library")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        }
        .glassPanel()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(
                .easeInOut(duration: 2)
                .repeatForever(autoreverses: false)
            ) {
                isPulsing = true
            }
        }
    }
}
