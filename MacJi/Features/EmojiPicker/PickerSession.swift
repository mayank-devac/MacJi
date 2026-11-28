//
//  PickerSession.swift
//  MacJi
//
//  Created: 2026-11-28
//  The picker's state machine: which app gets focus back while the popover is open, and when it
//  last closed. AppKit stays the authority on whether the popover is visible.
//  Ported from Octopus: octopus/UI/EmojiPicker/EmojiPickerController.swift
//

import AppKit

enum PickerSession {
    case closed(at: Date)
    case open(returningTo: NSRunningApplication?)

    enum Event {
        /// `over` is the app that was frontmost, so Return can hand focus back for ⌘V.
        case opened(over: NSRunningApplication?)
        /// Settings takes over: focus stays with MacJi.
        case keptFocus
        /// Return or Esc: focus goes back where it was.
        case handedBackFocus
        case didClose(at: Date)
    }

    ////////////////////
    //// Transitions
    /// Returns the app to activate now, which only handing focus back ever does, and only once.

    @discardableResult
    mutating func send(_ event: Event) -> NSRunningApplication? {
        switch (self, event) {
        case (_, .opened(let app)):
            self = .open(returningTo: app)
        case (_, .didClose(let date)):
            self = .closed(at: date)
        case (.open, .keptFocus):
            self = .open(returningTo: nil)
        case (.open(let app), .handedBackFocus):
            self = .open(returningTo: nil)
            return app
        case (.closed, .keptFocus), (.closed, .handedBackFocus):
            Log.picker.debug("Ignored a focus change with the picker closed")
        }
        return nil
    }

    //////////////////

    /// A transient popover closes on the mouse-down of a click on its own icon, and the icon's
    /// action then fires on mouse-up; the short guard turns that click into a plain close.
    func allowsReopenByIconClick(at date: Date) -> Bool {
        guard case .closed(let closedAt) = self else { return true }
        return date.timeIntervalSince(closedAt) > Timing.popoverReopenGuard
    }
}
