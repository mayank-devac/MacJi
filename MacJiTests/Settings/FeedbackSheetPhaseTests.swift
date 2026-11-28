//
//  FeedbackSheetPhaseTests.swift
//  MacJiTests
//
//  Created: 2026-11-28
//  The "Copied" mark exists only after a hand-off and never survives an edit.
//

import Testing
@testable import MacJi

struct FeedbackSheetPhaseTests {
    @Test func copiedMarkNeedsAHandOffAndEndsWithAnEdit() {
        var phase = FeedbackSheetPhase.composing
        phase.send(.copied(true))
        #expect(phase == .composing)
        phase.send(.opened(in: "Mail"))
        phase.send(.copied(true))
        #expect(phase == .handedOff(.opened(in: "Mail"), copied: true))
        phase.send(.messageEdited)
        #expect(phase == .handedOff(.opened(in: "Mail"), copied: false))
    }
}
