// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct ScreenshotAnnotationStrings {
    let unavailable: String
    let warning: String
    let repair: String
    let review: String

    static var current: Self {
        switch L10n.shared.language {
        case .enUS, .nl, .cs, .ca: return Self(unavailable: "Source unavailable. Choose a new image.", warning: "Blur and mosaic may leave details readable. Use a solid cover for secrets. Earlier clipboard and history copies remain unchanged.", repair: "Repair background", review: "Check cover")
        case .zhHans: return Self(unavailable: "来源不可用，请重新选择图片。", warning: "模糊和马赛克仍可能被辨认，敏感信息请用实色遮挡。历史与剪贴板中的旧副本不会改变。", repair: "背景修补", review: "复核遮挡")
        case .zhTW, .zhHK: return Self(unavailable: "來源不可用，請重新選取圖片。", warning: "模糊和馬賽克仍可能被辨認，敏感資訊請用實色遮擋。歷史和剪貼簿中的舊副本不會改變。", repair: "背景修補", review: "檢查遮擋")
        case .ja: return Self(unavailable: "元の画像がありません。画像を選んでください。", warning: "ぼかしやモザイクでも読める場合があります。機密情報は塗りつぶしてください。履歴とクリップボードの古いコピーは変わりません。", repair: "背景を修復", review: "マスクを確認")
        case .ko: return Self(unavailable: "원본을 사용할 수 없습니다. 이미지를 선택하세요.", warning: "흐림과 모자이크로도 내용이 보일 수 있습니다. 기밀 정보는 단색으로 가리세요. 기록과 클립보드의 기존 사본은 유지됩니다.", repair: "배경 복구", review: "가림 확인")
        case .fr: return Self(unavailable: "Source indisponible. Choisissez une image.", warning: "Le flou et la mosaïque peuvent rester lisibles. Masquez les secrets par un aplat. Les anciennes copies du presse-papiers et de l’historique restent intactes.", repair: "Réparer le fond", review: "Vérifier le masque")
        case .de: return Self(unavailable: "Quelle fehlt. Bild auswählen.", warning: "Unschärfe und Mosaik können lesbar bleiben. Vertrauliches deckend übermalen. Alte Kopien in Verlauf und Zwischenablage bleiben erhalten.", repair: "Hintergrund reparieren", review: "Maske prüfen")
        case .es: return Self(unavailable: "Origen no disponible. Elige una imagen.", warning: "El desenfoque y el mosaico pueden ser legibles. Tapa los secretos con color sólido. Las copias anteriores del historial y portapapeles no cambian.", repair: "Reparar fondo", review: "Revisar máscara")
        case .it: return Self(unavailable: "Origine non disponibile. Scegli un’immagine.", warning: "Sfocatura e mosaico possono restare leggibili. Copri i segreti con un colore pieno. Le vecchie copie negli appunti e nella cronologia restano invariate.", repair: "Ripara sfondo", review: "Verifica maschera")
        case .ptBR: return Self(unavailable: "Origem indisponível. Escolha uma imagem.", warning: "O desfoque e o mosaico podem ser legíveis. Cubra segredos com cor sólida. Cópias anteriores no histórico e na área de transferência não mudam.", repair: "Reparar fundo", review: "Verificar máscara")
        case .tr: return Self(unavailable: "Kaynak yok. Bir resim seçin.", warning: "Bulanıklık ve mozaik okunabilir kalabilir. Gizli bilgileri düz renkle kapatın. Geçmişteki ve panodaki eski kopyalar değişmez.", repair: "Arka planı onar", review: "Maskeyi denetle")
        case .ru: return Self(unavailable: "Источник недоступен. Выберите изображение.", warning: "Размытие и мозаика могут быть читаемы. Закрасьте секретные данные сплошным цветом. Старые копии в истории и буфере не изменятся.", repair: "Восстановить фон", review: "Проверить маску")
        case .uk: return Self(unavailable: "Джерело недоступне. Виберіть зображення.", warning: "Розмиття й мозаїка можуть залишатися читабельними. Закрийте таємні дані суцільним кольором. Старі копії в історії та буфері не зміняться.", repair: "Відновити тло", review: "Перевірити маску")
        case .sk: return Self(unavailable: "Zdroj nie je dostupný. Vyberte obrázok.", warning: "Rozmazanie a mozaika môžu zostať čitateľné. Tajné údaje prekryte plnou farbou. Staré kópie v histórii a schránke sa nezmenia.", repair: "Opraviť pozadie", review: "Overiť masku")
        }
    }
}

