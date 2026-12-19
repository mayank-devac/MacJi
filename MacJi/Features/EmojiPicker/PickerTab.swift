//
//  PickerTab.swift
//  MacJi
//
//  Created: 2026-11-27
//  The picker's tabs (Emoji, Symbols, Emoticons), what each one searches and shows, and the order
//  the mode button cycles through them.
//

import Foundation

/// Raw values are stored as the last tab used; never rename one.
enum PickerTab: String, CaseIterable, Identifiable, Sendable {
    case emoji, symbols, emoticons

    var id: Self { self }

    var title: String {
        switch self {
        case .emoji: PanelStrings.emojiTitle
        case .symbols: PanelStrings.symbolsTitle
        case .emoticons: PanelStrings.emoticonsTitle
        }
    }

    var searchPlaceholder: String {
        switch self {
        case .emoji: PickerStrings.searchPlaceholder
        case .symbols: PickerStrings.searchSymbolsPlaceholder
        case .emoticons: PickerStrings.searchEmoticonsPlaceholder
        }
    }

    /// Shown on the mode button left of the search field.
    var modeGlyph: String {
        switch self {
        case .emoji: "😀"
        case .symbols: "∑"
        case .emoticons: ":)"
        }
    }

    /// Emoticons are wide, so they list one per row.
    var columnCount: Int { self == .emoticons ? 1 : PickerMetrics.columnCount }

    /// The next (or previous) of `visible`, wrapping around. A tab that is not visible starts
    /// again from the first one.
    func step(in visible: [PickerTab], forward: Bool) -> PickerTab {
        guard let index = visible.firstIndex(of: self) else { return visible.first ?? self }
        let offset = forward ? 1 : visible.count - 1
        return visible[(index + offset) % visible.count]
    }
}
