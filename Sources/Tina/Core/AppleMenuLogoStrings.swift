// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct AppleMenuLogoStrings {
    let title: String
    let caption: String
    let chooseImage: String
    let removeImage: String
    let imageImportFailed: String
    let imageRemoveFailed: String
    private let styleLabels: [AppleMenuLogoStyle: String]

    func label(for style: AppleMenuLogoStyle) -> String {
        styleLabels[style] ?? ""
    }

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return Self(title: "Apple menu logo",
                        caption: "The style appears when the menu bar is always visible. Click the logo to open the Apple menu as usual.",
                        chooseImage: "Choose Image…",
                        removeImage: "Remove Image",
                        imageImportFailed: "Couldn’t open the selected image.",
                        imageRemoveFailed: "Couldn’t remove the image.",
                        styleLabels: [.system: "System", .rainbow: "Classic Rainbow",
                                      .chrome: "Chrome", .silverGlass: "Silver Glass",
                                      .blueGlass: "Blue Glass", .frontApp: "Current App Icon",
                                      .battery: "Battery Indicator", .customColor: "Custom Color",
                                      .customEmoji: "Custom Emoji", .customImage: "Custom Image"])
        case .ptBR:
            return Self(title: "Logotipo do menu Apple",
                        caption: "O estilo aparece quando a barra de menus está sempre visível. Clique no logotipo para abrir o menu Apple como de costume.",
                        chooseImage: "Escolher imagem…",
                        removeImage: "Remover imagem",
                        imageImportFailed: "Não foi possível abrir a imagem selecionada.",
                        imageRemoveFailed: "Não foi possível remover a imagem.",
                        styleLabels: [.system: "Sistema", .rainbow: "Arco-íris clássico",
                                      .chrome: "Cromado", .silverGlass: "Vidro prateado",
                                      .blueGlass: "Vidro azul", .frontApp: "Ícone do app atual",
                                      .battery: "Indicador de bateria", .customColor: "Cor personalizada",
                                      .customEmoji: "Emoji personalizado", .customImage: "Imagem personalizada"])
        case .tr:
            return Self(title: "Apple menüsü logosu",
                        caption: "Stil, menü çubuğu her zaman görünür olduğunda gösterilir. Apple menüsünü her zamanki gibi açmak için logoya tıklayın.",
                        chooseImage: "Görüntü seç…",
                        removeImage: "Görüntüyü kaldır",
                        imageImportFailed: "Seçilen görüntü açılamadı.",
                        imageRemoveFailed: "Görüntü kaldırılamadı.",
                        styleLabels: [.system: "Sistem", .rainbow: "Klasik gökkuşağı",
                                      .chrome: "Krom", .silverGlass: "Gümüş cam",
                                      .blueGlass: "Mavi cam", .frontApp: "Geçerli uygulama simgesi",
                                      .battery: "Pil göstergesi", .customColor: "Özel renk",
                                      .customEmoji: "Özel emoji", .customImage: "Özel görüntü"])
        case .ru:
            return Self(title: "Логотип меню Apple",
                        caption: "Стиль отображается, если строка меню всегда видна. Нажмите на логотип, чтобы открыть меню Apple как обычно.",
                        chooseImage: "Выбрать изображение…",
                        removeImage: "Удалить изображение",
                        imageImportFailed: "Не удалось открыть выбранное изображение.",
                        imageRemoveFailed: "Не удалось удалить изображение.",
                        styleLabels: [.system: "Системный", .rainbow: "Классическая радуга",
                                      .chrome: "Хром", .silverGlass: "Серебристое стекло",
                                      .blueGlass: "Синее стекло", .frontApp: "Значок текущего приложения",
                                      .battery: "Индикатор батареи", .customColor: "Свой цвет",
                                      .customEmoji: "Свой эмодзи", .customImage: "Своё изображение"])
        case .es:
            return Self(title: "Logotipo del menú Apple",
                        caption: "El estilo aparece cuando la barra de menús está siempre visible. Haz clic en el logotipo para abrir el menú Apple como de costumbre.",
                        chooseImage: "Elegir imagen…",
                        removeImage: "Quitar imagen",
                        imageImportFailed: "No se pudo abrir la imagen seleccionada.",
                        imageRemoveFailed: "No se pudo quitar la imagen.",
                        styleLabels: [.system: "Sistema", .rainbow: "Arcoíris clásico",
                                      .chrome: "Cromado", .silverGlass: "Cristal plateado",
                                      .blueGlass: "Cristal azul", .frontApp: "Icono de la app actual",
                                      .battery: "Indicador de batería", .customColor: "Color personalizado",
                                      .customEmoji: "Emoji personalizado", .customImage: "Imagen personalizada"])
        case .sk:
            return Self(title: "Logo menu Apple",
                        caption: "Štýl sa zobrazí, keď je lišta stále viditeľná. Kliknutím na logo otvoríte menu Apple ako obvykle.",
                        chooseImage: "Vybrať obrázok…",
                        removeImage: "Odstrániť obrázok",
                        imageImportFailed: "Vybratý obrázok sa nepodarilo otvoriť.",
                        imageRemoveFailed: "Obrázok sa nepodarilo odstrániť.",
                        styleLabels: [.system: "Systém", .rainbow: "Klasická dúha",
                                      .chrome: "Chróm", .silverGlass: "Strieborné sklo",
                                      .blueGlass: "Modré sklo", .frontApp: "Ikona aktuálnej aplikácie",
                                      .battery: "Indikátor batérie", .customColor: "Vlastná farba",
                                      .customEmoji: "Vlastné emoji", .customImage: "Vlastný obrázok"])
        case .de:
            return Self(title: "Logo im Apple-Menü",
                        caption: "Der Stil wird angezeigt, wenn die Menüleiste immer sichtbar ist. Ein Klick auf das Logo öffnet wie gewohnt das Apple-Menü.",
                        chooseImage: "Bild auswählen …",
                        removeImage: "Bild entfernen",
                        imageImportFailed: "Das ausgewählte Bild konnte nicht geöffnet werden.",
                        imageRemoveFailed: "Das Bild konnte nicht entfernt werden.",
                        styleLabels: [.system: "System", .rainbow: "Klassischer Regenbogen",
                                      .chrome: "Chrom", .silverGlass: "Silberglas",
                                      .blueGlass: "Blauglas", .frontApp: "Symbol der aktiven App",
                                      .battery: "Batterieanzeige", .customColor: "Eigene Farbe",
                                      .customEmoji: "Eigenes Emoji", .customImage: "Eigenes Bild"])
        case .fr:
            return Self(title: "Logo du menu Apple",
                        caption: "Le style s’affiche lorsque la barre des menus est toujours visible. Cliquez sur le logo pour ouvrir le menu Apple comme d’habitude.",
                        chooseImage: "Choisir une image…",
                        removeImage: "Supprimer l’image",
                        imageImportFailed: "Impossible d’ouvrir l’image sélectionnée.",
                        imageRemoveFailed: "Impossible de supprimer l’image.",
                        styleLabels: [.system: "Système", .rainbow: "Arc-en-ciel classique",
                                      .chrome: "Chrome", .silverGlass: "Verre argenté",
                                      .blueGlass: "Verre bleu", .frontApp: "Icône de l’app active",
                                      .battery: "Indicateur de batterie", .customColor: "Couleur personnalisée",
                                      .customEmoji: "Emoji personnalisé", .customImage: "Image personnalisée"])
        case .it:
            return Self(title: "Logo del menu Apple",
                        caption: "Lo stile appare quando la barra dei menu è sempre visibile. Fai clic sul logo per aprire il menu Apple come di consueto.",
                        chooseImage: "Scegli immagine…",
                        removeImage: "Rimuovi immagine",
                        imageImportFailed: "Impossibile aprire l’immagine selezionata.",
                        imageRemoveFailed: "Impossibile rimuovere l’immagine.",
                        styleLabels: [.system: "Sistema", .rainbow: "Arcobaleno classico",
                                      .chrome: "Cromato", .silverGlass: "Vetro argentato",
                                      .blueGlass: "Vetro blu", .frontApp: "Icona dell’app attiva",
                                      .battery: "Indicatore batteria", .customColor: "Colore personalizzato",
                                      .customEmoji: "Emoji personalizzata", .customImage: "Immagine personalizzata"])
        case .ja:
            return Self(title: "Appleメニューのロゴ",
                        caption: "メニューバーが常に表示されているときにスタイルが適用されます。ロゴをクリックすると通常どおりAppleメニューが開きます。",
                        chooseImage: "画像を選択…",
                        removeImage: "画像を削除",
                        imageImportFailed: "選択した画像を開けませんでした。",
                        imageRemoveFailed: "画像を削除できませんでした。",
                        styleLabels: [.system: "システム", .rainbow: "クラシックレインボー",
                                      .chrome: "クローム", .silverGlass: "シルバーガラス",
                                      .blueGlass: "ブルーガラス", .frontApp: "現在のアプリアイコン",
                                      .battery: "バッテリーインジケータ", .customColor: "カスタムカラー",
                                      .customEmoji: "カスタム絵文字", .customImage: "カスタム画像"])
        case .ko:
            return Self(title: "Apple 메뉴 로고",
                        caption: "메뉴 막대가 항상 표시될 때 스타일이 적용됩니다. 로고를 클릭하면 평소처럼 Apple 메뉴가 열립니다.",
                        chooseImage: "이미지 선택…",
                        removeImage: "이미지 제거",
                        imageImportFailed: "선택한 이미지를 열 수 없습니다.",
                        imageRemoveFailed: "이미지를 제거할 수 없습니다.",
                        styleLabels: [.system: "시스템", .rainbow: "클래식 무지개",
                                      .chrome: "크롬", .silverGlass: "은색 유리",
                                      .blueGlass: "파란색 유리", .frontApp: "현재 앱 아이콘",
                                      .battery: "배터리 표시기", .customColor: "사용자 지정 색상",
                                      .customEmoji: "사용자 지정 이모지", .customImage: "사용자 지정 이미지"])
        case .uk:
            return Self(title: "Логотип меню Apple",
                        caption: "Стиль відображається, якщо смуга меню завжди видима. Натисніть логотип, щоб відкрити меню Apple як завжди.",
                        chooseImage: "Вибрати зображення…",
                        removeImage: "Видалити зображення",
                        imageImportFailed: "Не вдалося відкрити вибране зображення.",
                        imageRemoveFailed: "Не вдалося видалити зображення.",
                        styleLabels: [.system: "Системний", .rainbow: "Класична веселка",
                                      .chrome: "Хром", .silverGlass: "Сріблясте скло",
                                      .blueGlass: "Синє скло", .frontApp: "Іконка поточної програми",
                                      .battery: "Індикатор батареї", .customColor: "Власний колір",
                                      .customEmoji: "Власний емодзі", .customImage: "Власне зображення"])
        case .zhHans:
            return Self(title: "Apple 菜单标志",
                        caption: "菜单栏始终可见时才会应用样式。点击标志仍可正常打开 Apple 菜单。",
                        chooseImage: "选择图像…",
                        removeImage: "移除图像",
                        imageImportFailed: "无法打开所选图像。",
                        imageRemoveFailed: "无法移除图像。",
                        styleLabels: [.system: "系统", .rainbow: "经典彩虹",
                                      .chrome: "镀铬金属", .silverGlass: "银色玻璃",
                                      .blueGlass: "蓝色玻璃", .frontApp: "当前 App 图标",
                                      .battery: "电量指示器", .customColor: "自定义颜色",
                                      .customEmoji: "自定义 Emoji", .customImage: "自定义图像"])
        case .zhTW, .zhHK:
            return Self(title: "Apple 選單標誌",
                        caption: "選單列持續顯示時才會套用樣式。按一下標誌即可照常開啟 Apple 選單。",
                        chooseImage: "選擇影像…",
                        removeImage: "移除影像",
                        imageImportFailed: "無法開啟選取的影像。",
                        imageRemoveFailed: "無法移除影像。",
                        styleLabels: [.system: "系統", .rainbow: "經典彩虹",
                                      .chrome: "鍍鉻金屬", .silverGlass: "銀色玻璃",
                                      .blueGlass: "藍色玻璃", .frontApp: "目前 App 圖示",
                                      .battery: "電量指示器", .customColor: "自訂顏色",
                                      .customEmoji: "自訂 Emoji", .customImage: "自訂影像"])
        }
    }
}
