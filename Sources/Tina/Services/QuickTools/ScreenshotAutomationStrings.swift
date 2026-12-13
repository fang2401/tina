// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

struct ScreenshotAutomationStrings {
    private let labels: [String]
    let shot = FeatureStrings.screenshot(L10n.shared.language)
    var presets: String { labels[0] }
    var run: String { labels[1] }
    var window: String { labels[2] }
    var fixed: String { labels[3] }
    var all: String { labels[4] }
    var history: String { labels[5] }
    var print: String { labels[6] }
    var confirm: String { labels[7] }
    var external: String { labels[8] }
    var excluded: String { labels[9] }
    var corners: String { labels[10] }
    var drag: String { labels[11] }
    var enabled: String { labels[12] }
    var duplicate: String { labels[13] }
    var retry: String { labels[14] }
    var choose: String { labels[15] }
    var conflict: String { labels[16] }
    var defaultPlan: String { labels[17] }

    var silent: String { labels[21] }

    init() {
        switch L10n.shared.language {
        case .enUS, .nl, .cs, .ca: labels = ["Presets", "Run", "Front window", "Fixed region", "All displays", "History", "Print", "Confirm", "Allow local CLI", "Exclude bundle IDs", "Hot corners", "Modifier drag", "Enabled", "Duplicate", "Retry", "Select display", "System hot corner", "Default", "Last region", "Each display separately", "Open with…", "Silent success"]
        case .ptBR: labels = ["Predefinições", "Executar", "Janela ativa", "Região fixa", "Todas as telas", "Histórico", "Imprimir", "Confirmar", "Permitir CLI local", "Excluir IDs de pacote", "Cantos de acesso rápido", "Arrastar com modificador", "Ativado", "Duplicar", "Tentar novamente", "Selecionar tela", "Canto do sistema", "Padrão", "Última região", "Cada tela separadamente", "Abrir com…", "Silenciar sucesso"]
        case .tr: labels = ["Ön ayarlar", "Çalıştır", "Ön pencere", "Sabit alan", "Tüm ekranlar", "Geçmiş", "Yazdır", "Onayla", "Yerel CLI izni", "Paket kimliklerini dışla", "Etkin köşeler", "Tuşla sürükle", "Etkin", "Çoğalt", "Yeniden dene", "Ekran seç", "Sistem köşesi", "Varsayılan", "Son bölge", "Her ekran ayrı", "Birlikte aç…", "Başarıda sessiz"]
        case .ru: labels = ["Пресеты", "Запустить", "Активное окно", "Заданная область", "Все экраны", "История", "Печать", "Подтверждение", "Разрешить локальный CLI", "Исключить ID пакетов", "Активные углы", "Перетаскивание с клавишей", "Включено", "Дублировать", "Повторить", "Выберите экран", "Системный угол", "По умолчанию", "Последняя область", "Каждый экран отдельно", "Открыть в…", "Без уведомления об успехе"]
        case .es: labels = ["Preajustes", "Ejecutar", "Ventana activa", "Área fija", "Todas las pantallas", "Historial", "Imprimir", "Confirmar", "Permitir CLI local", "Excluir ID de paquete", "Esquinas activas", "Arrastrar con modificador", "Activado", "Duplicar", "Reintentar", "Elegir pantalla", "Esquina del sistema", "Predeterminado", "Última región", "Cada pantalla por separado", "Abrir con…", "Silenciar éxito"]
        case .sk: labels = ["Predvoľby", "Spustiť", "Aktívne okno", "Pevná oblasť", "Všetky displeje", "História", "Tlačiť", "Potvrdiť", "Povoliť miestne CLI", "Vylúčiť ID balíkov", "Aktívne rohy", "Ťahanie s klávesom", "Zapnuté", "Duplikovať", "Skúsiť znova", "Vybrať displej", "Systémový roh", "Predvolené", "Posledná oblasť", "Každý displej zvlášť", "Otvoriť v…", "Bez oznámenia o úspechu"]
        case .de: labels = ["Voreinstellungen", "Ausführen", "Vorderstes Fenster", "Fester Bereich", "Alle Displays", "Verlauf", "Drucken", "Bestätigen", "Lokale CLI erlauben", "Bundle-IDs ausschließen", "Aktive Ecken", "Ziehen mit Sondertaste", "Aktiviert", "Duplizieren", "Erneut versuchen", "Display wählen", "Systemecke", "Standard", "Letzter Bereich", "Displays einzeln", "Öffnen mit…", "Erfolg nicht melden"]
        case .fr: labels = ["Préréglages", "Exécuter", "Fenêtre active", "Zone fixe", "Tous les écrans", "Historique", "Imprimer", "Confirmer", "Autoriser la CLI locale", "Exclure les ID de paquet", "Coins actifs", "Glisser avec modificateur", "Activé", "Dupliquer", "Réessayer", "Choisir un écran", "Coin système", "Par défaut", "Dernière zone", "Chaque écran séparément", "Ouvrir avec…", "Ne pas signaler la réussite"]
        case .it: labels = ["Predefiniti", "Esegui", "Finestra attiva", "Area fissa", "Tutti gli schermi", "Cronologia", "Stampa", "Conferma", "Consenti CLI locale", "Escludi ID bundle", "Angoli attivi", "Trascina con modificatore", "Attivo", "Duplica", "Riprova", "Scegli schermo", "Angolo di sistema", "Predefinito", "Ultima area", "Ogni schermo separatamente", "Apri con…", "Non notificare il successo"]
        case .ja: labels = ["プリセット", "実行", "最前面のウインドウ", "固定領域", "全ディスプレイ", "履歴", "印刷", "確認", "ローカルCLIを許可", "除外するバンドルID", "ホットコーナー", "修飾キーとドラッグ", "有効", "複製", "再試行", "画面を選択", "システムのコーナー", "デフォルト", "前回の領域", "ディスプレイごとに出力", "このアプリで開く…", "成功時に通知しない"]
        case .ko: labels = ["프리셋", "실행", "앞쪽 윈도우", "고정 영역", "모든 화면", "기록", "프린트", "확인", "로컬 CLI 허용", "번들 ID 제외", "핫 코너", "보조 키로 드래그", "활성화", "복제", "재시도", "화면 선택", "시스템 모서리", "기본값", "마지막 영역", "디스플레이별로 출력", "다음으로 열기…", "성공 알림 끄기"]
        case .uk: labels = ["Пресети", "Запустити", "Активне вікно", "Фіксована область", "Усі екрани", "Історія", "Друк", "Підтвердити", "Дозволити локальний CLI", "Виключити ID пакетів", "Активні кути", "Перетягування з клавішею", "Увімкнено", "Дублювати", "Повторити", "Виберіть екран", "Системний кут", "Типово", "Остання область", "Кожен екран окремо", "Відкрити за допомогою…", "Без сповіщення про успіх"]
        case .zhHans: labels = ["预设", "运行", "前台窗口", "固定区域", "所有屏幕", "历史记录", "打印", "确认", "允许本地命令行调用", "排除应用包标识", "触发角", "超级截屏", "启用", "创建副本", "重试", "选择屏幕", "系统触发角", "默认", "上次区域", "按屏幕分别输出", "用指定应用打开…", "成功时静默"]
        case .zhTW, .zhHK: labels = ["預設組合", "執行", "最前方視窗", "固定範圍", "所有螢幕", "歷史記錄", "列印", "確認", "允許本機命令列呼叫", "排除應用程式套件識別碼", "熱點", "修飾鍵拖曳截圖", "啟用", "製作副本", "重試", "選擇螢幕", "系統熱點", "預設", "上次範圍", "各螢幕分別輸出", "使用指定應用程式打開…", "成功時不通知"]
        }
    }

