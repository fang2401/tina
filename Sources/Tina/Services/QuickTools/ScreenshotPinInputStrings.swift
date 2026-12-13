// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct ScreenshotPinInputStrings {
    let busy, none, failed, copyFailed, copyAll, paths, spacing, padding, empty, select, area: String

    static func strings(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return Self(busy: "Recognizing…", none: "No codes found", failed: "Recognition failed", copyFailed: "Copy failed", copyAll: "Copy all", paths: "Paths", spacing: "Line spacing", padding: "Padding", empty: "Empty or unsupported input", select: "Select a passage", area: "Scan area")
        case .ptBR:
            return Self(busy: "Reconhecendo…", none: "Nenhum código", failed: "Falha no reconhecimento", copyFailed: "Falha ao copiar", copyAll: "Copiar tudo", paths: "Caminhos", spacing: "Entrelinha", padding: "Margem", empty: "Entrada vazia ou incompatível", select: "Selecione um trecho", area: "Área de leitura")
        case .tr:
            return Self(busy: "Taranıyor…", none: "Kod bulunamadı", failed: "Tanıma başarısız", copyFailed: "Kopyalanamadı", copyAll: "Tümünü kopyala", paths: "Yollar", spacing: "Satır aralığı", padding: "Dolgu", empty: "Boş veya desteklenmeyen giriş", select: "Bir bölüm seçin", area: "Tarama alanı")
        case .ru:
            return Self(busy: "Распознавание…", none: "Коды не найдены", failed: "Ошибка распознавания", copyFailed: "Не удалось скопировать", copyAll: "Копировать всё", paths: "Пути", spacing: "Интервал", padding: "Отступ", empty: "Пустые или неподдерживаемые данные", select: "Выберите фрагмент", area: "Область сканирования")
        case .es:
            return Self(busy: "Reconociendo…", none: "Sin códigos", failed: "Error de reconocimiento", copyFailed: "Error al copiar", copyAll: "Copiar todo", paths: "Rutas", spacing: "Interlineado", padding: "Margen", empty: "Entrada vacía o incompatible", select: "Selecciona un fragmento", area: "Área de escaneo")
        case .sk:
            return Self(busy: "Rozpoznávanie…", none: "Žiadne kódy", failed: "Rozpoznanie zlyhalo", copyFailed: "Kopírovanie zlyhalo", copyAll: "Kopírovať všetko", paths: "Cesty", spacing: "Riadkovanie", padding: "Odsadenie", empty: "Prázdny alebo nepodporovaný vstup", select: "Vyberte úryvok", area: "Oblasť skenovania")
        case .de:
            return Self(busy: "Erkennung läuft…", none: "Keine Codes gefunden", failed: "Erkennung fehlgeschlagen", copyFailed: "Kopieren fehlgeschlagen", copyAll: "Alles kopieren", paths: "Pfade", spacing: "Zeilenabstand", padding: "Innenabstand", empty: "Leere oder nicht unterstützte Eingabe", select: "Abschnitt auswählen", area: "Scanbereich")
        case .fr:
            return Self(busy: "Reconnaissance…", none: "Aucun code", failed: "Échec de la reconnaissance", copyFailed: "Échec de la copie", copyAll: "Tout copier", paths: "Chemins", spacing: "Interligne", padding: "Marge", empty: "Entrée vide ou non prise en charge", select: "Sélectionner un extrait", area: "Zone à scanner")
        case .it:
            return Self(busy: "Riconoscimento…", none: "Nessun codice", failed: "Riconoscimento fallito", copyFailed: "Copia non riuscita", copyAll: "Copia tutto", paths: "Percorsi", spacing: "Interlinea", padding: "Margine", empty: "Input vuoto o non supportato", select: "Seleziona un brano", area: "Area di scansione")
        case .ja:
            return Self(busy: "認識中…", none: "コードなし", failed: "認識失敗", copyFailed: "コピー失敗", copyAll: "すべてコピー", paths: "パス", spacing: "行間", padding: "余白", empty: "空または未対応の入力", select: "範囲を選択", area: "認識範囲")
        case .ko:
            return Self(busy: "인식 중…", none: "코드 없음", failed: "인식 실패", copyFailed: "복사 실패", copyAll: "모두 복사", paths: "경로", spacing: "줄 간격", padding: "여백", empty: "비어 있거나 지원되지 않는 입력", select: "부분 선택", area: "스캔 영역")
        case .uk:
            return Self(busy: "Розпізнавання…", none: "Коди не знайдено", failed: "Помилка розпізнавання", copyFailed: "Не вдалося скопіювати", copyAll: "Копіювати все", paths: "Шляхи", spacing: "Інтервал", padding: "Відступ", empty: "Порожні або непідтримувані дані", select: "Виберіть фрагмент", area: "Область сканування")
        case .zhHans:
            return Self(busy: "正在识别…", none: "未识别到码", failed: "识别失败", copyFailed: "复制失败", copyAll: "复制全部", paths: "路径", spacing: "行距", padding: "内边距", empty: "内容为空或不支持", select: "请选择片段", area: "识别区域")
        case .zhTW, .zhHK:
            return Self(busy: "正在辨識…", none: "未辨識到條碼", failed: "辨識失敗", copyFailed: "複製失敗", copyAll: "全部複製", paths: "路徑", spacing: "行距", padding: "內距", empty: "內容為空或不支援", select: "請選取片段", area: "辨識區域")
        }
    }
}
