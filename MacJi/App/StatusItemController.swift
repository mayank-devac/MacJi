//
//  StatusItemController.swift
//  MacJi
//
//  Created: 2026-11-26
//  The menu-bar icon: a click opens the picker, a right-click (or Control-click) opens a menu
//  with Pause, Settings, Check for Updates and Quit. Paused from that menu the rocket becomes a
//  pause sign; while another app's Secure Input pauses MacJi it is a red pause sign and the menu
//  leads with "Paused by …" and How to fix…. An update a scheduled check found adds a dot to the
//  rocket and an "Update to MacJi …" row.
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
    /// The user chose Pause (`true`) or Resume (`false`) in the menu.
    var onSetPausedByUser: (Bool) -> Void = { _ in }
    /// The menu is about to open, so "Paused by …" can be re-read first.
    var onMenuWillOpen: () -> Void = {}

    private enum State {
        case removed
        case installed(NSStatusItem, visibility: NSKeyValueObservation)
    }

    private var state = State.removed
    private var pausedBy: SecureInputHolder?
    private var pausedByUser = false
    private var waitingUpdate: String?
    private lazy var menu = makeMenu()
    private let pausedItem = NSMenuItem()
    private let howToFixItem = NSMenuItem()
    private let pausedSeparator = NSMenuItem.separator()
    private let pauseItem = NSMenuItem()
    private let updateItem = NSMenuItem()
    private let updateSeparator = NSMenuItem.separator()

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
    //// Paused by the user or by another app's Secure Input
    /// The red pause sign is the one coloured menu-bar image, so it reads as "stopped" at a glance;
    /// the rocket and the user's own pause sign are templates and take the menu bar's own colour.
    // The composition root reports no holder while the user has paused, since no key is read then.

    func setPaused(by holder: SecureInputHolder?) {
        guard holder != pausedBy else { return }
        pausedBy = holder
        showPauseState()
    }

    /// A scheduled check found this version and is waiting for the user; `nil` clears the reminder.
    func setWaitingUpdate(_ version: String?) {
        guard version != waitingUpdate else { return }
        waitingUpdate = version
        showPauseState()
    }

    func setPausedByUser(_ paused: Bool) {
        guard paused != pausedByUser else { return }
        pausedByUser = paused
        showPauseState()
    }

    private func showPauseState() {
        if let button = item?.button {
            if pausedByUser {
                button.image = Self.userPausedImage()
                button.toolTip = MenuBarStrings.pausedHelp
            } else if let pausedBy {
                button.image = Self.pausedImage(for: pausedBy)
                button.toolTip = PermissionStrings.pausedBy(pausedBy.name)
            } else {
                button.image = waitingUpdate == nil ? Self.rocketImage() : Self.rocketWithUpdateDot()
                button.toolTip = waitingUpdate.map(MenuBarStrings.updateAvailable) ?? MenuBarStrings.iconHelp
            }
        }
        updateItem.title = waitingUpdate.map(MenuBarStrings.updateAvailable) ?? ""
        [updateItem, updateSeparator].forEach { $0.isHidden = waitingUpdate == nil }
        pauseItem.title = pausedByUser ? MenuBarStrings.resume : MenuBarStrings.pause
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

    private static func userPausedImage() -> NSImage? {
        let colour = NSImage.SymbolConfiguration(paletteColors: [NSColor(Palette.userPaused)])
        let image = NSImage(systemSymbolName: SymbolNames.menuBarUserPaused, accessibilityDescription: MenuBarStrings.pausedHelp)?
            .withSymbolConfiguration(colour)
        image?.isTemplate = false
        return image
    }

    /// The rocket in the menu bar's text colour with a dot in its top-right corner. Drawn on each
    /// redraw, so the rocket still follows a light or dark menu bar without being a template.
    private static func rocketWithUpdateDot() -> NSImage? {
        guard let rocket = rocketImage() else { return nil }
        let image = NSImage(size: rocket.size, flipped: false) { rect in
            rocket.draw(in: rect)
            NSColor.labelColor.set()
            rect.fill(using: .sourceAtop)
            let side = rect.width * MenuBarMetrics.updateDotFraction
            NSColor(Palette.updateDot).setFill()
            NSBezierPath(ovalIn: CGRect(x: rect.maxX - side, y: rect.maxY - side, width: side, height: side)).fill()
            return true
        }
        image.accessibilityDescription = MenuBarStrings.iconDescription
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

    @objc private func togglePause() { onSetPausedByUser(!pausedByUser) }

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
        onMenuWillOpen()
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
        updateItem.target = self
        updateItem.action = #selector(checkForUpdates)
        menu.addItem(updateItem)
        menu.addItem(updateSeparator)
        menu.addItem(menuItem(MenuBarStrings.openPicker, #selector(openPickerFromMenu)))
        pauseItem.target = self
        pauseItem.action = #selector(togglePause)
        pauseItem.title = MenuBarStrings.pause
        menu.addItem(pauseItem)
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
