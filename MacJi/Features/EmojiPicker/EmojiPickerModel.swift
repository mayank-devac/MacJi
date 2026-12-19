//
//  EmojiPickerModel.swift
//  MacJi
//
//  Created: 2026-11-26
//  State for the picker: the tab (emoji, symbols, emoticons), search text across every visible
//  tab, the tab's category filter, keyboard selection, hover and copy feedback, and the groups
//  the grid draws.
//  Ported from Octopus: octopus/UI/EmojiPicker/EmojiPickerModel.swift
//

import AppKit

/// One grid cell. The group is part of the identity because a recent glyph also appears in
/// its own category.
struct PickerSlot: Hashable {
    let group: String
    let text: String
}

/// One titled block of the grid and the tab whose layout and footer it uses: a search lists the
/// other tabs' matches below the current tab's.
struct PickerGroup: Identifiable {
    let tab: PickerTab
    let title: String
    let glyphs: [Glyph]

    var id: String { title }
}

@MainActor
final class EmojiPickerModel: ObservableObject {
    @Published var query = "" { didSet { refreshGroups(selectFirst: true) } }
    @Published private var shownTab = PickerTab.emoji
    /// `nil` shows all categories. Each tab keeps its own filter.
    @Published var emojiCategory: EmojiCategory? { didSet { refreshGroups(selectFirst: true) } }
    @Published var symbolCategory: SymbolCategory? { didSet { refreshGroups(selectFirst: true) } }
    @Published var emoticonCategory: EmoticonCategory? { didSet { refreshGroups(selectFirst: true) } }
    @Published var hovered: Glyph?
    @Published var selection: PickerSlot?
    @Published private(set) var groups: [PickerGroup] = []
    @Published private(set) var lastCopy: CopyReceipt?
    /// Bumped on each open so the view refocuses the search field.
    @Published private(set) var openCount = 0
    /// Tabs turned on in Settings; the mode button hides when only Emoji is left.
    @Published private(set) var visibleTabs: [PickerTab] = [.emoji]

    /// Reported so the composition root can remember the last tab.
    var onTabChanged: (PickerTab) -> Void = { _ in }
    private let recents: GlyphRecents
    var library = GlyphLibrary.empty { didSet { refreshGroups(selectFirst: false) } }
    /// Your aliases' outputs, listed first in search results; empty while that is off.
    var aliases = AliasCatalog.empty { didSet { refreshGroups(selectFirst: false) } }

    init(recents: GlyphRecents) {
        self.recents = recents
    }

    /// Choosing a tab reports it, so it is remembered.
    var tab: PickerTab {
        get { shownTab }
        set {
            guard newValue != shownTab else { return }
            show(newValue)
            onTabChanged(newValue)
        }
    }

    var isSearching: Bool { !query.allSatisfy(\.isWhitespace) }

    var selectedGlyph: Glyph? {
        guard let selection else { return nil }
        return groups.first { $0.title == selection.group }?.glyphs.first { $0.text == selection.text }
    }

    /// The pointer wins over the keyboard so the footer names what is under it.
    var focusedGlyph: Glyph? { hovered ?? selectedGlyph }

    /// The tab the focused glyph came from, so the footer describes it in that tab's terms.
    var focusedTab: PickerTab {
        if let hovered { return groups.first { $0.glyphs.contains(hovered) }?.tab ?? tab }
        guard let selection else { return tab }
        return groups.first { $0.title == selection.group }?.tab ?? tab
    }

    /// "Type [x]" when the focused glyph is one of your alias outputs.
    var focusedSpelling: String? {
        focusedGlyph.flatMap { AliasGlyphs.spelling(of: $0, in: aliases) }
    }

    /// A hidden tab falls back to Emoji without reporting it, so the remembered tab comes back
    /// when its tab is turned on again.
    func setVisibleTabs(_ tabs: [PickerTab]) {
        visibleTabs = tabs
        guard tabs.contains(tab) else { return show(.emoji) }
        refreshGroups(selectFirst: false)
    }

    private func show(_ tab: PickerTab) {
        shownTab = tab
        refreshGroups(selectFirst: true)
    }

    /// Starts each open fresh: empty search, all categories, nothing selected, recents re-read.
    func prepareForOpen() {
        query = ""
        emojiCategory = nil
        symbolCategory = nil
        emoticonCategory = nil
        refreshGroups(selectFirst: true)
        hovered = nil
        lastCopy = nil
        openCount += 1
    }

    ////////////////////
    //// Keyboard actions
    /// Arrows move through the drawn rows, Tab cycles the tab's category filters, ⌘1–3 pick a
    // tab and Return copies the selection, falling back to the first glyph shown.

    func moveSelection(_ key: MenuKey) {
        selection = MenuGridNavigator.move(selection, key, in: Self.grid(for: groups))
    }

    func cycleCategory(forward: Bool) {
        switch tab {
        case .emoji: emojiCategory = EmojiCategory.cycle(emojiCategory, forward: forward)
        case .symbols: symbolCategory = SymbolCategory.cycle(symbolCategory, forward: forward)
        case .emoticons: emoticonCategory = EmoticonCategory.cycle(emoticonCategory, forward: forward)
        }
    }

