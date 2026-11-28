//
//  TextAliasUndo.swift
//  MacJi
//
//  Created: 2026-11-29
//  Delete pressed right after a text alias converted puts back what you typed (→ back to ->),
//  once. A pure state machine so the rule is unit-tested.
//

import Foundation

struct TextAliasUndo {
    /// Whether Delete still means "undo the conversion" or is an ordinary Delete.
    enum State: Equatable {
        case idle
        /// The key just typed completed this alias; nothing has been typed since.
        case justConverted(TextAliasConverter.Conversion)
    }

    enum Event: Equatable {
        /// An alias completed and its replacement was typed into the app.
        case converted(TextAliasConverter.Conversion)
        /// A key reached the controller from another app, before anything else handled it.
        case pressed(TypedKey)
        /// The typed text can no longer be trusted: a click, an app switch, a panel insert.
        case forgotTyping
    }

    /// What the controller types in place of the Delete key.
    struct Restore: Equatable {
        /// Characters of the replacement, just before the caret, to delete.
        let deleteCount: Int
        let text: String
    }

    private(set) var state = State.idle

    ////////////////////
    //// Transitions
    /// Only Delete straight after a conversion restores it, and only once: the restore returns to
    /// idle, so a second Delete removes a character as usual. Any other key or interruption ends
    /// the chance without an effect.
    // A new conversion replaces the one before, so each chained alias undoes on its own.

    @discardableResult
    mutating func send(_ event: Event) -> Restore? {
        switch (state, event) {
        case (_, .converted(let conversion)):
            state = .justConverted(conversion)
            return nil
        case (.justConverted(let conversion), .pressed(.deleteBackward)):
            state = .idle
            return Restore(deleteCount: conversion.replacement.count, text: conversion.typed)
        case (.justConverted, .pressed), (.justConverted, .forgotTyping):
            state = .idle
            return nil
        case (.idle, .pressed), (.idle, .forgotTyping):
            return nil
        }
    }

    //// The machine touches nothing; the controller types the restore through the tap.
    //////////////////
}
