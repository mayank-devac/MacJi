//
//  ShortcutCaptureTests.swift
//  MacJiTests
//
//  Created: 2026-12-07
//  Recording a shortcut: modifier rule, Escape, save on release.
//

import AppKit
import Carbon.HIToolbox
import KeyboardShortcuts
import Testing
@testable import MacJi

struct ShortcutCaptureTests {
    private func press(_ keyCode: Int, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false) -> ShortcutCapture.Event {
        .press(.init(keyCode: UInt16(keyCode), modifiers: modifiers, isRepeat: isRepeat))
    }

    @Test func savesOnReleaseNotOnPress() {
        var capture = ShortcutCapture()
        let pressed = capture.send(press(kVK_Space, [.control, .option]))
        let otherRelease = capture.send(.release(keyCode: UInt16(kVK_ANSI_A)))
        let released = capture.send(.release(keyCode: UInt16(kVK_Space)))
        #expect(pressed == .none)
        #expect(otherRelease == .none)
        #expect(released == .save(KeyboardShortcuts.Shortcut(.space, modifiers: [.control, .option])))
        #expect(capture.state == .finished)
    }

    @Test func plainOrShiftOnlyKeysNeedAModifier() {
        var capture = ShortcutCapture()
        let plain = capture.send(press(kVK_ANSI_A))
        let shifted = capture.send(press(kVK_ANSI_A, .shift))
        #expect(plain == .needsModifier)
        #expect(shifted == .needsModifier)
        #expect(capture.state == .waiting)
    }

    @Test func functionKeyAloneIsAllowed() {
        var capture = ShortcutCapture()
        _ = capture.send(press(kVK_F5))
        #expect(capture.state == .holding(KeyboardShortcuts.Shortcut(.f5)))
    }

    @Test func escapeAloneCancels() {
        var capture = ShortcutCapture()
        let effect = capture.send(press(kVK_Escape))
        #expect(effect == .cancel)
        #expect(capture.state == .finished)
    }

    @Test func repeatsAndSecondKeysDoNotChangeTheHeldShortcut() {
        var capture = ShortcutCapture()
        _ = capture.send(press(kVK_ANSI_E, .command, isRepeat: true))
        #expect(capture.state == .waiting)
        _ = capture.send(press(kVK_ANSI_E, .command))
        _ = capture.send(press(kVK_ANSI_R, .command))
        #expect(capture.state == .holding(KeyboardShortcuts.Shortcut(.e, modifiers: .command)))
    }
}