    func label(_ key: String) -> String {
        if let separator = key.firstIndex(of: ":") {
            return String(key[...separator]) + " " + label(String(key[key.index(after: separator)...]))
        }
        switch key {
        case "each": return labels[19]
        case "open": return labels[20]
        case "last": return labels[18]
        case "file": return FeatureStrings.commandBar(L10n.shared.language).sourceFiles
        case "clipboard": return FeatureStrings.commandBar(L10n.shared.language).sourceClipboard
        case "text": return shot.textPlaceholder
        case "html": return "HTML"
        case "region": return shot.captureButton
        case "window": return window
        case "screen": return shot.fullScreenCaptureButton
        case "scrolling": return shot.scrollingCaptureTitle
        case "fixed": return fixed
        case "all": return all
        case "copy": return shot.copyButton
        case "ocr": return shot.copyTextButton
        case "history": return history
        case "shelf": return shot.addToShelfButton
        case "pin": return shot.pinButton
        case "print": return print
        case "save": return shot.saveButton
        case "saveAs": return shot.saveAsButton
        case "edit": return shot.editButton
        default: return ScreenshotWorkspaceAction(rawValue: key)?.title(language: L10n.shared.language) ?? shot.captureFailed
        }
    }

    func preview(_ plan: ScreenshotPreset) -> String {
        let outputs = plan.destinations.sorted().map(label).joined(separator: " + ")
        var options: [String] = []
        if plan.source == "fixed", let ratio = plan.fixedRatio { options.append(ratio) }
        if let value = plan.includePointer { options.append(shot.pointerToggle + (value ? " ✓" : " ✗")) }
        if let value = plan.freeze { options.append(shot.freezeToggle + (value ? " ✓" : " ✗")) }
        if let value = plan.includeShadow { options.append(shot.shadowLabel + (value ? " ✓" : " ✗")) }
        if plan.silent == true { options.append(silent) }
        return (["\(label(plan.source)) · \(plan.delay)s → " + (plan.confirm || plan.localInput ? confirm + " → " : "") + outputs] + options).joined(separator: " · ")
    }
}
