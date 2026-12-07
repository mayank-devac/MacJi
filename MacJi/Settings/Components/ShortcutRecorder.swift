//
//  ShortcutRecorder.swift
//  MacJi
//
//  Created: 2026-12-07
//  Records the picker shortcut through an event tap, so a shortcut another app owns is caught,
//  not triggered.
//  Ported from Octopus: octopus/UI/KeyboardShortcuts/KeyboardShortcutRecorder.swift
//

import AppKit
import KeyboardShortcuts
import SwiftUI

struct ShortcutRecorder: NSViewRepresentable {
    let name: KeyboardShortcuts.Name
    /// The stored shortcut changed (recorded or cleared).
    var onChange: () -> Void
    /// A warning to show under the field, or nil to hide it.
    var onMessage: (String?) -> Void

    func makeNSView(context: Context) -> Control {
        Control(name: name, onChange: onChange, onMessage: onMessage)
    }

    func updateNSView(_ control: Control, context: Context) {
        control.onChange = onChange
        control.onMessage = onMessage
        control.refresh()
    }

    static func dismantleNSView(_ control: Control, coordinator: ()) {
        control.finishRecording()
    }

    @MainActor
    final class Control: NSStackView {
        /// Recording must also work when macOS keyboard navigation is off.
        private final class RecordButton: NSButton {
            override var acceptsFirstResponder: Bool { true }
        }

        /// Everything one recording owns; it lives and dies with the recording.
        private struct Session {
            var capture = ShortcutCapture()
            let tap: (port: CFMachPort, source: CFRunLoopSource)?
            let monitor: Any?
            let focusObserver: NSObjectProtocol
            let hotKeysWereEnabled: Bool
        }

        private enum Recording {
            case off
            case on(Session)
        }

        private let name: KeyboardShortcuts.Name
        private let recordButton = RecordButton(title: "", target: nil, action: nil)
        private let clearButton = NSButton()
        private var recording = Recording.off
        var onChange: () -> Void
        var onMessage: (String?) -> Void

        init(name: KeyboardShortcuts.Name, onChange: @escaping () -> Void, onMessage: @escaping (String?) -> Void) {
            self.name = name
            self.onChange = onChange
            self.onMessage = onMessage
            super.init(frame: .zero)
            orientation = .horizontal
            distribution = .fill
            spacing = SettingsMetrics.shortcutButtonSpacing
            recordButton.bezelStyle = .rounded
            recordButton.target = self
            recordButton.action = #selector(toggleRecording)
            recordButton.toolTip = SettingsStrings.recordShortcutHelp
            recordButton.setContentHuggingPriority(.defaultLow, for: .horizontal)
            recordButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            clearButton.image = NSImage(systemSymbolName: SymbolNames.clear, accessibilityDescription: SettingsStrings.clearShortcut)
            clearButton.isBordered = false
            clearButton.target = self
            clearButton.action = #selector(clearShortcut)
            clearButton.toolTip = SettingsStrings.clearShortcut
            clearButton.widthAnchor.constraint(equalToConstant: SettingsMetrics.shortcutClearWidth).isActive = true
            addArrangedSubview(recordButton)
            addArrangedSubview(clearButton)
            refresh()
        }

        required init?(coder: NSCoder) { nil }

        ////////////////////
        //// Start and finish recording
        /// MacJi's own hotkeys are switched off while recording, so pressing the current shortcut
        /// records it instead of opening the picker. With Accessibility granted an event tap takes
        /// every key before any app or global hotkey sees it; without it only keys sent to the
        /// Settings window can be recorded.
        // A click anywhere outside this control, or Settings losing focus, ends the recording.

