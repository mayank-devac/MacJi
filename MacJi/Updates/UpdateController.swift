//
//  UpdateController.swift
//  MacJi
//
//  Created: 2026-11-26
//  Owns the Sparkle updater: start, Check Now, the automatic-check toggle and the last check
//  date, published for Settings, and the gentle reminder of an update found in the background.
//  Ported from Octopus: octopus/Updates/SparkleConnector.swift
//

import AppKit
import Combine
import Sparkle

@MainActor
final class UpdateController: ObservableObject {
    private let driverDelegate = BackgroundAppUpdateDriver()
    private let controller: SPUStandardUpdaterController
    private enum State {
        case idle
        case starting
        case observing([NSKeyValueObservation])
    }

    private var state = State.idle

    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecks: Bool
    @Published private(set) var lastCheckDate: Date?
    /// The version of an update a scheduled check found and is waiting to show; `nil` when none.
    @Published private(set) var waitingUpdate: String?

    init() {
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil,
                                                  userDriverDelegate: driverDelegate)
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        driverDelegate.onWaitingUpdateChanged = { [weak self] in self?.waitingUpdate = $0 }
    }

    ////////////////////
    //// Start
    /// Started from `applicationDidFinishLaunching`, never in tests. Sparkle shows its own alert
    /// if the configuration is broken (missing feed or key), so a bad build fails visibly.
    // SPUUpdater is main-actor bound and posts its KVO changes on the main thread.

    func start() {
        guard case .idle = state else { return }
        state = .starting
        controller.startUpdater()
        let updater = controller.updater
        state = .observing([
            updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
                MainActor.assumeIsolated { self?.canCheckForUpdates = updater.canCheckForUpdates }
            },
            updater.observe(\.lastUpdateCheckDate, options: [.initial, .new]) { [weak self] updater, _ in
                MainActor.assumeIsolated { self?.lastCheckDate = updater.lastUpdateCheckDate }
            },
        ])
        automaticallyChecks = updater.automaticallyChecksForUpdates
    }

    //////////////////

    func checkForUpdates() {
        start()
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    /// Sparkle stores this in its own `SUEnableAutomaticChecks` key; Info.plist makes it default on.
    func setAutomaticallyChecks(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
        automaticallyChecks = enabled
    }
}

////////////////////
//// Background-app update alerts
/// MacJi has no Dock icon. For such an app a scheduled check shows Sparkle's alert behind the
/// app the user is in (only right after launch does it come to the front), so the update was
/// never seen. Sparkle now shows it only when it would be in focus; otherwise MacJi reminds
/// gently (a dot on the rocket and a menu row), and Check for Updates brings the alert forward.
// The reminder clears once the user has seen the alert or the update session ends.

@MainActor
private final class BackgroundAppUpdateDriver: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    var onWaitingUpdateChanged: (String?) -> Void = { _ in }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                              andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        guard !handleShowingUpdate, !state.userInitiated else { return }
        onWaitingUpdateChanged(update.displayVersionString)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        onWaitingUpdateChanged(nil)
    }

    func standardUserDriverWillFinishUpdateSession() {
        onWaitingUpdateChanged(nil)
    }
}

//////////////////
