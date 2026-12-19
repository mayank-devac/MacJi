//
//  EmojiPickerTests.swift
//  MacJiTests
//
//  Created: 2026-11-26
//  Picker grid rows, key mapping, the ranked search group and the open/close session.
//  Ported from Octopus: octopusTests/EmojiPickerTests.swift
//

import AppKit
import Testing
@testable import MacJi

struct EmojiPickerTests {
    private let catalog = EmojiCatalog(glyphs: [
        Glyph(text: "😍", description: "smiling face with heart-eyes", category: "Smileys & Emotion",
              aliases: ["heart_eyes"], tags: ["love"]),
        Glyph(text: "❤️", description: "red heart", category: "Smileys & Emotion", aliases: ["heart"], tags: ["love"]),
        Glyph(text: "🐶", description: "dog face", category: "Animals & Nature", aliases: ["dog"], tags: ["pet"]),
    ])

    @Test func gridRowsFollowEachGroupsTabAndNeverMixGroups() {
        let groups = catalog.sections()
        let asEmoticons = groups.map { PickerGroup(tab: .emoticons, title: $0.title, glyphs: $0.glyphs) }
        let asEmoji = groups.map { PickerGroup(tab: .emoji, title: $0.title, glyphs: $0.glyphs) }
        #expect(EmojiPickerModel.grid(for: asEmoticons).map { $0.map(\.text) } == [["😍"], ["❤️"], ["🐶"]])
        #expect(EmojiPickerModel.grid(for: asEmoji).map(\.count) == [2, 1])
    }

    @Test func focusIsHandedBackOnceAndAClosingIconClickDoesNotReopen() {
        let closedAt = Date(timeIntervalSinceReferenceDate: 0)
        var session = PickerSession.closed(at: .distantPast)
        session.send(.opened(over: .current))
        let handedBack = session.send(.handedBackFocus)
        let again = session.send(.handedBackFocus)
        #expect(handedBack == .current)
        #expect(again == nil)

        session.send(.opened(over: .current))
        session.send(.keptFocus)
        let afterSettings = session.send(.handedBackFocus)
        #expect(afterSettings == nil)

        session.send(.didClose(at: closedAt))
        #expect(!session.allowsReopenByIconClick(at: closedAt.addingTimeInterval(0.1)))
        #expect(session.allowsReopenByIconClick(at: closedAt.addingTimeInterval(1)))
    }

    @Test func keysMapToPickerActionsAndLeaveTypingToSearch() {
        #expect(EmojiPickerKeyAction(keyCode: 125, modifiers: []) == .move(.down))
        #expect(EmojiPickerKeyAction(keyCode: 123, modifiers: .option) == nil)
        #expect(EmojiPickerKeyAction(keyCode: 36, modifiers: []) == .copy(keepOpen: false))
        #expect(EmojiPickerKeyAction(keyCode: 36, modifiers: .option) == .copy(keepOpen: true))
        #expect(EmojiPickerKeyAction(keyCode: 48, modifiers: .shift) == .previousCategory)
        #expect(EmojiPickerKeyAction(keyCode: 53, modifiers: []) == .cancel)
        #expect(EmojiPickerKeyAction(keyCode: 0, modifiers: []) == nil)
        #expect(EmojiPickerKeyAction(keyCode: 19, modifiers: .command) == .selectTab(1))
        #expect(EmojiPickerKeyAction(keyCode: 19, modifiers: []) == nil)
    }

    @Test func modeButtonCyclesVisibleModesBothWaysAndWraps() {
        let all: [PickerTab] = [.emoji, .symbols, .emoticons]
        #expect(PickerTab.emoji.step(in: all, forward: true) == .symbols)
        #expect(PickerTab.emoticons.step(in: all, forward: true) == .emoji)
        #expect(PickerTab.emoji.step(in: all, forward: false) == .emoticons)
        #expect(PickerTab.emoji.step(in: [.emoji, .emoticons], forward: true) == .emoticons)
        #expect(PickerTab.symbols.step(in: [.emoji, .emoticons], forward: true) == .emoji)
        #expect(PickerTab.emoji.step(in: [.emoji], forward: true) == .emoji)
    }

