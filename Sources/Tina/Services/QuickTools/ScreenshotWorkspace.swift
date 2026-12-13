// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The same action identifiers are used by the command bar, panel and launchers.
/// Local inputs deliberately don't go through the screen recording permission gate.
enum ScreenshotWorkspaceAction: String, CaseIterable {
    case window, presets, clipboard, files, manager, visibility, undo, unlock
    case whiteboard, transparent, finish, scan

    func title(language: AppLanguage) -> String {
        let shot = FeatureStrings.screenshot(language)
        let sources = FeatureStrings.commandBar(language)
        let board = ScreenshotWhiteboardStrings.localized(language)
        let pins = PinLabel.labels(language)
        switch self {
        case .window: return ScreenshotAutomationStrings().window
        case .presets: return ScreenshotAutomationStrings().presets
        case .clipboard: return shot.pinButton + " · " + sources.sourceClipboard
        case .files: return shot.pinButton + " · " + sources.sourceFiles
        case .manager: return pins[PinLabel.pins.rawValue] + " · " + pins[PinLabel.group.rawValue]
        case .visibility: return pins[PinLabel.hidden.rawValue] + " ⇄ " + pins[PinLabel.show.rawValue]
        case .undo: return L10n.shared.s.menuUndo + " · " + L10n.shared.s.menuClose
        case .unlock: return pins[PinLabel.unlock.rawValue]
        case .whiteboard: return board.title
        case .transparent: return board.title + " · " + board.desktop
        case .finish: return shot.done + " · " + board.title
        case .scan: return L10n.shared.s.qrScanName + " · " + sources.sourceFiles
        }
    }

    var symbol: String {
        switch self {
        case .window: return "macwindow"
        case .presets: return "slider.horizontal.3"
        case .clipboard: return "pin"
        case .files: return "photo.on.rectangle"
        case .manager: return "square.grid.2x2"
        case .visibility: return "eye"
        case .undo: return "arrow.uturn.backward"
        case .unlock: return "lock.open"
        case .whiteboard: return "rectangle.and.pencil.and.ellipsis"
        case .transparent: return "pencil.tip"
        case .finish: return "stop.circle"
        case .scan: return "barcode.viewfinder"
        }
    }

    var available: Bool {
        guard AppFeature.screenshot.isAvailable else { return false }
        switch self {
        case .finish: return ScreenshotWhiteboard.shared.isActive
        case .undo: return ScreenshotPinController.shared.canUndo
        case .visibility, .unlock: return !ScreenshotPinController.shared.pins.isEmpty
        case .scan: return AppFeature.screenOCR.isAvailable
        default: return true
        }
    }

    func perform() {
        guard available else { return }
        MainActor.assumeIsolated {
            switch self {
            case .window: ScreenshotPrecisionCapture.captureFrontWindow()
            case .presets: ScreenshotAutomation.shared.showPresets()
            case .clipboard: ScreenshotPinImport.shared.readClipboard(receive: Self.pin)
            case .files: ScreenshotPinImport.shared.readFiles(receive: Self.pin)
            case .manager: ScreenshotPinController.shared.showManager()
            case .visibility: ScreenshotPinController.shared.toggleVisibility()
            case .undo: ScreenshotPinController.shared.undoClose()
            case .unlock: ScreenshotPinController.shared.unlockAll()
            case .whiteboard: ScreenshotWhiteboard.shared.startStatic()
            case .transparent: ScreenshotWhiteboard.shared.startTransparent()
            case .finish: ScreenshotWhiteboard.shared.finish()
            case .scan:
                ScreenshotPinImport.shared.readFiles { input in
                    ScreenshotRecognition.shared.recognize(image: input.image, codes: true)
                }
            }
        }
    }

    static func pin(_ input: ScreenshotPinInput) {
        guard AppFeature.screenshot.isAvailable else { return }
        if !ScreenshotPinController.shared.pin(input: input) {
            QuickToolHUD.show(icon: "pin.slash", message: pinText(.memory))
        }
    }

    static func showMenu() {
        guard AppFeature.screenshot.isAvailable else { return }
        let menu = NSMenu()
        for action in allCases {
            menu.pinAction(action.title(language: L10n.shared.language)) { action.perform() }
            menu.items.last?.isEnabled = action.available
        }
        menu.autoenablesItems = false
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

struct ScreenshotWorkspaceMenu: View {
    @ObservedObject private var language = L10n.shared
    @ObservedObject private var board = ScreenshotWhiteboard.shared

    var body: some View {
        Menu {
            ForEach(ScreenshotWorkspaceAction.allCases, id: \.self) { action in
                Button {
                    appDelegate()?.closePopover()
                    DispatchQueue.main.async { action.perform() }
                } label: {
                    Label(action.title(language: language.language), systemImage: action.symbol)
                }
                .disabled(!action.available)
            }
        } label: {
            Label(pinText(.pins) + " · " + board.labels.title, systemImage: "pin")
        }
    }
}
