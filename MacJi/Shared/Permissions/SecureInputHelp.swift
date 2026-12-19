//
//  SecureInputHelp.swift
//  MacJi
//
//  Created: 2026-12-19
//  Explains how to release Secure Input when another app's lock pauses MacJi: an alert worded
//  for the app that holds it, opened by How to fix… in the menu and in Settings.
//

import AppKit

@MainActor
enum SecureInputHelp {
    /// MacJi is an accessory app, so it comes to the front first; otherwise the alert would
    /// open behind the app the user is in.
    static func show(for holder: SecureInputHolder) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = PermissionStrings.pausedBy(holder.name)
        alert.informativeText = "\(PermissionStrings.blocking(holder.name)) \(holder.turnOffSteps)"
        alert.runModal()
    }
}
