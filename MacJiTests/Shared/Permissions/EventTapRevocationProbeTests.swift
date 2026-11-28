//
//  EventTapRevocationProbeTests.swift
//  MacJiTests
//
//  Created: 2026-11-28
//  The running probe: it reports revocation once and then stops probing for good, re-enables
//  only after confirmed trust, and goes quiet while no tap is installed.
//

import Foundation
import os
import Testing
@testable import MacJi

struct EventTapRevocationProbeTests {
    /// What the probe called, counted across its queue and the main actor.
    private final class Calls: Sendable {
        struct Counts {
            var probes = 0
            var revocations = 0
            var reenables = 0
        }

        private let counts = OSAllocatedUnfairLock(initialState: Counts())

        var current: Counts { counts.withLock { $0 } }

        /// Returns the number of this probe, from 1.
        func probed() -> Int { counts.withLock { $0.probes += 1; return $0.probes } }
        func revoked() { counts.withLock { $0.revocations += 1 } }
        func reenabled() { counts.withLock { $0.reenables += 1 } }
    }

    /// A probe whose nth trust check answers `isTrusted(n)`.
    private func probe(into calls: Calls, isTrusted: @escaping @Sendable (Int) -> Bool) -> EventTapRevocationProbe {
        EventTapRevocationProbe(isTrusted: { isTrusted(calls.probed()) }, onRevoked: { calls.revoked() })
    }

    /// Long enough for `count` timer ticks and a little more.
    private func ticks(_ count: Double) async throws {
        try await Task.sleep(for: .seconds(Timing.revocationProbeInterval * (count + 0.5)))
    }

    @Test func timerReportsRevocationOnceAndNeverProbesAgain() async throws {
        let calls = Calls()
        let probe = probe(into: calls) { _ in false }
        probe.setRunning(true)
        try await ticks(3)
        #expect(calls.current.probes == EventTapRevocationDetector.requiredFailures)
        #expect(calls.current.revocations == 1)

        probe.setRunning(false)
        probe.setRunning(true)
        probe.confirmTrust { calls.reenabled() }
        try await ticks(2)
        #expect(calls.current.probes == EventTapRevocationDetector.requiredFailures)
        #expect(calls.current.revocations == 1)
        #expect(calls.current.reenables == 0)
    }

    @Test func oneFailedConfirmationIsRetriedBeforeReenabling() async throws {
        let calls = Calls()
        let probe = probe(into: calls) { $0 > 1 }
        probe.confirmTrust { calls.reenabled() }
        try await ticks(1)
        #expect(calls.current.probes == 2)
        #expect(calls.current.reenables == 1)
        #expect(calls.current.revocations == 0)
    }

    /// Every tap install starts the probe, so a start must not restart a running timer.
    @Test func repeatedStartsDoNotPostponeTheProbe() async throws {
        let calls = Calls()
        let probe = probe(into: calls) { _ in true }
        for _ in 0..<6 {
            probe.setRunning(true)
            try await Task.sleep(for: .seconds(Timing.revocationProbeInterval * 0.6))
        }
        probe.setRunning(false)
        #expect(calls.current.probes >= 2)
    }

    @Test func stoppedProbeStopsProbing() async throws {
        let calls = Calls()
        let probe = probe(into: calls) { _ in true }
        probe.setRunning(true)
        try await ticks(1)
        probe.setRunning(false)
        try await ticks(0)
        let afterStop = calls.current.probes
        try await ticks(2)
        #expect(afterStop > 0)
        #expect(calls.current.probes == afterStop)
    }
}
