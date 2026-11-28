//
//  InlinePanelController.swift
//  MacJi
//
//  Created: 2026-11-26
//  Type a trigger and a term in any app ("::roc", "##arr"), or the start of an emoticon ("^_"),
//  to open a panel under the caret. Return replaces what was typed with the selection ·
//  Shift-Return copies it · Esc closes · Tab filters · Space or punctuation closes as you type.
//  Ported from Octopus: octopus/UI/MacJi/MacJiController.swift
//

import AppKit

@MainActor
final class InlinePanelController {
    private let monitor = InlineInputMonitor()
    private let model = InlinePanelModel()
    private let recents: GlyphRecents
    private let secureInputNotifier = SecureInputNotifier()
    private let fader = MenuPanelFader()
    private lazy var panel = InlinePanelWindow(rootView: InlinePanelView(model: model) { [weak self] in self?.send(.picked($0)) })
    private var configuration = InlinePanelConfiguration()
    private var tracker = TriggerTracker(triggers: [:])
    private var autocomplete = EmoticonAutocomplete(emoticons: [], minimumLength: 0, triggers: [])
    private var aliases = TextAliasConverter(aliases: [])
    /// Whether Delete undoes the alias just converted. It changes only through `send`.
    private var aliasUndo = TextAliasUndo()
    /// What is open and on screen. It changes only through `send`.
    private var session = InlinePanelSession()
    /// Where the current presentation hangs from; looked up once per open.
    private var anchor: (caret: CGRect?, pointer: CGPoint) = (nil, .zero)
    private var workspaceObserver: NSObjectProtocol?

    private var watchesKeyboard: Bool { configuration.watchesTyping || !aliases.isEmpty }

    init(recents: GlyphRecents) {
        self.recents = recents
    }

