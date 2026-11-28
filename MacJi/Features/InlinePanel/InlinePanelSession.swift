//
//  InlinePanelSession.swift
//  MacJi
//
//  Created: 2026-11-28
//  The inline panel's state machine: what the typed keys have opened, what is on screen, and the
//  effects each event asks the controller to run. A pure value type so transitions are unit-tested.
//  Ported from Octopus: octopus/UI/MacJi/MacJiController.swift
//

import AppKit

struct InlinePanelSession {
    typealias Search = InlinePanelModel.Search

    ////////////////////
    //// State
    /// Keys are read inside the event tap, but the panel changes a main-queue turn later, so the
    /// two halves move separately and every pairing of them can happen.

    /// What the keys typed so far have opened; decides which keys the panel keeps from the app.
    enum Keyboard: Equatable {
        case idle
        case searching(Search)
    }

    /// What is on screen. A panel that is fading out already counts as hidden.
    enum Screen: Equatable {
        case hidden
        case listing(InlinePanelKind)
        /// "Copied" stays up until the delay belonging to this copy elapses.
        case confirmingCopy(InlinePanelKind, copy: Int)
    }

    private(set) var keyboard = Keyboard.idle
    private(set) var screen = Screen.hidden
    /// Numbers each copy, so the delay of an earlier one can't close the panel.
    private var copies = 0
    /// Events sent with `Effect.later` that have not arrived; with none, the panel is up to date.
    private var pending = 0

    var isOnScreen: Bool { screen != .hidden }

    //////////////////

    ////////////////////
    //// Events and effects
    /// Events are everything that can change the session. Effects are what the controller then
    /// does, in order; the session itself touches no window, clipboard or timer.

    enum Event: Equatable {
        /// A key reached the typed buffer; this is what the buffer opens now.
        case typed(Search?)
        /// A key went to one of MacJi's own windows, which never opens a panel.
        case typedInOwnWindow
        /// A key that `claimedAction` kept from the app.
        case pressed(InlinePanelKeyAction)
        /// A result was clicked.
        case picked(Glyph)
        /// The typed text can no longer be trusted: app switch, click, tap or settings change.
        case interrupted
        /// These arrive a main-queue turn after their key, only through `Effect.later`.
        case refreshDue(Search?)
        case moveDue(MenuKey)
        case filterDue(forward: Bool)
        case insertDue(replacing: Int)
        case copyDue
        case closeDue
        /// These answer an effect.
        case copyFinished(succeeded: Bool)
        case copyDelayElapsed(copy: Int)

        fileprivate var arrivesLater: Bool {
            switch self {
            case .refreshDue, .moveDue, .filterDue, .insertDue, .copyDue, .closeDue: true
            case .typed, .typedInOwnWindow, .pressed, .picked, .interrupted, .copyFinished, .copyDelayElapsed: false
            }
        }
    }

    enum Effect: Equatable {
        /// Send the event on the next main-queue turn, outside the event tap.
        case later(Event)
        case forgetTyping
        case dismissSuggestion(String)
        case present(Search)
        case update(Search)
        case resize(InlinePanelKind)
        case hide
        case moveSelection(MenuKey)
        case cycleFilter(forward: Bool)
        case insertSelection(replacing: Int)
        case insert(Glyph, replacing: Int)
        case copySelection
        case beep
        case closeAfterCopyDelay(copy: Int)
    }

    //////////////////

    ////////////////////
    //// Which keys the panel keeps
    /// Only an open search claims keys. Tab is claimed once the panel with filters is on screen;
    /// Return with no results passes through, so MacJi never swallows a line break for nothing.

    func claimedAction(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, hasResults: Bool) -> InlinePanelKeyAction? {
        guard case .searching(let search) = keyboard,
              let action = InlinePanelKeyAction(keyCode: keyCode, modifiers: modifiers,
                                                hasFilters: search.kind.hasFilters && isOnScreen) else { return nil }
        switch action {
        case .close, .nextFilter, .previousFilter: return action
        case .move, .insert, .copy: return hasResults ? action : nil
        }
    }

    //////////////////

    ////////////////////
    //// Transitions
    /// A refresh applies even after Return or Esc ended the search: it was queued first, and the
    /// queued action acts on the results it brings.
    // `pending` counts what is still queued, so Return knows whether the results are current.

