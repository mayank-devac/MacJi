//
//  PermissionSection.swift
//  MacJi
//
//  Created: 2026-11-26
//  Accessibility status with a Grant Access button, and "Paused by …" with How to fix… while a
//  background app's Secure Input blocks keyboard access. Both update live from PermissionStatus.
//

import SwiftUI

struct PermissionSection: View {
    let accessibilityGranted: Bool
    let secureInputHolder: SecureInputHolder?
    let onGrantAccess: () -> Void
    let onHowToFix: (SecureInputHolder) -> Void

    var body: some View {
        Section {
            if accessibilityGranted {
                SettingsStatusRow(symbol: SymbolNames.granted, tint: Palette.granted,
                                  title: SettingsStrings.accessibilityTitle, detail: SettingsStrings.accessibilityGranted)
            } else {
                SettingsStatusRow(symbol: SymbolNames.attention, tint: Palette.attention,
                                  title: SettingsStrings.accessibilityTitle, detail: SettingsStrings.accessibilityMissing,
                                  actionTitle: SettingsStrings.grantAccess, action: onGrantAccess)
            }
            if let holder = secureInputHolder {
                SettingsStatusRow(symbol: SymbolNames.menuBarPaused, tint: Palette.paused,
                                  title: PermissionStrings.pausedBy(holder.name), titleTint: Palette.paused,
                                  detail: PermissionStrings.blocking(holder.name),
                                  actionTitle: PermissionStrings.howToFix, action: { onHowToFix(holder) })
            }
        }
        .animation(PanelMotion.settingsReveal, value: accessibilityGranted)
        .animation(PanelMotion.settingsReveal, value: secureInputHolder)
    }
}
