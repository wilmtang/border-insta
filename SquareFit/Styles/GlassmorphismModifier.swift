// Copyright (C) 2026 SquareFit contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import SwiftUI

// MARK: - Glass Panel Modifier

struct GlassPanel: ViewModifier {
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        colorScheme == .dark
                            ? Color.white.opacity(0.08)
                            : Color.white.opacity(0.6),
                        lineWidth: 0.5
                    )
            )
            .shadow(
                color: colorScheme == .dark
                    ? .black.opacity(0.3)
                    : .black.opacity(0.06),
                radius: 20, x: 0, y: 10
            )
    }
}

// MARK: - Glass Card (smaller radius)

struct GlassCard: ViewModifier {
    @Environment(\.colorScheme) var colorScheme

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        colorScheme == .dark
                            ? Color.white.opacity(0.08)
                            : Color.white.opacity(0.5),
                        lineWidth: 0.5
                    )
            )
            .shadow(
                color: colorScheme == .dark
                    ? .black.opacity(0.2)
                    : .black.opacity(0.04),
                radius: 12, x: 0, y: 6
            )
    }
}

// MARK: - View Extensions

extension View {
    func glassPanel() -> some View {
        self.modifier(GlassPanel())
    }

    func glassCard() -> some View {
        self.modifier(GlassCard())
    }
}
