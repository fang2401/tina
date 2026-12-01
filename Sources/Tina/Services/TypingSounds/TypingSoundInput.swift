// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Carbon.HIToolbox
import CoreGraphics
import IOKit.hidsystem

/// A physical location, not a character. Nothing translates the current
/// layout or reads Unicode from the event. Only accepted press/release pairs
/// can request a sample; the held set is cleared at every policy boundary.
struct TypingSoundInput {
    struct Sample: Equatable {
        let key: String
        let category: String
        let released: Bool
        let mouse: Bool
    }

    private enum Contact: Hashable {
        case key(Int)
        case click(String)
    }

    private var held: Set<Contact> = []

    mutating func reset() { held.removeAll(keepingCapacity: true) }

    mutating func sample(type: CGEventType, keyCode: Int = 0, flags: CGEventFlags = [],
                         repeated: Bool = false, modifiers: Bool, mouse: Bool) -> Sample? {
        let contact: Contact
        let key: String
        let category: String
        let released: Bool
        let isMouse: Bool
        switch type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp:
            guard mouse else { return nil }
            key = type == .leftMouseDown || type == .leftMouseUp ? "left" : "right"
            contact = .click(key)
            category = key
            released = type == .leftMouseUp || type == .rightMouseUp
            isMouse = true
        case .keyDown, .keyUp, .flagsChanged:
            guard (0 ... 127).contains(keyCode), !repeated else { return nil }
            contact = .key(keyCode)
            let modifier = Self.modifier(keyCode)
            if let modifier {
                guard modifiers, type == .flagsChanged else { return nil }
                key = modifier.name
                category = "modifier"
                // Caps Lock produces a flags change for toggling, not a
                // physical press/release pair, so play a single click.
                if keyCode == kVK_CapsLock {
                    return Sample(key: key, category: category, released: false, mouse: false)
                }
                released = flags.rawValue & modifier.mask == 0
            } else {
                guard type != .flagsChanged else { return nil }
                (key, category) = Self.keys[keyCode] ?? ("default", "default")
                released = type == .keyUp
            }
            isMouse = false
        default:
            return nil
        }
        if released {
            guard held.remove(contact) != nil else { return nil }
        } else {
            guard held.insert(contact).inserted else { return nil }
        }
        return Sample(key: key, category: category, released: released, mouse: isMouse)
    }

    static func observing(_ event: CGEvent, _ observe: (CGEvent) -> Void) -> Unmanaged<CGEvent> {
        observe(event)
        return Unmanaged.passUnretained(event)
    }

    static func volume(_ master: Double, _ channel: Double) -> Float {
        guard master.isFinite, channel.isFinite else { return 0 }
        return Float(min(1, max(0, master)) * min(1, max(0, channel)))
    }

    private static func modifier(_ code: Int) -> (name: String, mask: UInt64)? {
        switch code {
        case kVK_Shift: return ("shiftLeft", UInt64(NX_DEVICELSHIFTKEYMASK))
        case kVK_RightShift: return ("shiftRight", UInt64(NX_DEVICERSHIFTKEYMASK))
        case kVK_Control: return ("ctrlLeft", UInt64(NX_DEVICELCTLKEYMASK))
        case kVK_RightControl: return ("ctrlRight", UInt64(NX_DEVICERCTLKEYMASK))
        case kVK_Option: return ("optionLeft", UInt64(NX_DEVICELALTKEYMASK))
        case kVK_RightOption: return ("optionRight", UInt64(NX_DEVICERALTKEYMASK))
        case kVK_Command: return ("command", UInt64(NX_DEVICELCMDKEYMASK))
        case kVK_RightCommand: return ("command", UInt64(NX_DEVICERCMDKEYMASK))
        case kVK_Function: return ("fn", CGEventFlags.maskSecondaryFn.rawValue)
        case kVK_CapsLock: return ("capsLock", CGEventFlags.maskAlphaShift.rawValue)
        default: return nil
        }
    }

    private static let keys: [Int: (String, String)] = {
        var keys: [Int: (String, String)] = [:]
        func add(_ category: String, _ pairs: [(Int, String)]) {
            for (code, name) in pairs { keys[code] = (name, category) }
        }
        // Standard ANSI physical positions are the sample names in keyboard
        // manifests. They are independent of what the user actually types.
        add("default", [
            (kVK_ANSI_A, "a"), (kVK_ANSI_B, "b"), (kVK_ANSI_C, "c"), (kVK_ANSI_D, "d"),
            (kVK_ANSI_E, "e"), (kVK_ANSI_F, "f"), (kVK_ANSI_G, "g"), (kVK_ANSI_H, "h"),
            (kVK_ANSI_I, "i"), (kVK_ANSI_J, "j"), (kVK_ANSI_K, "k"), (kVK_ANSI_L, "l"),
            (kVK_ANSI_M, "m"), (kVK_ANSI_N, "n"), (kVK_ANSI_O, "o"), (kVK_ANSI_P, "p"),
            (kVK_ANSI_Q, "q"), (kVK_ANSI_R, "r"), (kVK_ANSI_S, "s"), (kVK_ANSI_T, "t"),
            (kVK_ANSI_U, "u"), (kVK_ANSI_V, "v"), (kVK_ANSI_W, "w"), (kVK_ANSI_X, "x"),
            (kVK_ANSI_Y, "y"), (kVK_ANSI_Z, "z"), (kVK_ANSI_0, "0"), (kVK_ANSI_1, "1"),
            (kVK_ANSI_2, "2"), (kVK_ANSI_3, "3"), (kVK_ANSI_4, "4"), (kVK_ANSI_5, "5"),
            (kVK_ANSI_6, "6"), (kVK_ANSI_7, "7"), (kVK_ANSI_8, "8"), (kVK_ANSI_9, "9")
        ])
        add("default", [
            (kVK_ANSI_Equal, "="), (kVK_ANSI_Minus, "-"), (kVK_ANSI_LeftBracket, "["),
            (kVK_ANSI_RightBracket, "]"), (kVK_ANSI_Semicolon, ";"), (kVK_ANSI_Quote, "'"),
            (kVK_ANSI_Comma, ","), (kVK_ANSI_Period, "."), (kVK_ANSI_Slash, "/"),
            (kVK_ANSI_Backslash, "\\"), (kVK_ANSI_Grave, "`"),
            (kVK_ANSI_Keypad0, "0"), (kVK_ANSI_Keypad1, "1"), (kVK_ANSI_Keypad2, "2"),
            (kVK_ANSI_Keypad3, "3"), (kVK_ANSI_Keypad4, "4"), (kVK_ANSI_Keypad5, "5"),
            (kVK_ANSI_Keypad6, "6"), (kVK_ANSI_Keypad7, "7"), (kVK_ANSI_Keypad8, "8"),
            (kVK_ANSI_Keypad9, "9"), (kVK_ANSI_KeypadDecimal, "."),
            (kVK_ANSI_KeypadMultiply, "*"), (kVK_ANSI_KeypadPlus, "+"),
            (kVK_ANSI_KeypadDivide, "/"), (kVK_ANSI_KeypadMinus, "-"), (kVK_ANSI_KeypadEquals, "=")
        ])
        add("large", [(kVK_Space, "space"), (kVK_Return, "enter"), (kVK_ANSI_KeypadEnter, "enter"),
                      (kVK_Delete, "del"), (kVK_Tab, "tab"), (kVK_ANSI_KeypadClear, "clear")])
        add("navigation", [(kVK_LeftArrow, "arrLeft"), (kVK_RightArrow, "arrRight"),
                           (kVK_UpArrow, "arrUp"), (kVK_DownArrow, "arrDown"),
                           (kVK_Escape, "esc"), (kVK_Home, "home"), (kVK_End, "end"),
                           (kVK_PageUp, "pgUp"), (kVK_PageDown, "pgDn"), (kVK_ForwardDelete, "delete")])
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9,
                            kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17,
                            kVK_F18, kVK_F19, kVK_F20]
        add("navigation", functionKeys.enumerated().map { ($0.element, "f\($0.offset + 1)") })
        return keys
    }()
}