    mutating func send(_ event: Event) -> [Effect] {
        if event.arrivesLater { pending = max(0, pending - 1) }
        let effects = transition(event)
        pending += effects.count(where: { if case .later = $0 { true } else { false } })
        return effects
    }

    private mutating func transition(_ event: Event) -> [Effect] {
        switch (keyboard, screen, event) {
        case (_, _, .typed(let search)):
            keyboard = search.map(Keyboard.searching) ?? .idle
            return search != nil || isOnScreen ? [.later(.refreshDue(search))] : []
        case (_, _, .typedInOwnWindow):
            keyboard = .idle
            return [.forgetTyping]
        case (.searching(let search), _, .pressed(let action)):
            return press(action, on: search)
        case (.searching(let search), _, .picked(let glyph)):
            keyboard = .idle
            return [.forgetTyping, .insert(glyph, replacing: search.typed.count)] + hide()
        case (.idle, _, .picked):
            return hide()
        case (_, _, .interrupted):
            keyboard = .idle
            return [.forgetTyping] + hide()

        case (_, .hidden, .refreshDue(let search?)):
            screen = .listing(search.kind)
            return [.present(search)]
        case (_, .listing(let shown), .refreshDue(let search?)),
             (_, .confirmingCopy(let shown, _), .refreshDue(let search?)):
            screen = .listing(search.kind)
            return [.update(search)] + (shown == search.kind ? [] : [.resize(search.kind)])
        case (_, .listing, .refreshDue(nil)):
            return hide()
        case (_, .hidden, .refreshDue(nil)), (_, .confirmingCopy, .refreshDue(nil)):
            return []

        case (_, .listing, .moveDue(let key)), (_, .confirmingCopy, .moveDue(let key)):
            return [.moveSelection(key)]
        case (_, .listing, .filterDue(let forward)), (_, .confirmingCopy, .filterDue(let forward)):
            return [.cycleFilter(forward: forward)]
        case (_, _, .insertDue(let length)):
            // The selection is read before hiding, which may clear the results at once.
            return [.insertSelection(replacing: length)] + hide()
        case (_, _, .copyDue):
            return [.copySelection]
        case (_, _, .closeDue):
            return hide()

        case (_, .listing(let kind), .copyFinished(succeeded: true)),
             (_, .confirmingCopy(let kind, _), .copyFinished(succeeded: true)):
            copies += 1
            screen = .confirmingCopy(kind, copy: copies)
            return [.closeAfterCopyDelay(copy: copies)]
        case (_, _, .copyFinished(succeeded: false)):
            return [.beep] + hide()
        case (_, .confirmingCopy(_, let current), .copyDelayElapsed(let copy)) where copy == current:
            return hide()

        case (.idle, _, .pressed):
            return ignore("a panel key with no open search")
        case (_, .hidden, .moveDue), (_, .hidden, .filterDue), (_, .hidden, .copyFinished):
            return ignore("a panel change with no panel on screen")
        case (_, _, .copyDelayElapsed):
            return ignore("the delay of a copy that is no longer shown")
        }
    }

    /// Esc on a suggestion keeps the typed word and silences it until the next word.
    private mutating func press(_ action: InlinePanelKeyAction, on search: Search) -> [Effect] {
        switch action {
        case .move(let key):
            return [.later(.moveDue(key))]
        case .nextFilter, .previousFilter:
            return [.later(.filterDue(forward: action == .nextFilter))]
        case .insert:
            keyboard = .idle
            let length = search.typed.count
            // Up to date: type inside the tap, ahead of later keys; the window closes a turn later.
            guard isOnScreen, pending == 0 else { return [.forgetTyping, .later(.insertDue(replacing: length))] }
            return [.forgetTyping, .insertSelection(replacing: length), .later(.closeDue)]
        case .copy:
            keyboard = .idle
            return [.forgetTyping, .later(.copyDue)]
        case .close:
            keyboard = .idle
            return [search.isSuggestion ? .dismissSuggestion(search.typed) : .forgetTyping, .later(.closeDue)]
        }
    }

    private mutating func hide() -> [Effect] {
        guard isOnScreen else { return [] }
        screen = .hidden
        return [.hide]
    }

    /// The reason is a fixed string: events carry typed text, which is never logged.
    private func ignore(_ reason: StaticString) -> [Effect] {
        Log.inlinePanel.debug("Ignored \(String(describing: reason), privacy: .public)")
        return []
    }

    //////////////////
}