    /// The mode button: a click moves to the next visible tab, Shift-click to the previous one.
    func cycleTab(forward: Bool) {
        tab = tab.step(in: visibleTabs, forward: forward)
    }

    /// The nth visible tab (0-based); out of range is ignored.
    func selectTab(at index: Int) {
        guard visibleTabs.indices.contains(index) else { return }
        tab = visibleTabs[index]
    }

    /// Returns false when there is nothing to copy or the clipboard refused it.
    func copySelection() -> Bool {
        guard let glyph = selectedGlyph ?? groups.first?.glyphs.first else { return false }
        return pick(glyph)
    }

    //// Selection follows search: typing selects the first match for Return.
    //////////////////

    /// Copies the glyph to the clipboard and records it as recently used.
    @discardableResult
    func pick(_ glyph: Glyph) -> Bool {
        guard GlyphClipboard.copy(glyph) else { return false }
        lastCopy = CopyReceipt(glyph: glyph)
        recents.record(glyph.text)
        refreshGroups(selectFirst: false)
        return true
    }

    /// Splits each group into rows of its tab's column count; groups never share a row.
    nonisolated static func grid(for groups: [PickerGroup]) -> [[PickerSlot]] {
        groups.flatMap { group in
            GlyphGrid.rows(of: group.glyphs.map { PickerSlot(group: group.title, text: $0.text) },
                           columns: group.tab.columnCount)
        }
    }

    ////////////////////
    //// Groups
    /// Browsing shows "Recently Used" (all categories only, like the system picker) and then the
    /// tab's categories. Searching shows one ranked "Best Matches" group for the current tab,
    /// shared with the inline panel's ranking, so the likeliest glyph is always first and
    /// selected; your matching alias outputs come before it. With all categories shown the search
    /// is universal: each other visible tab's best matches follow under that tab's name, so the
    // current tab stays on top. Recents are shared across tabs; each tab shows its own.

    private func refreshGroups(selectFirst: Bool) {
        let sections = switch tab {
        case .emoji: sections(in: library.emoji, category: emojiCategory)
        case .symbols: sections(in: library.symbols, category: symbolCategory)
        case .emoticons: sections(in: library.emoticons, category: emoticonCategory)
        }
        groups = sections.map { PickerGroup(tab: tab, title: $0.title, glyphs: $0.glyphs) } + otherTabMatches(excluding: Set(sections.flatMap(\.glyphs).map(\.text)))
        let slots = Self.grid(for: groups).joined()
        if selectFirst {
            selection = isSearching ? slots.first : nil
        } else if let selection, !slots.contains(selection) {
            self.selection = nil
        }
    }

    private func sections<Category>(in catalog: GlyphCatalog<Category>, category: Category?) -> [GlyphSection] {
        if isSearching {
            let mine = category == nil ? GlyphSearch.ranked(query, in: aliases, limit: Limits.aliasResults) : []
            let listed = Set(mine.map(\.text))
            let matches = GlyphSearch.ranked(query, in: catalog, category: category, limit: Limits.pickerResults)
                .filter { !listed.contains($0.text) }
            return [GlyphSection(title: PickerStrings.yourAliases, glyphs: mine),
                    GlyphSection(title: PickerStrings.searchResults, glyphs: matches)].filter { !$0.glyphs.isEmpty }
        }
        let recentGlyphs = category == nil ? Array(catalog.glyphs(for: recents.characters).prefix(Limits.recentsShown)) : []
        let recentGroup = recentGlyphs.isEmpty ? [] : [GlyphSection(title: PickerStrings.recentlyUsed, glyphs: recentGlyphs)]
        return recentGroup + catalog.sections(in: category)
    }

    /// A chosen category narrows the search to the current tab, so other tabs add nothing then.
    /// A glyph already listed above (one of your alias outputs) is not repeated.
    private func otherTabMatches(excluding listed: Set<String>) -> [PickerGroup] {
        guard isSearching, currentCategoryID == nil else { return [] }
        return visibleTabs.filter { $0 != tab }.compactMap { other in
            let matches = switch other {
            case .emoji: GlyphSearch.ranked(query, in: library.emoji, category: nil, limit: Limits.pickerOtherTabResults)
            case .symbols: GlyphSearch.ranked(query, in: library.symbols, category: nil, limit: Limits.pickerOtherTabResults)
            case .emoticons: GlyphSearch.ranked(query, in: library.emoticons, category: nil, limit: Limits.pickerOtherTabResults)
            }
            let glyphs = matches.filter { !listed.contains($0.text) }
            return glyphs.isEmpty ? nil : PickerGroup(tab: other, title: other.title, glyphs: glyphs)
        }
    }

    /// The current tab's category filter as one value; `nil` while every category shows.
    var currentCategoryID: String? {
        switch tab {
        case .emoji: emojiCategory?.rawValue
        case .symbols: symbolCategory?.rawValue
        case .emoticons: emoticonCategory?.rawValue
        }
    }

    //// Browsing starts with nothing selected so the first arrow key picks the first row.
    //////////////////
}
