// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

enum ScreenshotWorkspaceEntry {
    static func title(_ language: AppLanguage) -> String {
        switch language {
        case .enUS, .nl, .cs, .ca: return "Screenshot Workspace"
        case .ptBR: return "Área de capturas"
        case .tr: return "Ekran görüntüsü çalışma alanı"
        case .ru: return "Рабочая область снимков"
        case .es: return "Espacio de capturas"
        case .sk: return "Pracovný priestor snímok"
        case .de: return "Screenshot-Arbeitsbereich"
        case .fr: return "Espace de captures"
        case .it: return "Area di lavoro catture"
        case .ja: return "スクリーンショット作業領域"
        case .ko: return "스크린샷 작업 공간"
        case .uk: return "Робоча область знімків"
        case .zhHans: return "截图工作区"
        case .zhTW: return "截圖工作區"
        case .zhHK: return "截圖工作區"
        }
    }
}

/// Keep the workspace beside its host without changing stored control IDs.
enum NotchControlShortcut: Identifiable, Equatable {
    case control(NotchControlItem)
    case workspace

    var id: String {
        switch self {
        case .control(let item): return item.id
        case .workspace: return "screenshotWorkspace"
        }
    }

    static func shortcuts(for items: [NotchControlItem]) -> [Self] {
        var shortcuts: [Self] = []
        for item in items where !item.isLevel && item != .music {
            shortcuts.append(.control(item))
            if item == .screenshot { shortcuts.append(.workspace) }
        }
        return shortcuts
    }
}
