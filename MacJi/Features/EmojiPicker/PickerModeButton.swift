//
//  PickerModeButton.swift
//  MacJi
//
//  Created: 2026-12-19
//  The one button left of the picker's search field that switches Emoji, Symbols and
//  Emoticons: click for the next, Shift-click for the previous, hold or right-click for a menu
//  of all.
//

import AppKit
import SwiftUI

struct PickerModeButton: View {
    let tab: PickerTab
    let tabs: [PickerTab]
    let onCycle: (_ forward: Bool) -> Void
    let onSelect: (PickerTab) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    @GestureState private var isTracking = false
    @State private var pressed = false
    @State private var menuOpenedByHold = false
    @State private var ringProgress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?

    private var next: PickerTab { tab.step(in: tabs, forward: true) }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PickerMetrics.searchCornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            Group {
                if tab == .emoji {
                    Image(SymbolNames.menuBarImage)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: PickerMetrics.modeGlyphSize, height: PickerMetrics.modeGlyphSize)
                } else {
                    Text(tab.modeGlyph)
                }
            }
            .font(.system(size: PickerMetrics.modeGlyphSize, weight: .semibold))
            .foregroundStyle(.secondary)
            .id(tab)
            .transition(glyphTransition)
        }
        .animation(reduceMotion ? PanelMotion.modeFade : PanelMotion.modeRoll, value: tab)
        .frame(width: PickerMetrics.headerButtonWidth, height: PickerMetrics.searchHeight)
        .clipped()
        .background {
            shape.fill(hovered || pressed ? Palette.hoverFill : Palette.searchFill)
        }
        .overlay {
            shape.stroke(Palette.searchStroke, lineWidth: 1)
            shape.trim(from: 0, to: ringProgress)
                .stroke(Palette.categorySelected, lineWidth: PickerMetrics.modeRingWidth)
        }
        .contentShape(shape)
        .scaleEffect(pressed && !reduceMotion ? PanelMotion.pressedScale : 1)
        .animation(PanelMotion.press, value: pressed)
        .onHover { hovered = $0 }
        .gesture(pressGesture)
        .onChange(of: isTracking) { _, tracking in
            // A cancelled press (the menu took the mouse-up) never reaches onEnded. Reset on a
            // later turn, so a normal release is always handled by onEnded first.
            guard !tracking else { return }
            Task { @MainActor in endPress() }
        }
        .contextMenu {
            ForEach(tabs) { mode in
                Toggle(mode.title, isOn: Binding(get: { mode == tab }, set: { _ in onSelect(mode) }))
            }
        }
        .help(PickerStrings.modeHelp(current: tab.title, next: next.title))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PickerStrings.modeLabel)
        .accessibilityValue(tab.title)
        .accessibilityHint(PickerStrings.modeHint(next: next.title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onCycle(true) }
        .accessibilityActions {
            ForEach(tabs) { mode in Button(mode.title) { onSelect(mode) } }
        }
        .onDisappear { endPress() }
    }

    /// The old glyph rolls up and out while the new one comes in from below.
    private var glyphTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                              removal: .move(edge: .top).combined(with: .opacity))
    }

    ////////////////////
    //// Click, Shift-click and hold
    /// A press that lasts `modeHoldDuration` opens the menu of every mode while the mouse is still
    /// down, so the user can drag to a mode and release on it. That release belongs to the menu:
    /// once the menu has opened, the same press can neither click nor start a new hold, whether
    // SwiftUI then ends the gesture or cancels it. Releasing outside the button cancels.

    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTracking) { _, tracking, _ in tracking = true }
            .onChanged { _ in
                guard !pressed, !menuOpenedByHold else { return }
                beginPress()
            }
            .onEnded { value in
                let clicked = pressed && !menuOpenedByHold
                    && CGRect(x: 0, y: 0, width: PickerMetrics.headerButtonWidth, height: PickerMetrics.searchHeight)
                        .contains(value.location)
                endPress()
                if clicked { onCycle(!NSEvent.modifierFlags.contains(.shift)) }
            }
    }

    private func beginPress() {
        pressed = true
        let fill = PanelMotion.modeHoldDuration - PanelMotion.modeHoldRingDelay
        withAnimation(.linear(duration: fill).delay(PanelMotion.modeHoldRingDelay)) { ringProgress = 1 }
        holdTask?.cancel()
        holdTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(PanelMotion.modeHoldDuration))
            guard !Task.isCancelled else { return }
            menuOpenedByHold = true
            pressed = false
            clearRing()
            showAllModes()
            // `popUp` returns once the menu closes. The menu took the mouse-up, so SwiftUI may
            // never end this press; with the button up it is over, and the next click must count.
            if NSEvent.pressedMouseButtons == 0 { endPress() }
        }
    }

    private func endPress() {
        holdTask?.cancel()
        holdTask = nil
        pressed = false
        menuOpenedByHold = false
        clearRing()
    }

    //// The ring starts after `modeHoldRingDelay`, so a quick click shows none of it.
    //////////////////

    private func clearRing() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { ringProgress = 0 }
    }

    private func showAllModes() {
        let items = tabs.enumerated().map { index, mode in
            ActionMenu.Item(title: "\(mode.modeGlyph)  \(mode.title)", isChecked: mode == tab,
                            commandKey: String(index + 1)) { onSelect(mode) }
        }
        // The menu rows hold their target weakly, so keep it alive until `popUp` returns.
        let menu = ActionMenu(items)
        withExtendedLifetime(menu) { menu.popUpAtPointer() }
    }
}
