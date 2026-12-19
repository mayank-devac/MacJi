//
//  EmojiPickerView.swift
//  MacJi
//
//  Created: 2026-11-26
//  The picker popover: mode button, search field and Settings button, category filters, a sectioned
//  emoji grid and a footer naming the selected or hovered emoji. Keyboard handling lives in
//  the controller; this view only reflects `model.selection`.
//  Ported from Octopus: octopus/UI/EmojiPicker/EmojiPickerView.swift
//

import SwiftUI

struct EmojiPickerView: View {
    @ObservedObject var model: EmojiPickerModel
    let onOpenSettings: () -> Void
    @FocusState private var searchFocused: Bool

    private var showsModeButton: Bool { model.visibleTabs.count > 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(PickerMetrics.outerPadding)
            categoryBar
                .padding(.horizontal, PickerMetrics.categoryBarHorizontalPadding)
                .padding(.bottom, PickerMetrics.categoryBarBottomPadding)
            Divider()
            grid
            Divider()
            footer
        }
        .frame(width: PickerMetrics.size.width, height: PickerMetrics.size.height)
        .onAppear { searchFocused = true }
        .onChange(of: model.openCount) { searchFocused = true }
    }

    private var header: some View {
        HStack(spacing: PickerMetrics.headerSpacing) {
            if showsModeButton {
                PickerModeButton(tab: model.tab, tabs: model.visibleTabs,
                                 onCycle: { model.cycleTab(forward: $0) },
                                 onSelect: { model.tab = $0 })
            }
            searchField
            EmojiPickerHeaderButton(symbol: SymbolNames.settings, title: MenuBarStrings.settings,
                                    action: onOpenSettings)
        }
    }

    ////////////////////
    //// Filters
    /// The mode button appears only when Symbols or Emoticons is on; ⌘1–3 pick a mode too.
    // Each mode has its own category bar and keeps its own filter.

    @ViewBuilder
    private var categoryBar: some View {
        switch model.tab {
        case .emoji: CategoryBar(selection: $model.emojiCategory, style: PickerMetrics.categoryBar)
        case .symbols: CategoryBar(selection: $model.symbolCategory, style: PickerMetrics.categoryBar)
        case .emoticons: CategoryBar(selection: $model.emoticonCategory, style: PickerMetrics.categoryBar)
        }
    }

    //////////////////

    ////////////////////
    //// Search field
    /// Focused on every open so typing searches at once; the clear button appears only with text.

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: PickerMetrics.searchCornerRadius, style: .continuous)
        return HStack(spacing: PickerMetrics.searchIconSpacing) {
            Image(systemName: SymbolNames.search)
                .foregroundStyle(.secondary)
            TextField(model.tab.searchPlaceholder, text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: PickerMetrics.searchFontSize))
                .focused($searchFocused)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: SymbolNames.clear)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(PickerStrings.clearSearch)
                .accessibilityLabel(PickerStrings.clearSearch)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, PickerMetrics.searchHorizontalPadding)
        .frame(height: PickerMetrics.searchHeight)
        .background(shape.fill(Palette.searchFill))
        .overlay(shape.strokeBorder(searchFocused ? Palette.searchFocusStroke : Palette.searchStroke))
        .animation(PanelMotion.nameReveal, value: model.query.isEmpty)
    }

    //////////////////

    ////////////////////
    //// Grid
    /// A new category starts at the top; arrow keys scroll the selection into view. Every row is a
    /// direct child of the lazy stack, identified by its first slot: `scrollTo` finds only those
    /// ids before a row is built, not a cell inside a nested lazy grid. Rows follow their group's
    /// tab, because a search can list emoticon rows below emoji cells.
    // Indicators are hidden: a legacy (always-visible) scroller would cover the last column.

    private var grid: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: PickerMetrics.gridSpacing) {
                    ForEach(model.groups) { group in
                        section(group)
                    }
                }
                .padding(.horizontal, PickerMetrics.gridHorizontalPadding)
                .padding(.bottom, PickerMetrics.gridBottomPadding)
            }
            .scrollIndicators(.never)
            .id(PickerGridID(tab: model.tab, filter: model.currentCategoryID))
            .onChange(of: model.selection) { _, slot in
                guard let slot, let row = EmojiPickerModel.grid(for: model.groups).first(where: { $0.contains(slot) }),
                      let rowID = row.first else { return }
                proxy.scrollTo(rowID)
            }
        }
        .overlay {
            if model.groups.isEmpty { emptyState }
        }
        .copiedBadge(model.lastCopy)
    }

    //////////////////

    private func section(_ group: PickerGroup) -> some View {
        Section {
            ForEach(PickerGridRow.rows(of: group)) { row in
                HStack(spacing: PickerMetrics.gridSpacing) {
                    ForEach(row.glyphs) { glyph in
                        let slot = PickerSlot(group: group.title, text: glyph.text)
                        cell(for: glyph, in: group.tab, isSelected: model.selection == slot) {
                            model.selection = slot
                            model.pick(glyph)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    // A short last row keeps the columns of the rows above it.
                    ForEach(row.glyphs.count..<group.tab.columnCount, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
        } header: {
            // Unpinned and transparent so it sits on the popover material, not a grey bar.
            Text(group.title)
                .font(.system(size: PickerMetrics.sectionTitleFontSize, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, PickerMetrics.sectionTitleLeading)
                .padding(.top, PickerMetrics.sectionTitleTop)
                .padding(.bottom, PickerMetrics.sectionTitleBottom)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Emoticons are wide, so they list one per row.
    @ViewBuilder
    private func cell(for glyph: Glyph, in tab: PickerTab, isSelected: Bool, onPick: @escaping () -> Void) -> some View {
        if tab == .emoticons {
            GlyphRow(glyph: glyph, isSelected: isSelected, hovered: $model.hovered, onPick: onPick)
        } else {
            GlyphCell(glyph: glyph, isSelected: isSelected, hovered: $model.hovered, onPick: onPick)
        }
    }

    private var emptyState: some View {
        VStack(spacing: EmojiUIMetrics.emptyStateSpacing) {
            Text(PickerStrings.noResults).foregroundStyle(.secondary)
            Text(PickerStrings.noResultsHint)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    ////////////////////
    //// Footer
    /// Names the hovered or selected glyph with its emoji alias or a symbol's code point; short
    // keycaps keep it on one line and the tooltip spells out every key.

    private var footer: some View {
        HStack(spacing: PickerMetrics.footerSpacing) {
            if let glyph = model.focusedGlyph {
                if model.focusedTab != .emoticons {
                    Text(glyph.text).font(.system(size: PickerMetrics.footerEmojiSize))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(glyph.displayName)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let detail = footerDetail(for: glyph) {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            Spacer(minLength: PickerMetrics.footerSpacing)
            HStack(spacing: PickerMetrics.keyHintSpacing) {
                KeyHint(key: KeycapStrings.returnKey, label: PickerStrings.copy)
                KeyHint(key: KeycapStrings.tab, label: PickerStrings.filter)
                KeyHint(key: KeycapStrings.escape)
            }
            .fixedSize()
            .help(PickerStrings.keyHelp)
        }
        .font(.callout)
        .padding(.horizontal, PickerMetrics.footerHorizontalPadding)
        .frame(height: PickerMetrics.footerHeight)
    }

    private func footerDetail(for glyph: Glyph) -> String? {
        if let spelling = model.focusedSpelling { return AliasStrings.typeHint(spelling) }
        return switch model.focusedTab {
        case .emoji: glyph.aliases.first.map(PickerStrings.alias)
        case .symbols: PanelStrings.codePoints(of: glyph.text)
        case .emoticons: glyph.text
        }
    }

    //////////////////
}

/// Identity of the grid's scroll position: a new tab or filter scrolls back to the top.
private struct PickerGridID: Hashable {
    let tab: PickerTab
    let filter: String?
}

/// One drawn row of a group, identified by its first slot so `scrollTo` can reach it unbuilt.
private struct PickerGridRow: Identifiable {
    let id: PickerSlot
    let glyphs: [Glyph]

    static func rows(of group: PickerGroup) -> [PickerGridRow] {
        GlyphGrid.rows(of: group.glyphs, columns: group.tab.columnCount).compactMap { glyphs in
            glyphs.first.map { PickerGridRow(id: PickerSlot(group: group.title, text: $0.text), glyphs: glyphs) }
        }
    }
}
