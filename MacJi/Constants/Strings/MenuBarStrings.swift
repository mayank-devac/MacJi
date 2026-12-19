//
//  MenuBarStrings.swift
//  MacJi
//
//  Created: 2026-11-26
//  User-visible text of the menu-bar icon, its right-click menu, plus the shared
//  Settings and Quit button titles.
//

import Foundation

enum MenuBarStrings {
    static let iconDescription = String(localized: "MacJi emoji picker")
    static let iconHelp = String(localized: "MacJi: click for emoji, right-click for options")
    static let openPicker = String(localized: "Emoji Picker")
    static let pause = String(localized: "Pause MacJi")
    static let resume = String(localized: "Resume MacJi")
    static let pausedHelp = String(localized: "MacJi is paused: right-click to resume")
    static let settings = String(localized: "Settings…")
    static let checkForUpdates = String(localized: "Check for Updates…")
    static func updateAvailable(_ version: String) -> String {
        String(localized: "Update to MacJi \(version)…")
    }
    static let quit = String(localized: "Quit MacJi")
}
