//
//  EventTapRevocationProbe.swift
//  MacJi
//
//  Created: 2026-11-26
//  Decides when failed trust probes mean Accessibility is really gone, and runs those
//  probes on a background queue while an event tap is installed.
//  Ported from Octopus: octopus/UI/Permissions/EventTapRevocationProbe.swift
//

import Foundation

////////////////////
//// Revocation detector
/// One failed `tapCreate` can be transient (window server busy, session switching),
/// so revocation needs several failures in a row. A successful probe resets the count.

struct EventTapRevocationDetector {
    static let requiredFailures = 2

    enum State: Equatable {
        case trusted
        /// Failed probes in a row, fewer than `requiredFailures`.
        case doubted(failures: Int)
        case revoked
    }

    enum Event {
        case probed(trusted: Bool)
        /// Probing stopped, so a pending doubt no longer counts.
        case stopped
    }

    private(set) var state = State.trusted

    var isRevoked: Bool { state == .revoked }

    /// Returns true exactly once: for the probe that confirms revocation.
    @discardableResult
    mutating func send(_ event: Event) -> Bool {
        switch (state, event) {
        case (.revoked, _):
            return false
        case (_, .probed(trusted: true)), (_, .stopped):
            state = .trusted
        case (.trusted, .probed(trusted: false)):
            state = Self.state(afterFailures: 1)
        case (.doubted(let failures), .probed(trusted: false)):
            state = Self.state(afterFailures: failures + 1)
        }
        return isRevoked
    }

    private static func state(afterFailures failures: Int) -> State {
        failures < requiredFailures ? .doubted(failures: failures) : .revoked
    }
}

//// Once revoked it stays revoked: the process is about to relaunch.
//////////////////

////////////////////
//// Background probe
/// Runs every probe on one serial queue, so a busy or stuck main thread cannot delay recovery
/// and the state never sees concurrent updates.
// The timer runs only while `setRunning(true)`. Confirmed revocation cancels it for good.
// `onRevoked` is called once, on the probe queue.

final class EventTapRevocationProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "macji.event-tap-revocation-probe", qos: .userInitiated)
    private let isTrusted: @Sendable () -> Bool
    private let onRevoked: @Sendable () -> Void

    private enum State {
        /// `timer` is nil while no tap is installed.
        case watching(EventTapRevocationDetector, timer: DispatchSourceTimer?)
        /// Final, so there is no timer or failure count left to disagree with it.
        case revoked
    }

    private enum Event {
        case timerStarted(DispatchSourceTimer)
        case timerStopped
        case probed(trusted: Bool)
    }

    private var state = State.watching(EventTapRevocationDetector(), timer: nil)

    init(isTrusted: @escaping @Sendable () -> Bool, onRevoked: @escaping @Sendable () -> Void) {
        self.isTrusted = isTrusted
        self.onRevoked = onRevoked
    }

    func setRunning(_ running: Bool) {
        queue.async { [self] in
            if running { startTimer() } else { stopTimer() }
        }
    }

    /// Probes now, retrying after a short pause while the result is a single failure.
    /// `ifTrusted` runs on the main thread only when trust is confirmed.
    func confirmTrust(ifTrusted: @escaping @MainActor @Sendable () -> Void) {
        queue.async { [self] in probeUntilSettled(ifTrusted: ifTrusted) }
    }

    private func probeUntilSettled(ifTrusted: @escaping @MainActor @Sendable () -> Void) {
        guard case .watching = state else { return }
        let trusted = isTrusted()
        record(trusted: trusted)
        guard case .watching = state else { return }
        if trusted {
            Task { @MainActor in ifTrusted() }
            return
        }
        queue.asyncAfter(deadline: .now() + Timing.revocationRetryDelay) { [self] in probeUntilSettled(ifTrusted: ifTrusted) }
    }

    private func startTimer() {
        guard case .watching(_, timer: nil) = state else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Timing.revocationProbeInterval, repeating: Timing.revocationProbeInterval)
        timer.setEventHandler { [weak self] in
            guard let self, case .watching = state else { return }
            record(trusted: isTrusted())
        }
        timer.resume()
        send(.timerStarted(timer))
    }

    private func stopTimer() {
        guard case .watching(_, let timer) = state else { return }
        timer?.cancel()
        send(.timerStopped)
    }

    /// The one probe that confirms revocation also cancels the timer and reports it.
    private func record(trusted: Bool) {
        guard case .watching(_, let timer) = state else { return }
        send(.probed(trusted: trusted))
        guard case .revoked = state else { return }
        timer?.cancel()
        onRevoked()
    }

    ////////////////////
    //// Transitions
    /// Every state change goes through here; the callers above run the side effects.

    private func send(_ event: Event) {
        switch (state, event) {
        case (.watching(let detector, timer: nil), .timerStarted(let timer)):
            state = .watching(detector, timer: timer)
        case (.watching(var detector, _), .timerStopped):
            detector.send(.stopped)
            state = .watching(detector, timer: nil)
        case (.watching(var detector, let timer), .probed(let trusted)):
            state = detector.send(.probed(trusted: trusted)) ? .revoked : .watching(detector, timer: timer)
        case (.watching(_, timer: .some), .timerStarted):
            Log.permissions.debug("Ignored a second probe timer")
        case (.revoked, _):
            Log.permissions.debug("Ignored a probe event after revocation")
        }
    }

    //////////////////
}

//// All mutable state is confined to `queue`, which is why `@unchecked Sendable` is safe here.
//////////////////
