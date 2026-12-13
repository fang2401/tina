// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI
import Carbon.HIToolbox

struct ScreenshotLocalShortcutSettings: View {
    private typealias Action = ScreenshotLocalShortcut
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(Action.storageKey) private var raw = ""
    @AppStorage(DefaultsKey.screenshotToolShortcuts) private var tools = ""
    @State private var issue: (Action, String)?
    @State private var recording: Action?

    private var strings: ScreenshotFeatureStrings { FeatureStrings.screenshot(l10n.language) }

    var body: some View {
        let bindings = Action.Bindings(raw)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Action.Scope.allCases, id: \.self) { scope in
                DisclosureGroup((scope == .editor ? strings.editButton : strings.pinButton)
                                + " · " + l10n.s.shortcutsPageTitle) {
                    ForEach(Action.allCases.filter { $0.scope == scope }, id: \.self) { action in
                        row(action, key: bindings.overrides[action])
                    }
                }
            }
            Button(l10n.s.shortcutReset) {
                raw = ""
                issue = nil
            }.disabled(raw.isEmpty)
        }
        .onChange(of: l10n.language) { _, _ in issue = nil }
    }

    private func row(_ action: Action, key: GlobalShortcut?) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(title(action))
                Spacer()
                if key != nil {
                    Button { assign(nil, to: action) } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(title(action) + " · " + l10n.s.shortcutReset)
                }
                ShortcutRecorderButton(
                    shortcut: key ?? action.standard, isEnabled: true,
                    waitingTitle: l10n.s.shortcutPressKeys, requiresModifier: false,
                    clearAction: { assign(nil, to: action) },
                    notCapturedAction: { issue = (action, l10n.s.shortcutNotCaptured) },
                    recordingChanged: { active in
                        recording = active ? action : nil
                        if active { issue = nil }
                    },
                    invalidAction: { issue = (action, l10n.s.shortcutNotCaptured) },
                    captureAction: { assign($0, to: action) })
                    .frame(width: 110)
                    .accessibilityLabel(title(action))
            }
            if let issue, issue.0 == action {
                Text(issue.1).font(.caption).foregroundStyle(.orange)
            } else if recording == action {
                Text(ShortcutRecordingCaption.text(l10n.s, canClear: true)).font(.caption)
            }
        }
    }

    private func assign(_ key: GlobalShortcut?, to action: Action) {
        var bindings = Action.Bindings(raw)
        let conflict: String?
        if let other = bindings.assign(key, to: action) {
            conflict = title(other)
        } else if let key, key != action.standard {
            conflict = externalConflict(key, scope: action.scope)
        } else {
            conflict = nil
        }
        if let conflict {
            issue = (action, String(format: l10n.s.shortcutConflictFormat, conflict))
        } else {
            raw = bindings.storage
            issue = nil
        }
    }

    private func externalConflict(_ key: GlobalShortcut, scope: Action.Scope) -> String? {
        if scope == .editor {
            if let tool = ScreenshotSupport.Tool.bindings(from: tools).first(where: { $0.value == key })?.key {
                return tool.screenshotTitle(strings)
            }
            if ScreenshotSupport.Tool.shortcutDigit(key) != nil ||
                ScreenshotSupport.Tool.shortcutDigit(key, capsLockOn: true) != nil {
                return strings.toolShortcutsTitle
            }
        }
        if key.modifiers.contains(.command) {
            if key.keyCode == kVK_ANSI_Q { return l10n.s.menuQuit }
            if key.keyCode == kVK_ANSI_W { return l10n.s.menuClose }
        }
        if let role = GlobalShortcutRole.conflict(for: key, excluding: nil) { return role.title(l10n.s) }
        if let title = WindowLayoutService.shared.shortcutConflictTitle(key) { return title }
        return key.conflictsWithSystemShortcut ? "macOS" : nil
    }

    private func title(_ action: Action) -> String {
        let s = l10n.s
        let t = strings
        switch action {
        case .copy, .pinCopy: return t.copyButton
        case .paste: return s.menuPaste
        case .copyMarks: return t.copyButton + " · " + labels.marks
        case .pasteMarks: return s.menuPaste + " · " + labels.marks
        case .save: return t.saveButton
        case .saveAs: return t.saveAsButton
        case .undo, .pinUndo: return s.menuUndo
        case .redo, .pinRedo: return s.menuRedo
        case .pin: return t.pinButton
        case .discard: return t.discardConfirm
        case .fit: return s.menuZoom + " · " + labels.fit
        case .actual: return s.menuZoom + " · 1:1"
        case .zoomIn: return s.menuZoom + " +"
        case .zoomOut: return s.menuZoom + " −"
        case .refresh, .pinRefresh: return s.homebrewRefresh
        case .toggleLine: return t.toolLine + " ⇄ " + t.toolArrow
        case .thinner: return t.strokeLabel + " −"
        case .thicker: return t.strokeLabel + " +"
        case .decrement: return t.toolCounter + " −"
        case .increment: return t.toolCounter + " +"
        case .delete: return s.actionRemove
        case .confirm: return labels.confirm
        case .cancel, .escape: return t.cancel + " / " + s.menuClose
        case .selectAll: return s.menuSelectAll
        case .replace: return labels.replace
        case .close: return s.menuClose
        case .edit: return t.editButton
        case .left: return labels.move + " ←"
        case .right: return labels.move + " →"
        case .down: return labels.move + " ↓"
        case .up: return labels.move + " ↑"
        }
    }

    private var labels: (marks: String, fit: String, confirm: String, replace: String, move: String) {
        switch l10n.language {
        case .enUS, .nl, .cs, .ca: return ("Annotations", "Fit", "Confirm", "Replace from clipboard", "Move")
        case .zhHans: return ("标注", "适应窗口", "确认", "从剪贴板替换", "移动")
        case .zhTW, .zhHK: return ("標註", "符合視窗", "確認", "從剪貼簿取代", "移動")
        case .ja: return ("注釈", "全体表示", "確定", "クリップボードから置換", "移動")
        case .ko: return ("주석", "창에 맞춤", "확인", "클립보드에서 교체", "이동")
        case .ptBR: return ("Anotações", "Ajustar", "Confirmar", "Substituir pela área de transferência", "Mover")
        case .tr: return ("Ek açıklamalar", "Sığdır", "Onayla", "Panodan değiştir", "Taşı")
        case .ru: return ("Аннотации", "Вписать", "Подтвердить", "Заменить из буфера обмена", "Сдвинуть")
        case .uk: return ("Анотації", "Вмістити", "Підтвердити", "Замінити з буфера обміну", "Перемістити")
        case .es: return ("Anotaciones", "Ajustar", "Confirmar", "Reemplazar desde el portapapeles", "Mover")
        case .sk: return ("Poznámky", "Prispôsobiť", "Potvrdiť", "Nahradiť zo schránky", "Presunúť")
        case .de: return ("Anmerkungen", "Einpassen", "Bestätigen", "Aus Zwischenablage ersetzen", "Verschieben")
        case .fr: return ("Annotations", "Ajuster", "Confirmer", "Remplacer depuis le presse-papiers", "Déplacer")
        case .it: return ("Annotazioni", "Adatta", "Conferma", "Sostituisci dagli appunti", "Sposta")
        }
    }
}
