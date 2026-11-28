//
//  InlinePanelModel.swift
//  MacJi
//
//  Created: 2026-11-26
//  What the inline panel lists: one state machine over the open search, its ranked results, the
//  category filter, keyboard selection, hover and copy feedback, plus the current presentation.
//  Ported from Octopus: octopus/UI/MacJi/MacJiModel.swift
//

import SwiftUI

@MainActor
final class InlinePanelModel: ObservableObject {
    /// What opened the panel.
    enum Search: Equatable {
        /// A trigger and its term, like "::roc".
        case triggered(TriggerTracker.Query)
        /// An emoticon autocomplete run like "^_", which is also its own term.
        case suggested(String)

        var kind: InlinePanelKind {
            switch self {
            case .triggered(let query): query.kind
            case .suggested: .emoticons
            }
        }

        /// Shown in the header and deleted on insert.
        var typed: String {
            switch self {
            case .triggered(let query): query.trigger + query.term
            case .suggested(let run): run
            }
        }

        var term: String {
            switch self {
            case .triggered(let query): query.term
            case .suggested(let run): run
            }
        }

        var isSuggestion: Bool {
            if case .suggested = self { true } else { false }
        }
    }

    /// The category filter. One case at a time, so two panels' filters can never both be set.
    enum Filter: Equatable {
        case all
        case symbols(SymbolCategory)
        case emoticons(EmoticonCategory)

        var symbolCategory: SymbolCategory? {
            if case .symbols(let category) = self { category } else { nil }
        }

        var emoticonCategory: EmoticonCategory? {
            if case .emoticons(let category) = self { category } else { nil }
        }

        func applies(to kind: InlinePanelKind) -> Bool {
            switch self {
            case .all: true
            case .symbols: kind == .symbols
            case .emoticons: kind == .emoticons
            }
        }

        /// The next or previous filter of that panel; the emoji panel has none.
        func cycled(in kind: InlinePanelKind, forward: Bool) -> Filter {
            switch kind {
            case .emoji: .all
            case .symbols: SymbolCategory.cycle(symbolCategory, forward: forward).map(Filter.symbols) ?? .all
            case .emoticons: EmoticonCategory.cycle(emoticonCategory, forward: forward).map(Filter.emoticons) ?? .all
            }
        }
    }

    /// An open search and what it shows.
    struct Listing: Equatable {
        let search: Search
        let filter: Filter
        let results: [Glyph]
        /// The selected glyph's text; the first result after each new term or filter.
        var selection: String?
        var hovered: Glyph?
        var copy: CopyReceipt?
    }

    enum State: Equatable {
        case empty
        case listing(Listing)
    }

    enum Event {
        /// A new presentation starts empty. `growsFrom` is the card corner nearest the caret.
        case presented(growsFrom: UnitPoint, useCounts: [String: Int])
        case searched(Search)
        case filtered(Filter)
        case cycledFilter(forward: Bool)
        case moved(MenuKey)
        case hovered(Glyph?)
        case copied(Glyph)
        /// The panel has faded out.
        case dismissed
    }

    @Published private(set) var state = State.empty
    /// Bumped on each open so the view replays its appear animation.
    @Published private(set) var presentationID = 0
    /// The appear animation grows out of this corner.
    @Published private(set) var growsFrom = UnitPoint.topLeading

    var library = GlyphLibrary.empty
    /// Your aliases' outputs, listed first when they match the term; empty while that is off.
    var aliases = AliasCatalog.empty
    /// Set on each open; empty while frequency ranking is off.
    private var useCounts: [String: Int] = [:]

    ////////////////////
    //// Reading the state

    private var listing: Listing? {
        if case .listing(let listing) = state { listing } else { nil }
    }

    var search: Search? { listing?.search }
    var results: [Glyph] { listing?.results ?? [] }
    var filter: Filter { listing?.filter ?? .all }
    var selection: String? { listing?.selection }
    var lastCopy: CopyReceipt? { listing?.copy }
    var kind: InlinePanelKind { search?.kind ?? .emoji }

    var hovered: Glyph? {
        get { listing?.hovered }
        set { send(.hovered(newValue)) }
    }

    var symbolCategory: SymbolCategory? {
        get { filter.symbolCategory }
        set { send(.filtered(newValue.map(Filter.symbols) ?? .all)) }
    }

    var emoticonCategory: EmoticonCategory? {
        get { filter.emoticonCategory }
        set { send(.filtered(newValue.map(Filter.emoticons) ?? .all)) }
    }

