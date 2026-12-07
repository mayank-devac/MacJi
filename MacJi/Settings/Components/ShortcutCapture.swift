//
//  ShortcutCapture.swift
//  MacJi
//
//  Created: 2026-12-07
//  Turns the keys pressed while recording into one shortcut, saved when its key is released.
//  Ported from Octopus: octopus/UI/KeyboardShortcuts/KeyboardShortcutRecorder.swift
//

import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts

////////////////////
//// Recording phases
/// One capture per recording: waiting for a key, then holding it until it is released, then
/// finished. The shortcut is saved on the release, so neither the press nor the release of a
/// shortcut another app owns ever reaches that app.
// Escape alone cancels. Key repeats and other keys while one is held change nothing.

struct ShortcutCapture {
    enum State: Equatable {
        case waiting
        case holding(KeyboardShortcuts.Shortcut)
        case finished
    }

    struct Key {
        let keyCode: UInt16
        let modifiers: NSEvent.ModifierFlags
        let isRepeat: Bool
    }

    enum Event {
        case press(Key)
        case release(keyCode: UInt16)
    }

    enum Effect: Equatable {
        case none
        case cancel
        case needsModifier
        case save(KeyboardShortcuts.Shortcut)
    }

    private(set) var state = State.waiting

    mutating func send(_ event: Event) -> Effect {
        switch (state, event) {
        case (.waiting, .press(let key)):
            return press(key)
        case (.holding(let shortcut), .release(let keyCode)) where Int(keyCode) == shortcut.carbonKeyCode:
            state = .finished
            return .save(shortcut)
        case (.waiting, .release), (.holding, .press), (.holding, .release), (.finished, _):
            return .none
        }
    }

    private mutating func press(_ key: Key) -> Effect {
        guard !key.isRepeat else { return .none }
        let modifiers = key.modifiers.intersection(Self.recordedModifiers)
        if Int(key.keyCode) == kVK_Escape, modifiers.isEmpty {
            state = .finished
            return .cancel
        }
        guard !modifiers.subtracting(.shift).isEmpty || Self.functionKeys.contains(Int(key.keyCode)) else {
            return .needsModifier
        }
        let shortcut = KeyboardShortcuts.Shortcut(KeyboardShortcuts.Key(rawValue: Int(key.keyCode)), modifiers: modifiers)
        state = .holding(shortcut)
        return .none
    }

    private static let recordedModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    private static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

//// The owner ends recording on `.cancel` and `.save`, and on its own for lost focus.
//////////////////
