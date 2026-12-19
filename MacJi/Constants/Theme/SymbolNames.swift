//
//  SymbolNames.swift
//  MacJi
//
//  Created: 2026-11-26
//  SF Symbol names used across the app, and the menu-bar image names (rocket, red pause).
//

enum SymbolNames {
    /// The menu-bar rocket: a simple outline in the asset catalog (not an SF Symbol), marked as a
    /// template so it follows the menu bar's light or dark appearance.
    static let menuBarImage = "MenuBarRocket"
    /// Shown in red in place of the rocket while another app's Secure Input pauses MacJi.
    static let menuBarPaused = "pause.circle.fill"
    /// A template pause sign in place of the rocket while the user has paused MacJi from its menu.
    static let menuBarUserPaused = "pause.fill"
    static let search = "magnifyingglass"
    static let clear = "xmark.circle.fill"
    static let allCategories = "square.grid.2x2"
    static let copied = "checkmark.circle.fill"
    static let granted = "checkmark.circle.fill"
    static let attention = "exclamationmark.triangle.fill"
    static let error = "exclamationmark.circle.fill"
    static let dragHint = "hand.draw"
    static let dragHandle = "line.3.horizontal"
    static let close = "xmark.circle.fill"
    static let settings = "gearshape"
    static let back = "chevron.left"
    static let add = "plus"
    static let remove = "minus.circle.fill"
    static let edit = "pencil"
    static let delete = "trash"
    static let hide = "eye.slash"
    static let makeFirst = "arrow.up.to.line"
    static let convertsTo = "arrow.right"
    static let quit = "power"
}