struct ScreenshotBrushStrings {
    let styles, palette, nib, new, load, export, invalid, wheel: String

    static var current: Self {
        switch L10n.shared.language {
        case .enUS, .nl, .cs, .ca:
            return Self(styles: "Styles", palette: "Palette", nib: "Nib", new: "New", load: "Import", export: "Export", invalid: "Invalid palette or file error", wheel: "Scroll over a color for opacity or over width for nibs")
        case .zhHans:
            return Self(styles: "标注样式", palette: "调色板", nib: "笔尖", new: "新建", load: "导入", export: "导出", invalid: "色板无效或文件错误", wheel: "在色块上滚动调整透明度，在粗细上滚动切换笔尖")
        case .zhTW, .zhHK:
            return Self(styles: "標註樣式", palette: "調色盤", nib: "筆尖", new: "新增", load: "匯入", export: "匯出", invalid: "色盤無效或檔案錯誤", wheel: "在色塊上捲動調整透明度，在粗細上捲動切換筆尖")
        case .ja:
            return Self(styles: "スタイル", palette: "パレット", nib: "ペン先", new: "新規", load: "読み込む", export: "書き出す", invalid: "パレットが無効かファイルエラーです", wheel: "色の上でスクロールして不透明度、太さの上でペン先を変更")
        case .ko:
            return Self(styles: "스타일", palette: "팔레트", nib: "펜촉", new: "새로 만들기", load: "가져오기", export: "내보내기", invalid: "잘못된 팔레트 또는 파일 오류", wheel: "색상 위에서 스크롤하면 불투명도, 굵기 위에서는 펜촉 변경")
        case .fr:
            return Self(styles: "Styles", palette: "Palette", nib: "Pointe", new: "Créer", load: "Importer", export: "Exporter", invalid: "Palette invalide ou erreur de fichier", wheel: "Défilez sur la couleur pour l’opacité, sur la largeur pour la pointe")
        case .de:
            return Self(styles: "Stile", palette: "Palette", nib: "Spitze", new: "Neu", load: "Importieren", export: "Exportieren", invalid: "Ungültige Palette oder Dateifehler", wheel: "Scrollen über Farbe ändert Deckkraft, über Breite die Spitze")
        case .es:
            return Self(styles: "Estilos", palette: "Paleta", nib: "Punta", new: "Nueva", load: "Importar", export: "Exportar", invalid: "Paleta no válida o error de archivo", wheel: "Desplaza sobre el color para la opacidad y sobre el ancho para la punta")
        case .it:
            return Self(styles: "Stili", palette: "Tavolozza", nib: "Punta", new: "Nuova", load: "Importa", export: "Esporta", invalid: "Tavolozza non valida o errore file", wheel: "Scorri sul colore per l’opacità e sullo spessore per la punta")
        case .ptBR:
            return Self(styles: "Estilos", palette: "Paleta", nib: "Ponta", new: "Nova", load: "Importar", export: "Exportar", invalid: "Paleta inválida ou erro de arquivo", wheel: "Role sobre a cor para opacidade ou sobre a largura para a ponta")
        case .tr:
            return Self(styles: "Stiller", palette: "Palet", nib: "Uç", new: "Yeni", load: "İçe aktar", export: "Dışa aktar", invalid: "Geçersiz palet veya dosya hatası", wheel: "Opaklık için renk, uç için kalınlık üzerinde kaydırın")
        case .ru:
            return Self(styles: "Стили", palette: "Палитра", nib: "Перо", new: "Создать", load: "Импорт", export: "Экспорт", invalid: "Ошибка палитры или файла", wheel: "Прокрутка над цветом меняет непрозрачность, над толщиной — перо")
        case .uk:
            return Self(styles: "Стилі", palette: "Палітра", nib: "Перо", new: "Створити", load: "Імпорт", export: "Експорт", invalid: "Помилка палітри або файлу", wheel: "Прокрутка над кольором змінює непрозорість, над товщиною — перо")
        case .sk:
            return Self(styles: "Štýly", palette: "Paleta", nib: "Hrot", new: "Nová", load: "Importovať", export: "Exportovať", invalid: "Neplatná paleta alebo chyba súboru", wheel: "Posúvaním nad farbou zmeníte krytie, nad šírkou hrot")
        }
    }
}
