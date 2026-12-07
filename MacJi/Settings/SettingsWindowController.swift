//
//  SettingsWindowController.swift
//  MacJi
//
//  Created: 2026-11-26
//  The Settings window: created once, fixed size, remembers its position, and comes to the
//  front even though MacJi has no Dock icon.
//

import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let makeContent: () -> AnyView
    private var window: NSWindow?

    init(content: @escaping () -> some View) {
        makeContent = { AnyView(content()) }
    }

    ////////////////////
    //// Show
    /// An accessory app must activate itself, or the window opens behind the frontmost app.
    /// The window opens on the current Space instead of jumping to the one it was last on.

    func show() {
        let window = self.window ?? makeWindow()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    //////////////////

    private func makeWindow() -> NSWindow {
        let host = NSHostingController(rootView: makeContent())
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.title = SettingsStrings.windowTitle
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.collectionBehavior = [.moveToActiveSpace]
        window.isReleasedWhenClosed = false
        let restored = window.setFrameUsingName(PreferenceKeys.settingsWindowAutosave)
        // A frame saved while the window was resizable may have another height; keep its top edge.
        let topLeft = NSPoint(x: window.frame.minX, y: window.frame.maxY)
        window.setContentSize(Self.contentSize(for: window))
        if restored { window.setFrameTopLeftPoint(topLeft) } else { window.center() }
        window.setFrameAutosaveName(PreferenceKeys.settingsWindowAutosave)
        self.window = window
        return window
    }

    /// The window can't be resized, so on a short screen it is made to fit; the Form scrolls.
    private static func contentSize(for window: NSWindow) -> NSSize {
        guard let screen = window.screen ?? NSScreen.main else {
            return NSSize(width: SettingsMetrics.width, height: SettingsMetrics.height)
        }
        let titleBar = NSWindow.frameRect(forContentRect: .zero, styleMask: window.styleMask).height
        return NSSize(width: SettingsMetrics.width, height: min(SettingsMetrics.height, screen.visibleFrame.height - titleBar))
    }
}
