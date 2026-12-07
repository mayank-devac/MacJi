//
//  EmojiPickerSection.swift
//  MacJi
//
//  Created: 2026-11-26
//  The global picker shortcut: a recorder plus Reset to Default, and a warning when the
//  shortcut can't be used.
//

import KeyboardShortcuts
import SwiftUI

struct EmojiPickerSection: View {
    @Binding var showsSymbols: Bool
    @Binding var showsEmoticons: Bool
    @State private var isDefault = Self.shortcutIsDefault
    @State private var message: String?

    var body: some View {
        Section {
            LabeledContent(SettingsStrings.shortcutLabel) {
                HStack {
                    ShortcutRecorder(name: .showEmojiPicker) {
                        isDefault = Self.shortcutIsDefault
                    } onMessage: { message = $0 }
                    .frame(width: SettingsMetrics.shortcutFieldWidth)
                    Button(SettingsStrings.resetShortcut) {
                        KeyboardShortcuts.reset(.showEmojiPicker)
                        isDefault = Self.shortcutIsDefault
                        message = nil
                    }
                    .disabled(isDefault)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if let message {
                SettingsHint(text: message, symbol: SymbolNames.attention, tint: Palette.attention)
            }
            Toggle(SettingsStrings.pickerSymbolsTab, isOn: $showsSymbols)
            Toggle(SettingsStrings.pickerEmoticonsTab, isOn: $showsEmoticons)
        } header: {
            Text(SettingsStrings.pickerHeader)
        } footer: {
            Text(SettingsStrings.pickerFooter).foregroundStyle(.secondary)
        }
    }

    private static var shortcutIsDefault: Bool {
        KeyboardShortcuts.getShortcut(for: .showEmojiPicker) == KeyboardShortcuts.Name.showEmojiPicker.initialShortcut
    }
}
