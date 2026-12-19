//
//  PermissionStatus.swift
//  MacJi
//
//  Created: 2026-11-26
//  Observable state of what MacJi may see: the Accessibility grant and the background app
//  whose Secure Input pauses MacJi. Updated by system notifications, never by a polling timer.
//

import AppKit
import ApplicationServices

@MainActor
final class PermissionStatus: ObservableObject {
    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    /// A background app holding Secure Input, which hides every key from MacJi; `nil` when none.
    @Published private(set) var secureInputHolder: SecureInputHolder?

    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []
    private var secureInputCheck: Task<Void, Never>?
    /// The last app in front other than MacJi. With the picker or Settings in front, a password
    /// field still focused in the app the user came from is not a background lock.
    private var workingAppPID: pid_t?

    ////////////////////
    //// Observe instead of polling
    /// macOS posts "com.apple.accessibility.api" whenever any app's Accessibility grant changes;
    /// the trust value catches up a moment later, so it is re-read after a short delay.
    /// App switches, quits and MacJi becoming active are cheap extra moments to re-read both values
    /// (the user usually comes back from System Settings by clicking MacJi's window). Secure Input
    /// is read again only after the switch settles: the app just left still holds it for a moment,
    // which used to report Terminal as blocking MacJi right after leaving it.

    func start() {
        guard observers.isEmpty else { return }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.accessibility.api")) { status in
            status.refreshAccessibility()
            Task { @MainActor [weak status] in
                try? await Task.sleep(for: .seconds(Timing.permissionRecheckDelay))
                status?.refreshAccessibility()
            }
        }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { $0.refreshAfterSwitch() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didTerminateApplicationNotification) { $0.refreshAfterSwitch() }
        observe(NotificationCenter.default, NSApplication.didBecomeActiveNotification) { $0.refreshAfterSwitch() }
        refresh()
    }

    func stop() {
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        secureInputCheck?.cancel()
        secureInputCheck = nil
    }

    //// Revocation inside a running app is caught by EventTapPermissionWatch, not here:
    //// AXIsProcessTrusted() keeps returning true after the grant is removed.
    //////////////////

    func refresh() {
        refreshAccessibility()
        refreshSecureInput()
    }

    private func refreshAfterSwitch() {
        refreshAccessibility()
        secureInputCheck?.cancel()
        secureInputCheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Timing.secureInputSettleDelay))
            guard !Task.isCancelled else { return }
            self?.refreshSecureInput()
        }
    }

    /// A key reached MacJi's tap, which no key does while any app holds Secure Input, so a
    /// "Paused by …" left from before is re-read on the next turn (never inside the tap callback).
    func keyReachedTap() {
        guard secureInputHolder != nil else { return }
        Task { @MainActor [weak self] in self?.refreshSecureInput() }
    }

    private func refreshAccessibility() {
        let granted = AXIsProcessTrusted()
        if granted != accessibilityGranted { accessibilityGranted = granted }
    }

    private func refreshSecureInput() {
        if let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           frontmost != ProcessInfo.processInfo.processIdentifier {
            workingAppPID = frontmost
        }
        let holder = SecureInput.blocker(SecureInput.holder(), frontmostPID: workingAppPID)
        if holder != secureInputHolder { secureInputHolder = holder }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor (PermissionStatus) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self)
            }
        }
        observers.append((center, token))
    }
}