    func start() {
        monitor.onKeyDown = { [weak self] in self?.handleKeyDown($0, $1, $2, route: $3) ?? false }
        monitor.onInterrupted = { [weak self] in self?.send(.interrupted) }
        // Switching apps moves the caret; it is also a cheap moment to retry the tap after
        // Accessibility was granted, and to report a background app whose Secure Input hides
        // every key from the tap.
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated { self?.applicationDidActivate(pid: pid) }
        }
    }

    func stop() {
        if let workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver) }
        workspaceObserver = nil
        stopListening()
    }

    /// Your aliases to list first in every panel; empty turns that off.
    func setAliasCatalog(_ catalog: AliasCatalog) {
        model.aliases = catalog
    }

    func setLibrary(_ library: GlyphLibrary) {
        model.library = library
        rebuildAutocomplete()
    }

    ////////////////////
    //// Settings and permission
    /// The composition root forwards the panel settings from AppSettings, and calls
    /// `retryListening` when Accessibility changes. The tap exists only while a panel, emoticon
    /// autocomplete or text aliases need it; with all of them off nothing watches the keyboard.
    // Frequency ranking applies from the next open.

    func configure(_ configuration: InlinePanelConfiguration) {
        if tracker.triggers != configuration.triggers {
            tracker.triggers = configuration.triggers
            send(.interrupted)
        }
        self.configuration = configuration
        rebuildAutocomplete()
        retryListening()
    }

    /// The aliases to convert while typing; empty turns conversion off.
    func setTextAliases(_ enabled: [TextAlias]) {
        aliases = TextAliasConverter(aliases: enabled)
        retryListening()
    }

    func retryListening() {
        if watchesKeyboard { monitor.start() } else { stopListening() }
    }

    private func rebuildAutocomplete() {
        autocomplete = EmoticonAutocomplete(emoticons: model.library.emoticons.entries.map(\.glyph.text),
                                            minimumLength: configuration.emoticonAutocompleteLength,
                                            triggers: Array(configuration.triggers.values))
    }

    private func applicationDidActivate(pid: pid_t?) {
        send(.interrupted)
        retryListening()
        if watchesKeyboard { secureInputNotifier.check(frontmostPID: pid) }
    }

    private func stopListening() {
        monitor.stop()
        send(.interrupted)
    }

    //// Turning everything off removes the tap entirely; nothing watches the keyboard then.
    //////////////////

    ////////////////////
    //// Key handling (runs inside the event tap)
    /// While a panel is open, its keys are consumed and handled on the next main-queue turn.
    /// Three replacements are typed right here, through the tap, so a key typed straight after
    /// them can't reach the app first: a completed text alias, Delete undoing that alias, and
    /// Return while the panel shows what was typed. Every other key passes through and updates
    /// the buffer.
    // The buffer is updated synchronously so fast typing never races the panel. Nothing is
    // queued while nothing is being typed for a panel and no panel is showing. Typing in MacJi's
    // own windows (the trigger field, the picker search) never opens a panel; the panel itself
    // is non-activating, so MacJi is only active while one of those windows has focus. Every key
    // reaches `aliasUndo` first, so any key but Delete ends the undo; Delete is never a panel key.

    private func handleKeyDown(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags, _ characters: String,
                               route: TextInserter.Route) -> Bool {
        guard !NSApp.isActive else {
            send(.typedInOwnWindow)
            return false
        }
        let key = TypedKey(keyCode: keyCode, modifiers: modifiers, characters: characters)
        if let restore = aliasUndo.send(.pressed(key)) {
            retype(restore.deleteCount, with: restore.text, through: route)
            send(.typed(currentSearch()))
            return true
        }
        if let action = session.claimedAction(keyCode: keyCode, modifiers: modifiers, hasResults: !model.results.isEmpty) {
            send(.pressed(action), typingThrough: route)
            return true
        }
        let conversion = aliases.conversion(typing: key, after: tracker.buffer)
        if let conversion {
            retype(conversion.deleteCount, with: conversion.replacement, through: route)
            aliasUndo.send(.converted(conversion))
        } else {
            tracker.apply(key)
        }
        send(.typed(currentSearch()))
        return conversion != nil
    }

    /// Replaces the characters just before the caret, in the app and in the buffer alike.
    private func retype(_ deleteCount: Int, with text: String, through route: TextInserter.Route) {
        for _ in 0..<deleteCount { tracker.apply(.deleteBackward) }
        tracker.apply(.text(text))
        TextInserter.replace(characterCount: deleteCount, with: text, through: route)
    }

    /// A trigger and its term win over an autocomplete run.
    private func currentSearch() -> InlinePanelModel.Search? {
        if let query = tracker.query { return .triggered(query) }
        return autocomplete.run(in: tracker.buffer).map(InlinePanelModel.Search.suggested)
    }

    //////////////////

    ////////////////////
    //// Effects
    /// `InlinePanelSession` decides what happens; this is the only place it touches the world.

    // Only a key still inside the event tap passes a tap route.

    private func send(_ event: InlinePanelSession.Event, typingThrough route: TextInserter.Route = .hidStream) {
        for effect in session.send(event) { run(effect, typingThrough: route) }
    }

    private func run(_ effect: InlinePanelSession.Effect, typingThrough route: TextInserter.Route) {
        switch effect {
        case .later(let event):
            DispatchQueue.main.async { [weak self] in self?.send(event) }
        case .forgetTyping:
            tracker.reset()
            aliasUndo.send(.forgotTyping)
        case .dismissSuggestion(let typed):
            autocomplete.dismiss(typed)
        case .present(let search):
            present(search)
        case .update(let search):
            model.send(.searched(search))
        case .resize(let kind):
            place(kind, display: true)
        case .hide:
            fader.fadeOut(panel) { [weak self] in self?.model.send(.dismissed) }
        case .moveSelection(let key):
            model.send(.moved(key))
        case .cycleFilter(let forward):
            model.send(.cycledFilter(forward: forward))
        case .insertSelection(let length):
            if let glyph = model.chosenGlyph { replace(length, with: glyph, through: route) }
        case .insert(let glyph, let length):
            replace(length, with: glyph, through: route)
        case .copySelection:
            send(.copyFinished(succeeded: copySelection()))
        case .beep:
            NSSound.beep()
        case .closeAfterCopyDelay(let copy):
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(PanelMotion.copyCloseDelay))
                self?.send(.copyDelayElapsed(copy: copy))
            }
        }
    }

    private func replace(_ length: Int, with glyph: Glyph, through route: TextInserter.Route) {
        TextInserter.replace(characterCount: length, with: glyph.text, through: route)
        recents.record(glyph.text)
    }

    private func copySelection() -> Bool {
        guard let glyph = model.chosenGlyph, model.copy(glyph) else { return false }
        recents.record(glyph.text)
        return true
    }

    //////////////////

    ////////////////////
    //// Panel placement
    /// The caret is looked up once per open; the panel stays put while typing. Typing another
    /// panel's trigger re-sizes the card in place, since filters make it taller.

    private func present(_ search: InlinePanelModel.Search) {
        fader.cancel(panel)
        anchor = (CaretLocator.caretRect(), NSEvent.mouseLocation)
        let placement = place(search.kind, display: false)
        model.send(.presented(growsFrom: placement.opensAbove ? .bottomLeading : .topLeading,
                              useCounts: configuration.ranksFrequentlyUsed ? recents.useCounts : [:]))
        panel.orderFrontRegardless()
        model.send(.searched(search))
    }

    @discardableResult
    private func place(_ kind: InlinePanelKind, display: Bool) -> InlinePanelPlacement {
        let placement = InlinePanelPlacement.place(card: PanelMetrics.cardSize(withFilters: kind.hasFilters), caret: anchor.caret,
                                                   pointer: anchor.pointer,
                                                   visibleFrames: NSScreen.screens.map(\.visibleFrame))
        panel.setFrame(placement.frame, display: display)
        return placement
    }

    //// A reopen during the fade cancels it and re-places the panel at the new caret.
    //////////////////
}
