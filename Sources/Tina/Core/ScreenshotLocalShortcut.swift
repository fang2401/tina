// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox

enum ScreenshotLocalShortcut: String, CaseIterable {
    case copy, paste, copyMarks, pasteMarks, save, saveAs, undo, redo, pin, discard
    case fit, actual, zoomIn, zoomOut, refresh, toggleLine, thinner, thicker
    case decrement, increment, delete, confirm, cancel
    case selectAll, pinCopy, replace, close, pinUndo, pinRedo, edit, pinRefresh, escape
    case left, right, down, up

    enum Scope: String, CaseIterable { case editor, pin }
    static let storageKey = "screenshotLocalShortcuts"

    var scope: Scope {
        switch self {
        case .selectAll, .pinCopy, .replace, .close, .pinUndo, .pinRedo, .edit,
             .pinRefresh, .escape, .left, .right, .down, .up: return .pin
        default: return .editor
        }
    }

    var standard: GlobalShortcut {
        func key(_ code: Int, _ modifiers: GlobalShortcutModifiers = []) -> GlobalShortcut {
            GlobalShortcut(keyCode: Int64(code), modifiers: modifiers)
        }
        switch self {
        case .copy, .pinCopy: return key(kVK_ANSI_C, .command)
        case .paste, .replace: return key(kVK_ANSI_V, .command)
        case .copyMarks: return key(kVK_ANSI_C, [.command, .shift])
        case .pasteMarks: return key(kVK_ANSI_V, [.command, .shift])
        case .save: return key(kVK_ANSI_S, .command)
        case .saveAs: return key(kVK_ANSI_S, [.command, .shift])
        case .undo, .pinUndo: return key(kVK_ANSI_Z, .command)
        case .redo, .pinRedo: return key(kVK_ANSI_Z, [.command, .shift])
        case .pin: return key(kVK_ANSI_P, .command)
        case .discard: return key(kVK_Delete, .command)
        case .fit: return key(kVK_ANSI_0, .command)
        case .actual: return key(kVK_ANSI_1, .command)
        case .zoomIn: return key(kVK_ANSI_Equal, .command)
        case .zoomOut: return key(kVK_ANSI_Minus, .command)
        case .refresh, .pinRefresh: return key(kVK_F5)
        case .toggleLine: return key(kVK_Tab)
        case .thinner: return key(kVK_ANSI_LeftBracket)
        case .thicker: return key(kVK_ANSI_RightBracket)
        case .decrement: return key(kVK_ANSI_Minus)
        case .increment: return key(kVK_ANSI_Equal)
        case .delete: return key(kVK_Delete)
        case .confirm: return key(kVK_Return)
        case .cancel, .escape: return key(kVK_Escape)
        case .selectAll: return key(kVK_ANSI_A, .command)
        case .close: return key(kVK_ANSI_W, .command)
        case .edit: return key(kVK_Space)
        case .left: return key(kVK_LeftArrow)
        case .right: return key(kVK_RightArrow)
        case .down: return key(kVK_DownArrow)
        case .up: return key(kVK_UpArrow)
        }
    }

