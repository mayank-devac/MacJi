//
//  StatusItemController.swift
//  MacJi
//
//  Created: 2026-11-26
//  The menu-bar icon: a click opens the picker, a right-click (or Control-click) opens a menu
//  with Settings, Check for Updates and Quit. While another app's Secure Input pauses MacJi the
//  rocket turns into a red pause sign and the menu leads with "Paused by …" and How to fix….
//  Ported from Octopus: octopus/UI/EmojiPicker/EmojiPickerController.swift
//

import AppKit
import SwiftUI

@MainActor
final class StatusItemController: NSObject {
    var onOpenPicker: (NSView) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}
    var onCheckForUpdates: () -> Void = {}
    /// The icon was shown or hidden, including by the user ⌘-dragging it out of the menu bar.
    var onVisibilityChanged: (Bool) -> Void = { _ in }
    var onShowSecureInputHelp: (SecureInputHolder) -> Void = { _ in }

    private enum State {
        case removed
        case installed(NSStatusItem, visibility: NSKeyValueObservation)
    }

    private var state = State.removed
    private var pausedBy: SecureInputHolder?
    private lazy var menu = makeMenu()
    private let pausedItem = NSMenuItem()
    private let howToFixItem = NSMenuItem()
    private let pausedSeparator = NSMenuItem.separator()

    /// The icon's button while it is shown; the picker hangs under it.
    var visibleButton: NSStatusBarButton? {
        item?.isVisible == true ? item?.button : nil
    }

    private var item: NSStatusItem? {
        if case .installed(let item, _) = state { item } else { nil }
    }

    ////////////////////
    //// Install
    /// A template image follows the menu bar's light/dark appearance. The item may be removed by
    /// ⌘-dragging it out; that turns the setting off (watched through KVO) and Settings explains
    // how to get back. Our stored setting wins over AppKit's own remembered visibility.

    func start(visible: Bool) {
        guard case .removed = state else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = PreferenceKeys.statusItemAutosave
        item.behavior = .removalAllowed
        if let button = item.button {
            button.target = self
            button.action = #selector(buttonClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        item.isVisible = visible
        let observation = item.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            let visible = change.newValue ?? true
            Task { @MainActor in self?.onVisibilityChanged(visible) }
        }
        state = .installed(item, visibility: observation)
        showPauseState()
    }

    //// The observer is added after applying the setting, so AppKit's restore can't flip it.
    //////////////////

    ////////////////////
    //// Paused by another app's Secure Input
    /// The red pause sign is the one coloured menu-bar image, so it reads as "stopped" at a glance;
    // the rocket is a template and takes the menu bar's own colour.

    func setPaused(by holder: SecureInputHolder?) {
        guard holder != pausedBy else { return }
        pausedBy = holder
        showPauseState()
    }

    private func showPauseState() {
        if let button = item?.button {
            button.image = pausedBy.map(Self.pausedImage(for:)) ?? Self.rocketImage()
            button.toolTip = pausedBy.map { PermissionStrings.pausedBy($0.name) } ?? MenuBarStrings.iconHelp
        }
        let title = pausedBy.map { PermissionStrings.pausedBy($0.name) } ?? ""
        pausedItem.attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: NSColor(Palette.paused)])
        [pausedItem, howToFixItem, pausedSeparator].forEach { $0.isHidden = pausedBy == nil }
    }

    private static func rocketImage() -> NSImage? {
        let image = NSImage(named: SymbolNames.menuBarImage)
        image?.isTemplate = true
        image?.accessibilityDescription = MenuBarStrings.iconDescription
        return image
    }

    private static func pausedImage(for holder: SecureInputHolder) -> NSImage? {
        let colours = NSImage.SymbolConfiguration(paletteColors: [.white, NSColor(Palette.paused)])
        let image = NSImage(systemSymbolName: SymbolNames.menuBarPaused,
                            accessibilityDescription: PermissionStrings.pausedBy(holder.name))?
            .withSymbolConfiguration(colours)
        image?.isTemplate = false
        return image
    }

    @objc private func showSecureInputHelp() {
        guard let pausedBy else { return }
        onShowSecureInputHelp(pausedBy)
    }

    //// The rows stay in the menu and are only hidden, so the menu is built once.
    //////////////////

    func setVisible(_ visible: Bool) {
        guard let item, item.isVisible != visible else { return }
        item.isVisible = visible
    }

    func stop() {
        guard case .installed(let item, let visibility) = state else { return }
        state = .removed
        visibility.invalidate()
        NSStatusBar.system.removeStatusItem(item)
    }

    ////////////////////
    //// Clicks
    /// Assigning the menu only for the duration of the click keeps left-click free for the picker
    // while the right-click menu still opens in the native position under the icon.

    @objc private func buttonClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            onOpenPicker(sender)
        }
    }

    private func showMenu() {
        guard let item, let button = item.button else { return }
        item.menu = menu
        button.performClick(nil)
        item.menu = nil
    }

    //////////////////

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        for row in [pausedItem, howToFixItem] {
            row.target = self
            row.action = #selector(showSecureInputHelp)
            menu.addItem(row)
        }
        howToFixItem.title = PermissionStrings.howToFix
        menu.addItem(pausedSeparator)
        menu.addItem(menuItem(MenuBarStrings.openPicker, #selector(openPickerFromMenu)))
        menu.addItem(.separator())
        menu.addItem(menuItem(MenuBarStrings.settings, #selector(openSettings), key: ","))
        menu.addItem(menuItem(MenuBarStrings.checkForUpdates, #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(menuItem(MenuBarStrings.quit, #selector(quit), key: "q"))
        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openPickerFromMenu() {
        guard let button = visibleButton else { return }
        onOpenPicker(button)
    }

    @objc private func openSettings() { onOpenSettings() }
    @objc private func checkForUpdates() { onCheckForUpdates() }
    @objc private func quit() { NSApp.terminate(nil) }
}
