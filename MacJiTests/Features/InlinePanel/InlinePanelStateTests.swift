//
//  InlinePanelStateTests.swift
//  MacJiTests
//
//  Created: 2026-11-28
//  The inline panel's state machines: which keys are kept, what each one does a turn later, how
//  the copy confirmation closes, and what the listing keeps between searches.
//

import Testing
@testable import MacJi

struct InlinePanelStateTests {
    private static let returnKey: UInt16 = 36
    private static let tabKey: UInt16 = 48
    private static let rocket = InlinePanelModel.Search.triggered(.init(kind: .emoji, trigger: "::", term: "roc"))
    private static let arrow = InlinePanelModel.Search.triggered(.init(kind: .symbols, trigger: "##", term: "arr"))

    /// A session with the panel on screen for `search`.
    private func shown(_ search: InlinePanelModel.Search = rocket) -> InlinePanelSession {
        var session = InlinePanelSession()
        _ = session.send(.typed(search))
        _ = session.send(.refreshDue(search))
        return session
    }

    @Test func onlyAnOpenSearchWithResultsKeepsReturn() {
        let idle = InlinePanelSession()
        #expect(idle.claimedAction(keyCode: Self.returnKey, modifiers: [], hasResults: true) == nil)
        let open = shown()
        #expect(open.claimedAction(keyCode: Self.returnKey, modifiers: [], hasResults: false) == nil)
        #expect(open.claimedAction(keyCode: Self.returnKey, modifiers: [], hasResults: true) == .insert)
    }

    @Test func tabIsKeptOnlyOnceAPanelWithFiltersIsOnScreen() {
        var session = InlinePanelSession()
        _ = session.send(.typed(Self.arrow))
        #expect(session.claimedAction(keyCode: Self.tabKey, modifiers: [], hasResults: true) == nil)
        _ = session.send(.refreshDue(Self.arrow))
        #expect(session.claimedAction(keyCode: Self.tabKey, modifiers: [], hasResults: true) == .nextFilter)
    }

    @Test func returnInsertsInsideTheTapWhenThePanelIsUpToDate() {
        var session = shown()
        let inTap = session.send(.pressed(.insert))
        #expect(inTap == [.forgetTyping, .insertSelection(replacing: 5), .later(.closeDue)])
        #expect(session.keyboard == .idle)
        let later = session.send(.closeDue)
        #expect(later == [.hide])
    }

    @Test func returnWaitsForResultsThatAreStillQueued() {
        var session = shown()
        let longer = InlinePanelModel.Search.triggered(.init(kind: .emoji, trigger: "::", term: "rock"))
        _ = session.send(.typed(longer))
        let inTap = session.send(.pressed(.insert))
        #expect(inTap == [.forgetTyping, .later(.insertDue(replacing: 6))])
        _ = session.send(.refreshDue(longer))
        let later = session.send(.insertDue(replacing: 6))
        #expect(later == [.insertSelection(replacing: 6), .hide])
        #expect(session.screen == .hidden)
    }

    @Test func escOnASuggestionSilencesItInsteadOfForgettingTheText() {
        var session = shown(.suggested("^_"))
        let effects = session.send(.pressed(.close))
        #expect(effects == [.dismissSuggestion("^_"), .later(.closeDue)])
    }

    @Test func copiedPanelOutlivesAnEmptyRefreshAndIgnoresAnOlderDelay() {
        var session = shown()
        _ = session.send(.pressed(.copy))
        let first = session.send(.copyFinished(succeeded: true))
        #expect(first == [.closeAfterCopyDelay(copy: 1)])
        let emptyRefresh = session.send(.refreshDue(nil))
        #expect(emptyRefresh.isEmpty)

        _ = session.send(.typed(Self.arrow))
        let reopened = session.send(.refreshDue(Self.arrow))
        #expect(reopened == [.update(Self.arrow), .resize(.symbols)])
        let stale = session.send(.copyDelayElapsed(copy: 1))
        #expect(stale.isEmpty)
        #expect(session.screen == .listing(.symbols))

        _ = session.send(.copyFinished(succeeded: true))
        let current = session.send(.copyDelayElapsed(copy: 2))
        #expect(current == [.hide])
    }

    @Test func interruptionHidesOnlyAPanelThatIsOnScreen() {
        var session = shown()
        let first = session.send(.interrupted)
        #expect(first == [.forgetTyping, .hide])
        let second = session.send(.interrupted)
        #expect(second == [.forgetTyping])
    }

    @MainActor
    @Test func filterSurvivesTypingAndClearsWhenThePanelChanges() {
        let model = InlinePanelModel()
        model.symbolCategory = .arrows
        #expect(model.state == .empty)

        model.send(.searched(Self.arrow))
        model.emoticonCategory = .happy
        #expect(model.filter == .all)
        model.symbolCategory = .arrows
        model.send(.searched(.triggered(.init(kind: .symbols, trigger: "##", term: "arro"))))
        #expect(model.filter == .symbols(.arrows))
        model.send(.searched(Self.rocket))
        #expect(model.filter == .all)
    }
}
