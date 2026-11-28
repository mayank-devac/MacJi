//
//  CopiedBadge.swift
//  MacJi
//
//  Created: 2026-11-26
//  The "Copied 😀" capsule and the modifier that shows it briefly after each copy.
//  Ported from Octopus: octopus/UI/EmojiPicker/EmojiPickerComponents.swift, octopus/UI/EmojiPicker/EmojiPickerView.swift, octopus/UI/MacJi/MacJiView.swift
//

import SwiftUI

/// One successful copy. A new ID shows the badge again, even for the same glyph.
struct CopyReceipt: Equatable {
    let id = UUID()
    let glyph: Glyph
}

struct CopiedBadge: View {
    let glyph: Glyph

    var body: some View {
        HStack(spacing: EmojiUIMetrics.badgeSpacing) {
            Image(systemName: SymbolNames.copied).foregroundStyle(Palette.copiedCheck)
            Text(GlyphStrings.copied(glyph.text))
        }
        .font(.system(size: EmojiUIMetrics.badgeFontSize, weight: .medium))
        .padding(.horizontal, EmojiUIMetrics.badgeHorizontalPadding)
        .padding(.vertical, EmojiUIMetrics.badgeVerticalPadding)
        .background(Capsule().fill(.regularMaterial))
        .overlay(Capsule().strokeBorder(Palette.badgeStroke))
        .shadow(color: Palette.badgeShadow, radius: EmojiUIMetrics.badgeShadowRadius, y: EmojiUIMetrics.badgeShadowY)
        .padding(.bottom, EmojiUIMetrics.badgeBottomPadding)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .accessibilityElement(children: .combine)
    }
}

////////////////////
//// Timed badge
/// Each new receipt shows the badge and restarts its timer, so copying twice in a row never
/// hides the second badge early. No receipt hides any badge left from before.

private struct CopiedBadgeModifier: ViewModifier {
    let receipt: CopyReceipt?
    /// The copy being shown; nil while the badge is hidden.
    @State private var shown: CopyReceipt?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let shown { CopiedBadge(glyph: shown.glyph) }
            }
            .task(id: receipt?.id) { await flash() }
    }

    private func flash() async {
        guard let receipt else {
            shown = nil
            return
        }
        withAnimation(PanelMotion.badgeIn) { shown = receipt }
        guard (try? await Task.sleep(for: PanelMotion.badgeVisible)) != nil else { return }
        withAnimation(PanelMotion.badgeOut) { shown = nil }
    }
}

extension View {
    func copiedBadge(_ receipt: CopyReceipt?) -> some View {
        modifier(CopiedBadgeModifier(receipt: receipt))
    }
}

//// A cancelled sleep (newer copy) leaves the badge up for the newer task to manage.
//////////////////
