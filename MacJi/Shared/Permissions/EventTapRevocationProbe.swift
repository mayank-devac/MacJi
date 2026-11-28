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
/// and the detector never sees concurrent updates.
// The timer runs only while `setRunning(true)`; it cancels itself once revocation is confirmed.
// `onRevoked` is called once, on the probe queue.

final class EventTapRevocationProbe: @unchecked Sendable {
    private let queue = DispatchQueue(label: "macji.event-tap-revocation-probe", qos: .userInitiated)
    private let isTrusted: @Sendable () -> Bool
    private let onRevoked: @Sendable () -> Void
    private var detector = EventTapRevocationDetector()
    private var timer: DispatchSourceTimer?

    init(isTrusted: @escaping @Sendable () -> Bool, onRevoked: @escaping @Sendable () -> Void) {
        self.isTrusted = isTrusted
        self.onRevoked = onRevoked
    }

    func setRunning(_ running: Bool) {
        queue.async { [self] in
            if running {
                startTimer()
            } else {
                stopTimer()
                detector.send(.stopped)
            }
        }
    }

    /// Probes now, retrying after a short pause while the result is a single failure.
    /// `ifTrusted` runs on the main thread only when trust is confirmed.
    func confirmTrust(ifTrusted: @escaping @MainActor @Sendable () -> Void) {
        queue.async { [self] in probeUntilSettled(ifTrusted: ifTrusted) }
    }

    private func probeUntilSettled(ifTrusted: @escaping @MainActor @Sendable () -> Void) {
        guard !detector.isRevoked else { return }
        let trusted = isTrusted()
        if detector.send(.probed(trusted: trusted)) { return revoke() }
        if trusted {
            Task { @MainActor in ifTrusted() }
            return
        }
        queue.asyncAfter(deadline: .now() + Timing.revocationRetryDelay) { [self] in probeUntilSettled(ifTrusted: ifTrusted) }
    }

    private func startTimer() {
        guard timer == nil, !detector.isRevoked else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Timing.revocationProbeInterval, repeating: Timing.revocationProbeInterval)
        timer.setEventHandler { [weak self] in
            guard let self, !detector.isRevoked else { return }
            if detector.send(.probed(trusted: isTrusted())) { revoke() }
        }
        timer.resume()
        self.timer = timer
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func revoke() {
        stopTimer()
        onRevoked()
    }
}

//// All mutable state is confined to `queue`, which is why `@unchecked Sendable` is safe here.
//////////////////
