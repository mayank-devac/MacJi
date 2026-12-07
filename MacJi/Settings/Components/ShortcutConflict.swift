//
//  ShortcutConflict.swift
//  MacJi
//
//  Created: 2026-12-07
//  Finds who already uses a shortcut: MacJi's own menu, macOS, or another app.
//  Ported from Octopus: octopus/UI/KeyboardShortcuts/KeyboardShortcutRecorder.swift
//

import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts

////////////////////
//// Who owns this shortcut
/// MacJi's menu and macOS's own shortcuts are read directly. Another app's global hotkey
/// cannot be listed, so MacJi tries to register the shortcut exclusively for a moment:
/// Carbon refuses that when another process already holds it.
// MacJi's own hotkeys are unregistered while recording, so they never count as another app.

enum ShortcutConflict: Equatable {
    case menuItem(String)
    case system
    case otherApp

    @MainActor
    static func find(for shortcut: KeyboardShortcuts.Shortcut) -> ShortcutConflict? {
        if let title = menuItemTitle(using: shortcut) { return .menuItem(title) }
        if shortcut.isTakenBySystem { return .system }
        if isHeldByAnotherApp(shortcut) { return .otherApp }
        return nil
    }

    var message: String {
        switch self {
        case .menuItem(let title): String(format: SettingsStrings.shortcutTakenByMenu, title)
        case .system: SettingsStrings.shortcutTakenBySystem
        case .otherApp: SettingsStrings.shortcutTakenByOtherApp
        }
    }

    private static func isHeldByAnotherApp(_ shortcut: KeyboardShortcuts.Shortcut) -> Bool {
        var hotKey: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(shortcut.carbonKeyCode), UInt32(shortcut.carbonModifiers),
            EventHotKeyID(signature: probeSignature, id: 0), GetEventDispatcherTarget(),
            OptionBits(kEventHotKeyExclusive), &hotKey)
        if let hotKey { UnregisterEventHotKey(hotKey) }
        return status == eventHotKeyExistsErr
    }

    @MainActor
    private static func menuItemTitle(using shortcut: KeyboardShortcuts.Shortcut) -> String? {
        guard let menu = NSApp.mainMenu, let equivalent = shortcut.nsMenuItemKeyEquivalent else { return nil }
        return menuItemTitle(in: menu, equivalent: equivalent.lowercased(), modifiers: shortcut.modifiers)
    }

    @MainActor
    private static func menuItemTitle(in menu: NSMenu, equivalent: String, modifiers: NSEvent.ModifierFlags) -> String? {
        for item in menu.items {
            if let submenu = item.submenu, let title = menuItemTitle(in: submenu, equivalent: equivalent, modifiers: modifiers) {
                return title
            }
            guard !item.keyEquivalent.isEmpty else { continue }
            var itemModifiers = item.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift])
            if item.keyEquivalent != item.keyEquivalent.lowercased() { itemModifiers.insert(.shift) }
            if item.keyEquivalent.lowercased() == equivalent, itemModifiers == modifiers { return item.title }
        }
        return nil
    }

    /// "MJcf": tags the throwaway registration; it never stays registered.
    private static let probeSignature: OSType = 0x4D4A_6366
}

//// A conflict is shown as a warning; the shortcut is still saved.
//////////////////