        @objc private func toggleRecording() {
            if case .on = recording { cancel(); return }
            guard let window, window.makeFirstResponder(recordButton) else { return }
            onMessage(nil)
            let hotKeysWereEnabled = KeyboardShortcuts.isEnabled
            KeyboardShortcuts.isEnabled = false
            let tap = installTap()
            let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                let consumed = MainActor.assumeIsolated { self?.consumesLocal(event) ?? false }
                return consumed ? nil : event
            }
            let focusObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.cancel(message: SettingsStrings.recordingLostFocus) }
            }
            recording = .on(Session(tap: tap, monitor: monitor, focusObserver: focusObserver, hotKeysWereEnabled: hotKeysWereEnabled))
            refresh()
        }

        func finishRecording() {
            guard case .on(let session) = recording else { return }
            recording = .off
            if let tap = session.tap {
                EventTapPermissionWatch.shared.tapRemoved(by: self)
                CGEvent.tapEnable(tap: tap.port, enable: false)
                CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
                CFMachPortInvalidate(tap.port)
            }
            if let monitor = session.monitor { NSEvent.removeMonitor(monitor) }
            NotificationCenter.default.removeObserver(session.focusObserver)
            KeyboardShortcuts.isEnabled = session.hotKeysWereEnabled
            refresh()
        }

        /// Ends a recording that saved nothing; its hint (nil clears it) replaces the needs-modifier one.
        private func cancel(message: String? = nil) {
            guard case .on = recording else { return }
            finishRecording()
            onMessage(message)
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow !== window { finishRecording() }
            super.viewWillMove(toWindow: newWindow)
        }

        //////////////////

        ////////////////////
        //// Event tap
        /// The tap is removed as soon as recording ends, and it registers with
        /// EventTapPermissionWatch so a revoked grant can never leave it blocking keys.
        // macOS disabling the tap ends the recording instead of re-enabling it.

        private func installTap() -> (port: CFMachPort, source: CFRunLoopSource)? {
            guard AXIsProcessTrusted() else { return nil }
            let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
            guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    let consume = MainActor.assumeIsolated {
                        Unmanaged<Control>.fromOpaque(context).takeUnretainedValue().shouldConsume(type, event: event)
                    }
                    return consume ? nil : Unmanaged.passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
                Log.settings.error("Shortcut recording tap could not be created")
                return nil
            }
            guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
                CFMachPortInvalidate(port)
                return nil
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            EventTapPermissionWatch.shared.tapInstalled(by: self) { [weak self] in self?.finishRecording() }
            return (port, source)
        }

        /// True keeps the key from every app. Ending the recording waits for the next main-queue turn.
        private func shouldConsume(_ type: CGEventType, event: CGEvent) -> Bool {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                later { $0.cancel(message: SettingsStrings.recordingInterrupted) }
                return false
            }
            guard window?.isKeyWindow == true else {
                later { $0.cancel(message: SettingsStrings.recordingLostFocus) }
                return false
            }
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if type == .keyUp { return send(.release(keyCode: keyCode)) }
            let modifiers = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return send(.press(.init(keyCode: keyCode, modifiers: modifiers, isRepeat: isRepeat)))
        }

        private func later(_ work: @escaping @MainActor (Control) -> Void) {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { if let self { work(self) } }
            }
        }

        //////////////////

        ////////////////////
        //// Local monitor
        /// Clicks inside this control go to its buttons; any other click ends the recording.
        /// Keys are handled here only when there is no tap.

        /// True keeps the event from the window.
        private func consumesLocal(_ event: NSEvent) -> Bool {
            guard case .on(let session) = recording else { return false }
            switch event.type {
            case .keyDown where session.tap == nil:
                let key = ShortcutCapture.Key(keyCode: event.keyCode, modifiers: event.modifierFlags, isRepeat: event.isARepeat)
                return send(.press(key))
            case .keyUp where session.tap == nil:
                return send(.release(keyCode: event.keyCode))
            case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                if event.window !== window || !bounds.contains(convert(event.locationInWindow, from: nil)) {
                    cancel()
                }
                return false
            default:
                return false
            }
        }

        //////////////////

        ////////////////////
        //// Run the capture
        /// Every key is kept from apps while recording. Only the capture moves inside the tap
        /// callback; its effect (titles, hints, removing the tap, the conflict check, saving) runs
        /// on the next main-queue turn.
        // An effect queued after the recording ended is dropped.

        /// True keeps the key from apps.
        private func send(_ event: ShortcutCapture.Event) -> Bool {
            guard case .on(var session) = recording else { return false }
            let effect = session.capture.send(event)
            recording = .on(session)
            later { $0.apply(effect) }
            return true
        }

        private func apply(_ effect: ShortcutCapture.Effect) {
            guard case .on = recording else { return }
            switch effect {
            case .none:
                refresh()
            case .needsModifier:
                onMessage(SettingsStrings.shortcutNeedsModifier)
            case .cancel:
                cancel()
            case .save(let shortcut):
                finishRecording()
                save(shortcut)
            }
        }

        /// A conflict is checked before MacJi registers the shortcut, so MacJi never counts as the
        /// other app. The shortcut is saved either way; the warning only explains it.
        private func save(_ shortcut: KeyboardShortcuts.Shortcut) {
            let conflict = shortcut == KeyboardShortcuts.getShortcut(for: name) ? nil : ShortcutConflict.find(for: shortcut)
            onMessage(conflict?.message)
            KeyboardShortcuts.setShortcut(shortcut, for: name)
            refresh()
            onChange()
        }

        @objc private func clearShortcut() {
            finishRecording()
            onMessage(nil)
            KeyboardShortcuts.setShortcut(nil, for: name)
            refresh()
            onChange()
        }

        //////////////////

        func refresh() {
            let saved = KeyboardShortcuts.getShortcut(for: name)
            switch recording {
            case .on(let session):
                if case .holding(let shortcut) = session.capture.state {
                    recordButton.title = "\(shortcut)"
                } else {
                    recordButton.title = SettingsStrings.pressShortcut
                }
                recordButton.setAccessibilityLabel(SettingsStrings.recordingShortcutLabel)
            case .off:
                recordButton.title = saved.map { "\($0)" } ?? SettingsStrings.recordShortcut
                recordButton.setAccessibilityLabel(saved.map { String(format: SettingsStrings.recordShortcutCurrent, "\($0)") } ?? SettingsStrings.recordShortcut)
            }
            clearButton.isEnabled = saved != nil
        }
    }
}
