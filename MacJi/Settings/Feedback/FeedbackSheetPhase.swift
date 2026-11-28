//
//  FeedbackSheetPhase.swift
//  MacJi
//
//  Created: 2026-11-28
//  The Send Feedback sheet's state machine: still writing, or after a draft went to another app.
//

/// An app taking the link proves nothing about the draft: a browser set as the mail app can open
/// an empty page. So a hand-off never clears or closes the sheet; it says where the link went and
/// offers the message to copy.
enum FeedbackSheetPhase: Equatable {
    case composing
    case handedOff(Outcome, copied: Bool)

    enum Outcome: Equatable {
        case opened(in: String)
        case failed
    }

    enum Event {
        case opened(in: String)
        case openFailed
        /// Copy Message ran; false when the pasteboard refused the text.
        case copied(Bool)
        case messageEdited
    }

    private var isCopied: Bool {
        if case .handedOff(_, let copied) = self { copied } else { false }
    }

    mutating func send(_ event: Event) {
        switch (self, event) {
        case (_, .opened(let app)):
            self = .handedOff(.opened(in: app), copied: isCopied)
        case (_, .openFailed):
            self = .handedOff(.failed, copied: isCopied)
        case (.handedOff(let outcome, _), .copied(let succeeded)):
            self = .handedOff(outcome, copied: succeeded)
        case (.handedOff(let outcome, _), .messageEdited):
            self = .handedOff(outcome, copied: false)
        case (.composing, .copied), (.composing, .messageEdited):
            // Nothing was copied yet, and Copy Message isn't offered before a hand-off.
            break
        }
    }
}