    @MainActor
    @Test func eachTabShowsOnlyItsOwnRecentsAndHiddenTabsFallBack() throws {
        let defaults = try #require(UserDefaults(suiteName: "macji.tests.picker.\(UUID().uuidString)"))
        let recents = GlyphRecents(defaults: defaults)
        recents.record("❤️")
        recents.record("→")
        let symbols = SymbolCatalog(glyphs: [
            Glyph(text: "→", description: "rightwards arrow", category: SymbolCategory.arrows.rawValue, aliases: ["rarr"], tags: []),
        ])
        let model = EmojiPickerModel(recents: recents)
        model.library = GlyphLibrary(emoji: catalog, symbols: symbols, emoticons: .empty)
        model.setVisibleTabs([.emoji, .symbols])
        model.prepareForOpen()
        #expect(model.groups.first?.glyphs.map(\.text) == ["❤️"])
        model.selectTab(at: 1)
        #expect(model.tab == .symbols)
        #expect(model.groups.first?.glyphs.map(\.text) == ["→"])
        model.selectTab(at: 2)
        #expect(model.tab == .symbols)
        model.setVisibleTabs([.emoji])
        #expect(model.tab == .emoji)
    }

    @MainActor
    @Test func searchShowsOneRankedGroupWithTheBestMatchSelected() throws {
        let defaults = try #require(UserDefaults(suiteName: "macji.tests.picker.\(UUID().uuidString)"))
        let model = EmojiPickerModel(recents: GlyphRecents(defaults: defaults))
        model.library = GlyphLibrary(emoji: catalog, symbols: .empty, emoticons: .empty)
        model.query = "heart"
        #expect(model.groups.map(\.title) == [PickerStrings.searchResults])
        #expect(model.groups.first?.glyphs.map(\.text) == ["❤️", "😍"])
        #expect(model.selectedGlyph?.text == "❤️")
        model.aliases = AliasGlyphs.catalog(from: [
            TextAlias(id: "custom-1", texts: ["<3<3"], replacements: ["💕", "❤️"], group: .emoji, boundary: .afterSpace, name: "Heart pair"),
        ])
        #expect(model.groups.map(\.title) == [PickerStrings.yourAliases, PickerStrings.searchResults])
        #expect(model.groups.map { $0.glyphs.map(\.text) } == [["💕", "❤️"], ["😍"]])
    }

    @MainActor
    @Test func searchCoversEveryVisibleTabWithTheCurrentTabOnTop() throws {
        let defaults = try #require(UserDefaults(suiteName: "macji.tests.picker.\(UUID().uuidString)"))
        let symbols = SymbolCatalog(glyphs: [
            Glyph(text: "♥", description: "black heart suit", category: SymbolCategory.arrows.rawValue, aliases: ["heart"], tags: []),
        ])
        let emoticons = EmoticonCatalog(glyphs: [
            Glyph(text: "<3", description: "heart", category: EmoticonCategory.love.rawValue, aliases: ["heart"], tags: []),
        ])
        let model = EmojiPickerModel(recents: GlyphRecents(defaults: defaults))
        model.library = GlyphLibrary(emoji: catalog, symbols: symbols, emoticons: emoticons)
        model.setVisibleTabs([.emoji, .symbols, .emoticons])
        model.selectTab(at: 1)
        model.query = "heart"
        #expect(model.groups.map(\.tab) == [.symbols, .emoji, .emoticons])
        #expect(model.groups.map(\.title) == [PickerStrings.searchResults, PickerTab.emoji.title, PickerTab.emoticons.title])
        #expect(model.selectedGlyph?.text == "♥")
        model.symbolCategory = .arrows
        #expect(model.groups.map(\.tab) == [.symbols])
        model.symbolCategory = nil
        model.setVisibleTabs([.emoji, .symbols])
        #expect(model.groups.map(\.tab) == [.symbols, .emoji])
    }
}