    // The original handlers tolerate extra modifiers and secondary keys.
    static func original(_ key: GlobalShortcut, in scope: Scope,
                         pinCharacter: String? = nil, drawingPolyline: Bool = false) -> Self? {
        let code = Int(key.keyCode)
        let flags = key.modifiers
        let shift = flags.contains(.shift)
        if scope == .pin {
            if flags.contains(.command) {
                if let pinCharacter {
                    switch pinCharacter.lowercased() {
                    case "a": return .selectAll
                    case "c": return .pinCopy
                    case "v": return .replace
                    case "w": return .close
                    case "z": return shift ? .pinRedo : .pinUndo
                    default: break
                    }
                } else {
                    switch code {
                    case kVK_ANSI_A: return .selectAll
                    case kVK_ANSI_C: return .pinCopy
                    case kVK_ANSI_V: return .replace
                    case kVK_ANSI_W: return .close
                    case kVK_ANSI_Z: return shift ? .pinRedo : .pinUndo
                    default: break
                    }
                }
            }
            switch code {
            case kVK_Space where !flags.hasPrimaryModifier: return .edit
            case kVK_F5: return .pinRefresh
            case kVK_Escape: return .escape
            case kVK_LeftArrow: return .left
            case kVK_RightArrow: return .right
            case kVK_DownArrow: return .down
            case kVK_UpArrow: return .up
            default: return nil
            }
        }
        if flags.contains(.command) {
            switch code {
            case kVK_ANSI_C: return shift ? .copyMarks : .copy
            case kVK_ANSI_V: return shift ? .pasteMarks : .paste
            case kVK_ANSI_S: return shift ? .saveAs : .save
            case kVK_ANSI_Z: return shift ? .redo : .undo
            case kVK_ANSI_P: return .pin
            case kVK_Delete, kVK_ForwardDelete: return .discard
            case kVK_ANSI_0: return .fit
            case kVK_ANSI_1: return .actual
            case kVK_ANSI_Equal: return .zoomIn
            case kVK_ANSI_Minus: return .zoomOut
            default: return nil
            }
        }
        switch code {
        case kVK_F5: return .refresh
        case kVK_Tab: return .toggleLine
        case kVK_ANSI_LeftBracket: return .thinner
        case kVK_ANSI_RightBracket: return .thicker
        case kVK_ANSI_Minus: return .decrement
        case kVK_ANSI_Equal: return .increment
        case kVK_Delete where drawingPolyline: return .delete
        case kVK_Delete, kVK_ForwardDelete: return flags.hasPrimaryModifier ? nil : .delete
        case kVK_Return, kVK_ANSI_KeypadEnter: return flags.hasPrimaryModifier ? nil : .confirm
        case kVK_Escape where !flags.hasPrimaryModifier: return .cancel
        default: return nil
        }
    }

    struct Bindings {
        private(set) var overrides: [ScreenshotLocalShortcut: GlobalShortcut] = [:]

        init(_ raw: String?) {
            for entry in (raw ?? "").split(separator: ",") {
                let pair = entry.split(separator: "=", maxSplits: 1)
                guard pair.count == 2, let action = ScreenshotLocalShortcut(rawValue: String(pair[0])),
                      let key = GlobalShortcut(storageValue: String(pair[1]), requiringModifier: false),
                      overrides[action] == nil else { continue }
                _ = assign(key, to: action)
            }
        }

        var storage: String {
            allCases.compactMap { action in
                overrides[action].map { "\(action.rawValue)=\($0.storageValue)" }
            }.joined(separator: ",")
        }

        func owner(_ key: GlobalShortcut, in scope: Scope) -> ScreenshotLocalShortcut? {
            overrides.first { $0.key.scope == scope && $0.value == key }?.key
        }

        func displaced(_ action: ScreenshotLocalShortcut?, by key: GlobalShortcut) -> Bool {
            guard let action, let replacement = overrides[action] else { return false }
            return replacement != key
        }

        // Reserve defaults even when displaced so each row can reset independently.
        mutating func assign(_ key: GlobalShortcut?, to action: ScreenshotLocalShortcut) -> ScreenshotLocalShortcut? {
            if let key {
                if let other = owner(key, in: action.scope) ?? original(key, in: action.scope),
                   other != action { return other }
            }
            overrides[action] = key == action.standard ? nil : key
            return nil
        }
    }

    static func paused(recording: Bool, editing: Bool, marked: Bool) -> Bool {
        recording || editing || marked
    }

    @MainActor static func paused(in window: NSWindow, recording: Bool, editing: Bool) -> Bool {
        let responder = window.firstResponder
        return paused(recording: recording, editing: editing || responder is NSText,
                      marked: (responder as? NSTextInputClient)?.hasMarkedText() == true)
    }
}
