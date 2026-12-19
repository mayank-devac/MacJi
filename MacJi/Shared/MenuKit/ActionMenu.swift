//
//  ActionMenu.swift
//  MacJi
//
//  Created: 2026-12-19
//  A native pop-up menu built from titles and closures, opened at the pointer; holding the
//  mouse down while it opens lets the user drag to a row and release to choose.
//

import AppKit

@MainActor
final class ActionMenu: NSObject {
    struct Item {
        let title: String
        var isChecked = false
        /// Shown beside the row as ⌘ plus this key; the menu itself does not listen for it.
        var commandKey = ""
        let action: () -> Void
    }

    private let items: [Item]

    init(_ items: [Item]) {
        self.items = items
    }

    ////////////////////
    //// Open at the pointer
    /// `popUp` tracks the mouse until the menu closes, so this object stays alive for the whole
    // menu, and a mouse button still held down when it opens selects the row it is released on.

    func popUpAtPointer() {
        let menu = NSMenu()
        for (index, item) in items.enumerated() {
            let row = NSMenuItem(title: item.title, action: #selector(choose(_:)), keyEquivalent: item.commandKey)
            row.keyEquivalentModifierMask = .command
            row.target = self
            row.tag = index
            row.state = item.isChecked ? .on : .off
            menu.addItem(row)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    //////////////////

    @objc private func choose(_ sender: NSMenuItem) {
        guard items.indices.contains(sender.tag) else { return }
        items[sender.tag].action()
    }
}
