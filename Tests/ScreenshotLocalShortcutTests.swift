// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox

enum ScreenshotLocalShortcutTests {
    static func run(_ suite: TestSuite) {
        typealias Action = ScreenshotLocalShortcut
        for action in Action.allCases {
            suite.expect(Action.original(action.standard, in: action.scope) == action,
                         "default shortcut for \(action)")
        }
        let letter = GlobalShortcut(keyCode: Int64(kVK_ANSI_G), modifiers: [])
        let chord = GlobalShortcut(keyCode: Int64(kVK_ANSI_G), modifiers: [.option, .command])
        var bindings = Action.Bindings(nil)
        suite.expect(bindings.assign(letter, to: .save) == nil, "bare letter accepted")
        suite.expect(bindings.assign(chord, to: .copy) == nil, "modified key accepted")
        suite.expect(bindings.assign(letter, to: .copy) == .save, "conflict identifies owner")
        suite.expect(bindings.assign(letter, to: .edit) == nil, "pin is independent")
        suite.expect(bindings.assign(Action.save.standard, to: .copy) == .save,
                     "displaced defaults stay available for reset")
        let restored = Action.Bindings(bindings.storage)
        suite.expect(restored.owner(letter, in: .pin) == .edit && restored.owner(letter, in: .editor) == .save,
                     "scope survives round trip")
        suite.expect(restored.owner(chord, in: .editor) == .copy, "rejection leaves old binding intact")
        suite.expect(bindings.assign(nil, to: .save) == nil && bindings.owner(letter, in: .editor) == nil,
                     "reset removes override")
        suite.expect(restored.displaced(.save, by: Action.save.standard)
                     && !bindings.displaced(.save, by: Action.save.standard),
                     "old command is suppressed until reset")
        let delete = GlobalShortcut(keyCode: Int64(kVK_Delete), modifiers: .control)
        suite.expect(Action.original(delete, in: .editor, drawingPolyline: true) == .delete
                     && Action.original(delete, in: .editor) == nil, "modified delete only undoes a polyline")
        let imported = Action.Bindings("save=:5,copy=:5,pin=unknown:7,undo=:-1,bad=:2")
        suite.expect(imported.overrides == [.save: letter], "ignore malformed and duplicate imports")
        let enter = GlobalShortcut(keyCode: Int64(kVK_ANSI_KeypadEnter), modifiers: .shift)
        suite.expect(Action.original(enter, in: .editor) == .confirm, "shift keypad enter alias")
        suite.expect(Action.original(chord, in: .pin, pinCharacter: "C") == .pinCopy,
                     "pin command follows layout")
        suite.expect(Action.original(chord, in: .editor) == nil, "unrelated commands pass through")
        suite.expect(!Action.paused(recording: false, editing: false, marked: false), "idle input routes")
        suite.expect(Action.paused(recording: true, editing: false, marked: false), "recorder owns input")
        suite.expect(Action.paused(recording: false, editing: true, marked: false), "text owns input")
        suite.expect(Action.paused(recording: false, editing: false, marked: true), "IME owns input")
    }
}
