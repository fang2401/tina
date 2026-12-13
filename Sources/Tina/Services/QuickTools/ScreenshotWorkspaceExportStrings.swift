// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct ScreenshotWorkspaceExportStrings {
    let format, quality, border, metadata, open, background, failed: String

    init() {
        switch L10n.shared.language {
        case .enUS, .nl, .cs, .ca:
            (format, quality, border, metadata, open, background, failed) = ("Format", "Quality", "Border", "Resolution metadata", "Open with…", "Choose an opaque background", "Cannot encode this size or format")
        case .ptBR:
            (format, quality, border, metadata, open, background, failed) = ("Formato", "Qualidade", "Borda", "Metadados de resolução", "Abrir com…", "Escolha um fundo opaco", "Não é possível codificar este tamanho ou formato")
        case .tr:
            (format, quality, border, metadata, open, background, failed) = ("Biçim", "Kalite", "Kenarlık", "Çözünürlük meta verisi", "Birlikte aç…", "Opak bir arka plan seçin", "Bu boyut veya biçim kodlanamıyor")
        case .ru:
            (format, quality, border, metadata, open, background, failed) = ("Формат", "Качество", "Рамка", "Метаданные разрешения", "Открыть в…", "Выберите непрозрачный фон", "Не удалось закодировать этот размер или формат")
        case .es:
            (format, quality, border, metadata, open, background, failed) = ("Formato", "Calidad", "Borde", "Metadatos de resolución", "Abrir con…", "Elige un fondo opaco", "No se puede codificar este tamaño o formato")
        case .sk:
            (format, quality, border, metadata, open, background, failed) = ("Formát", "Kvalita", "Okraj", "Metadáta rozlíšenia", "Otvoriť v…", "Vyberte nepriehľadné pozadie", "Túto veľkosť alebo formát nemožno zakódovať")
        case .de:
            (format, quality, border, metadata, open, background, failed) = ("Format", "Qualität", "Rahmen", "Auflösungsmetadaten", "Öffnen mit…", "Deckenden Hintergrund wählen", "Größe oder Format kann nicht kodiert werden")
        case .fr:
            (format, quality, border, metadata, open, background, failed) = ("Format", "Qualité", "Bordure", "Métadonnées de résolution", "Ouvrir avec…", "Choisir un fond opaque", "Impossible d’encoder cette taille ou ce format")
        case .it:
            (format, quality, border, metadata, open, background, failed) = ("Formato", "Qualità", "Bordo", "Metadati risoluzione", "Apri con…", "Scegli uno sfondo opaco", "Impossibile codificare questa dimensione o formato")
        case .ja:
            (format, quality, border, metadata, open, background, failed) = ("形式", "品質", "枠線", "解像度のメタデータ", "このアプリで開く…", "不透明な背景を選択してください", "このサイズまたは形式でエンコードできません")
        case .ko:
            (format, quality, border, metadata, open, background, failed) = ("형식", "품질", "테두리", "해상도 메타데이터", "다음으로 열기…", "불투명한 배경을 선택하세요", "이 크기 또는 형식으로 인코딩할 수 없습니다")
        case .uk:
            (format, quality, border, metadata, open, background, failed) = ("Формат", "Якість", "Рамка", "Метадані роздільності", "Відкрити в…", "Виберіть непрозоре тло", "Не вдалося закодувати цей розмір або формат")
        case .zhHans:
            (format, quality, border, metadata, open, background, failed) = ("格式", "质量", "边框", "分辨率元数据", "打开方式…", "请选择不透明背景", "无法编码此尺寸或格式")
        case .zhTW, .zhHK:
            (format, quality, border, metadata, open, background, failed) = ("格式", "品質", "邊框", "解析度中繼資料", "打開方式…", "請選擇不透明背景", "無法編碼此尺寸或格式")
        }
    }
}