    /// Emoticons are wide, so they list one per row.
    var columnCount: Int { kind == .emoticons ? 1 : PanelMetrics.columnCount }

    var selectedGlyph: Glyph? {
        results.first { $0.text == selection }
    }

    /// The pointer wins over the keyboard so the shown name matches what is under it.
    var focusedGlyph: Glyph? {
        hovered ?? selectedGlyph
    }

    /// "Type [x]" when the focused glyph is one of your alias outputs.
    var focusedSpelling: String? {
        focusedGlyph.flatMap { AliasGlyphs.spelling(of: $0, in: aliases) }
    }

    /// What Return and Shift-Return act on: the selection, else the first result.
    var chosenGlyph: Glyph? {
        selectedGlyph ?? results.first
    }

    //////////////////

    ////////////////////
    //// Transitions
    /// Every change goes through here. The hosting view stays alive between presentations, so
    /// both ends of one reset the state explicitly.
    // Switching panels mid-session (typing another trigger) clears the filter.

    func send(_ event: Event) {
        switch (state, event) {
        case (_, .presented(let anchor, let counts)):
            state = .empty
            growsFrom = anchor
            useCounts = counts
            presentationID += 1
        case (_, .dismissed):
            state = .empty
        case (.empty, .searched(let search)):
            list(search, filter: .all, keeping: nil)
        case (.listing(let current), .searched(let search)):
            guard search != current.search else { return }
            list(search, filter: search.kind == current.search.kind ? current.filter : .all, keeping: current.copy)
        case (.listing(let current), .filtered(let filter)):
            guard filter != current.filter, filter.applies(to: current.search.kind) else { return }
            list(current.search, filter: filter, keeping: current.copy)
        case (.listing(let current), .cycledFilter(let forward)):
            send(.filtered(current.filter.cycled(in: current.search.kind, forward: forward)))
        case (.listing(var next), .moved(let key)):
            let rows = GlyphGrid.rows(of: next.results.map(\.text), columns: columnCount)
            next.selection = MenuGridNavigator.move(next.selection, key, in: rows)
            state = .listing(next)
        case (.listing(var next), .hovered(let glyph)):
            next.hovered = glyph
            state = .listing(next)
        case (.listing(var next), .copied(let glyph)):
            next.copy = CopyReceipt(glyph: glyph)
            state = .listing(next)
        case (.empty, .filtered), (.empty, .cycledFilter), (.empty, .moved), (.empty, .hovered), (.empty, .copied):
            Log.inlinePanel.debug("Ignored a panel event with nothing listed")
        }
    }

    private func list(_ search: Search, filter: Filter, keeping copy: CopyReceipt?) {
        let found = results(for: search, filter: filter)
        state = .listing(Listing(search: search, filter: filter, results: found, selection: found.first?.text, copy: copy))
    }

    //////////////////

    /// Returns false when the clipboard refused the text.
    func copy(_ glyph: Glyph) -> Bool {
        guard GlyphClipboard.copy(glyph) else { return false }
        send(.copied(glyph))
        return true
    }

    ////////////////////
    //// Results
    /// Each panel searches its own catalog; the symbol and emoticon panels honour their filter.
    /// Autocomplete lists the emoticons that start with what was typed, used ones first.
    // Your alias outputs that match the term come first, unless a filter or autocomplete is on.

    private func results(for search: Search, filter: Filter) -> [Glyph] {
        let found = panelResults(for: search, filter: filter)
        let showsAliases = !search.isSuggestion && filter == .all
        let mine = showsAliases ? GlyphSearch.ranked(search.term, in: aliases, useCounts: useCounts, limit: Limits.aliasResults) : []
        return Array(AliasGlyphs.merge(mine, before: found).prefix(Limits.inlineResults))
    }

    private func panelResults(for search: Search, filter: Filter) -> [Glyph] {
        let limit = Limits.inlineResults
        switch search.kind {
        case .emoji:
            return GlyphSearch.ranked(search.term, in: library.emoji, useCounts: useCounts, limit: limit)
        case .symbols:
            return GlyphSearch.ranked(search.term, in: library.symbols, category: filter.symbolCategory,
                                      useCounts: useCounts, limit: limit)
        case .emoticons where search.isSuggestion:
            return GlyphSearch.starting(with: search.term, in: library.emoticons, category: filter.emoticonCategory,
                                        useCounts: useCounts, limit: limit)
        case .emoticons:
            return GlyphSearch.ranked(search.term, in: library.emoticons, category: filter.emoticonCategory,
                                      useCounts: useCounts, limit: limit)
        }
    }

    //////////////////
}
