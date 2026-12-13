// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Foundation

struct ClipboardCollectionsStrings {
    fileprivate(set) var title: String
    fileprivate(set) var allHistory: String
    fileprivate(set) var newCollection: String
    let editCollection: String
    let deleteCollection: String
    let nameLabel: String
    let namePlaceholder: String
    let colorLabel: String
    let iconLabel: String
    let addToCollection: String
    let removeFromCollection: String
    let moveLeft: String
    let moveRight: String
    let pinWindow: String
    let unpinWindow: String
    let switchToList: String
    let switchToCards: String
    let emptyCollection: String
    let noCollectionsYet: String
    let advancedPrivacy: String
    let accessibilityPasteHint: String
    let itemCountFormat: String
    fileprivate(set) var deleteConfirmFormat: String
    let deleteConfirmMessage: String
}

extension FeatureStrings {
    static func clipboardCollections(_ language: AppLanguage) -> ClipboardCollectionsStrings {
        switch language {
        case .nl:
            var text = ClipboardCollectionsStrings.enUS
            text.title = "Verzamelingen"
            text.allHistory = "Alle"
            text.newCollection = "Nieuwe verzameling"
            text.deleteConfirmFormat = "Verzameling “%@” verwijderen?"
            return text
        case .cs:
            var text = ClipboardCollectionsStrings.enUS
            text.title = "Sbírky"
            text.allHistory = "Vše"
            text.newCollection = "Nová sbírka"
            text.deleteConfirmFormat = "Smazat sbírku „%@“?"
            return text
        case .ca:
            var text = ClipboardCollectionsStrings.enUS
            text.title = "Col·leccions"
            text.allHistory = "Tot"
            text.newCollection = "Nova col·lecció"
            text.deleteConfirmFormat = "Vols suprimir la col·lecció “%@”?"
            return text
        case .enUS: return .enUS
        case .ptBR: return .ptBR
        case .tr: return .tr
        case .ru: return .ru
        case .es: return .es
        case .sk: return .sk
        case .de: return .de
        case .fr: return .fr
        case .it: return .it
        case .ja: return .ja
        case .ko: return .ko
        case .zhHans: return .zhHans
        case .zhTW: return .zhTW
        case .zhHK: return .zhHK
        case .uk: return .uk
        }
    }
}

extension ClipboardCollectionsStrings {
    static let enUS = ClipboardCollectionsStrings(
        title: "Collections",
        allHistory: "All",
        newCollection: "New Collection",
        editCollection: "Edit Collection",
        deleteCollection: "Delete Collection",
        nameLabel: "Name",
        namePlaceholder: "Collection name",
        colorLabel: "Color",
        iconLabel: "Icon",
        addToCollection: "Add to Collection",
        removeFromCollection: "Remove from Collection",
        moveLeft: "Move Left",
        moveRight: "Move Right",
        pinWindow: "Keep Bar Open",
        unpinWindow: "Auto-Hide Bar",
        switchToList: "Switch to List View",
        switchToCards: "Switch to Bottom Bar",
        emptyCollection: "No items in this collection yet.",
        noCollectionsYet: "Create collections to organize and keep snippets, links, images, and files.",
        advancedPrivacy: "Advanced & Privacy",
        accessibilityPasteHint: "Grant Accessibility permission to paste directly into the active app. Without it, picks copy to the clipboard.",
        itemCountFormat: "%d items",
        deleteConfirmFormat: "Delete collection \"%@\"?",
        deleteConfirmMessage: "Items in this collection will stay in your clipboard history."
    )

    static let ptBR = ClipboardCollectionsStrings(
        title: "Coleções",
        allHistory: "Tudo",
        newCollection: "Nova coleção",
        editCollection: "Editar coleção",
        deleteCollection: "Excluir coleção",
        nameLabel: "Nome",
        namePlaceholder: "Nome da coleção",
        colorLabel: "Cor",
        iconLabel: "Ícone",
        addToCollection: "Adicionar à coleção",
        removeFromCollection: "Remover da coleção",
        moveLeft: "Mover para a esquerda",
        moveRight: "Mover para a direita",
        pinWindow: "Manter barra aberta",
        unpinWindow: "Ocultar barra automaticamente",
        switchToList: "Alternar para lista",
        switchToCards: "Alternar para barra inferior",
        emptyCollection: "Ainda não há itens nesta coleção.",
        noCollectionsYet: "Crie coleções para organizar e guardar textos, links, imagens e arquivos.",
        advancedPrivacy: "Avançado e privacidade",
        accessibilityPasteHint: "Conceda permissão de Acessibilidade para colar diretamente no app ativo. Sem ela, os itens são apenas copiados.",
        itemCountFormat: "%d itens",
        deleteConfirmFormat: "Excluir a coleção \"%@\"?",
        deleteConfirmMessage: "Os itens desta coleção continuarão no histórico da área de transferência."
    )

    static let tr = ClipboardCollectionsStrings(
        title: "Koleksiyonlar",
        allHistory: "Tümü",
        newCollection: "Yeni Koleksiyon",
        editCollection: "Koleksiyonu Düzenle",
        deleteCollection: "Koleksiyonu Sil",
        nameLabel: "Ad",
        namePlaceholder: "Koleksiyon adı",
        colorLabel: "Renk",
        iconLabel: "Simge",
        addToCollection: "Koleksiyona Ekle",
        removeFromCollection: "Koleksiyondan Kaldır",
        moveLeft: "Sola Taşı",
        moveRight: "Sağa Taşı",
        pinWindow: "Çubuğu Açık Tut",
        unpinWindow: "Çubuğu Otomatik Gizle",
        switchToList: "Liste Görünümüne Geç",
        switchToCards: "Alt Çubuğa Geç",
        emptyCollection: "Bu koleksiyonda henüz öğe yok.",
        noCollectionsYet: "Metin, bağlantı, görsel ve dosyaları düzenleyip saklamak için koleksiyonlar oluşturun.",
        advancedPrivacy: "Gelişmiş ve Gizlilik",
        accessibilityPasteHint: "Etkin uygulamaya doğrudan yapıştırmak için Erişilebilirlik izni verin. İzin yoksa seçimler yalnızca panoya kopyalanır.",
        itemCountFormat: "%d öğe",
        deleteConfirmFormat: "\"%@\" koleksiyonu silinsin mi?",
        deleteConfirmMessage: "Bu koleksiyondaki öğeler pano geçmişinizde kalmaya devam eder."
    )

    static let ru = ClipboardCollectionsStrings(
        title: "Коллекции",
        allHistory: "Все",
        newCollection: "Новая коллекция",
        editCollection: "Изменить коллекцию",
        deleteCollection: "Удалить коллекцию",
        nameLabel: "Название",
        namePlaceholder: "Название коллекции",
        colorLabel: "Цвет",
        iconLabel: "Значок",
        addToCollection: "Добавить в коллекцию",
        removeFromCollection: "Убрать из коллекции",
        moveLeft: "Сдвинуть влево",
        moveRight: "Сдвинуть вправо",
        pinWindow: "Закрепить панель",
        unpinWindow: "Скрывать панель автоматически",
        switchToList: "Переключить на список",
        switchToCards: "Переключить на нижнюю панель",
        emptyCollection: "В этой коллекции пока нет элементов.",
        noCollectionsYet: "Создавайте коллекции, чтобы группировать и сохранять текст, ссылки, изображения и файлы.",
        advancedPrivacy: "Дополнительно и конфиденциальность",
        accessibilityPasteHint: "Предоставьте доступ к Универсальному доступу для прямой вставки в активное приложение. Без него элементы только копируются.",
        itemCountFormat: "%d элем.",
        deleteConfirmFormat: "Удалить коллекцию «%@»?",
        deleteConfirmMessage: "Элементы из этой коллекции останутся в истории буфера обмена."
    )

    static let es = ClipboardCollectionsStrings(
        title: "Colecciones",
        allHistory: "Todo",
        newCollection: "Nueva colección",
        editCollection: "Editar colección",
        deleteCollection: "Eliminar colección",
        nameLabel: "Nombre",
        namePlaceholder: "Nombre de la colección",
        colorLabel: "Color",
        iconLabel: "Icono",
        addToCollection: "Añadir a colección",
        removeFromCollection: "Quitar de colección",
        moveLeft: "Mover a la izquierda",
        moveRight: "Mover a la derecha",
        pinWindow: "Mantener barra abierta",
        unpinWindow: "Ocultar barra automáticamente",
        switchToList: "Cambiar a vista de lista",
        switchToCards: "Cambiar a barra inferior",
        emptyCollection: "Aún no hay elementos en esta colección.",
        noCollectionsYet: "Crea colecciones para organizar y conservar textos, enlaces, imágenes y archivos.",
        advancedPrivacy: "Avanzado y privacidad",
        accessibilityPasteHint: "Concede permiso de Accesibilidad para pegar directamente en la app activa. Sin él, los elementos solo se copian.",
        itemCountFormat: "%d elementos",
        deleteConfirmFormat: "¿Eliminar la colección \"%@\"?",
        deleteConfirmMessage: "Los elementos de esta colección permanecerán en el historial del portapapeles."
    )

    static let sk = ClipboardCollectionsStrings(
        title: "Kolekcie",
        allHistory: "Všetko",
        newCollection: "Nová kolekcia",
        editCollection: "Upraviť kolekciu",
        deleteCollection: "Odstrániť kolekciu",
        nameLabel: "Názov",
        namePlaceholder: "Názov kolekcie",
        colorLabel: "Farba",
        iconLabel: "Ikona",
        addToCollection: "Pridať do kolekcie",
        removeFromCollection: "Odstrániť z kolekcie",
        moveLeft: "Posunúť doľava",
        moveRight: "Posunúť doprava",
        pinWindow: "Ponechať lištu otvorenú",
        unpinWindow: "Automaticky skryť lištu",
        switchToList: "Prepnúť na zoznam",
        switchToCards: "Prepnúť na spodnú lištu",
        emptyCollection: "V tejto kolekcii zatiaľ nie sú žiadne položky.",
        noCollectionsYet: "Vytvorte kolekcie na triedenie a uloženie textov, odkazov, obrázkov a súborov.",
        advancedPrivacy: "Rozšírené a súkromie",
        accessibilityPasteHint: "Udeľte povolenie Prístupnosť na priame vkladanie do aktívnej aplikácie. Bez neho sa položky iba skopírujú.",
        itemCountFormat: "%d položiek",
        deleteConfirmFormat: "Odstrániť kolekciu „%@“?",
        deleteConfirmMessage: "Položky v tejto kolekcii zostanú v histórii schránky."
    )

    static let de = ClipboardCollectionsStrings(
        title: "Sammlungen",
        allHistory: "Alle",
        newCollection: "Neue Sammlung",
        editCollection: "Sammlung bearbeiten",
        deleteCollection: "Sammlung löschen",
        nameLabel: "Name",
        namePlaceholder: "Name der Sammlung",
        colorLabel: "Farbe",
        iconLabel: "Symbol",
        addToCollection: "Zur Sammlung hinzufügen",
        removeFromCollection: "Aus Sammlung entfernen",
        moveLeft: "Nach links bewegen",
        moveRight: "Nach rechts bewegen",
        pinWindow: "Leiste geöffnet halten",
        unpinWindow: "Leiste automatisch ausblenden",
        switchToList: "Zur Listenansicht wechseln",
        switchToCards: "Zur unteren Leiste wechseln",
        emptyCollection: "Diese Sammlung enthält noch keine Einträge.",
        noCollectionsYet: "Erstelle Sammlungen, um Texte, Links, Bilder und Dateien dauerhaft zu ordnen.",
        advancedPrivacy: "Erweitert & Datenschutz",
        accessibilityPasteHint: "Erteile die Bedienungshilfen-Berechtigung, um direkt in die aktive App einzufügen. Ohne sie werden Einträge nur kopiert.",
        itemCountFormat: "%d Einträge",
        deleteConfirmFormat: "Sammlung „%@“ löschen?",
        deleteConfirmMessage: "Die Einträge in dieser Sammlung bleiben in deinem Zwischenablage-Verlauf erhalten."
    )

    static let fr = ClipboardCollectionsStrings(
        title: "Collections",
        allHistory: "Tout",
        newCollection: "Nouvelle collection",
        editCollection: "Modifier la collection",
        deleteCollection: "Supprimer la collection",
        nameLabel: "Nom",
        namePlaceholder: "Nom de la collection",
        colorLabel: "Couleur",
        iconLabel: "Icône",
        addToCollection: "Ajouter à la collection",
        removeFromCollection: "Retirer de la collection",
        moveLeft: "Déplacer à gauche",
        moveRight: "Déplacer à droite",
        pinWindow: "Garder la barre ouverte",
        unpinWindow: "Masquer la barre automatiquement",
        switchToList: "Passer en vue liste",
        switchToCards: "Passer en barre inférieure",
        emptyCollection: "Aucun élément dans cette collection.",
        noCollectionsYet: "Créez des collections pour organiser et conserver textes, liens, images et fichiers.",
        advancedPrivacy: "Avancé et confidentialité",
        accessibilityPasteHint: "Accordez l’autorisation Accessibilité pour coller directement dans l’app active. Sans elle, les éléments sont simplement copiés.",
        itemCountFormat: "%d éléments",
        deleteConfirmFormat: "Supprimer la collection «\u{00A0}%@\u{00A0}»\u{00A0}?",
        deleteConfirmMessage: "Les éléments de cette collection resteront dans votre historique du presse-papiers."
    )

    static let it = ClipboardCollectionsStrings(
        title: "Raccolte",
        allHistory: "Tutto",
        newCollection: "Nuova raccolta",
        editCollection: "Modifica raccolta",
        deleteCollection: "Elimina raccolta",
        nameLabel: "Nome",
        namePlaceholder: "Nome raccolta",
        colorLabel: "Colore",
        iconLabel: "Icona",
        addToCollection: "Aggiungi alla raccolta",
        removeFromCollection: "Rimuovi dalla raccolta",
        moveLeft: "Sposta a sinistra",
        moveRight: "Sposta a destra",
        pinWindow: "Mantieni barra aperta",
        unpinWindow: "Nascondi barra automaticamente",
        switchToList: "Passa a vista elenco",
        switchToCards: "Passa alla barra inferiore",
        emptyCollection: "Nessun elemento in questa raccolta.",
        noCollectionsYet: "Crea raccolte per organizzare e conservare testi, link, immagini e file.",
        advancedPrivacy: "Avanzate e privacy",
        accessibilityPasteHint: "Concedi il permesso Accessibilità per incollare direttamente nell’app attiva. Senza, gli elementi vengono solo copiati.",
        itemCountFormat: "%d elementi",
        deleteConfirmFormat: "Eliminare la raccolta \"%@\"?",
        deleteConfirmMessage: "Gli elementi di questa raccolta resteranno nella cronologia degli appunti."
    )

    static let ja = ClipboardCollectionsStrings(
        title: "コレクション",
        allHistory: "すべて",
        newCollection: "新規コレクション",
        editCollection: "コレクションを編集",
        deleteCollection: "コレクションを削除",
        nameLabel: "名前",
        namePlaceholder: "コレクション名",
        colorLabel: "カラー",
        iconLabel: "アイコン",
        addToCollection: "コレクションに追加",
        removeFromCollection: "コレクションから削除",
        moveLeft: "左へ移動",
        moveRight: "右へ移動",
        pinWindow: "バーを開いたままにする",
        unpinWindow: "バーを自動で閉じる",
        switchToList: "リスト表示に切替",
        switchToCards: "下部バー表示に切替",
        emptyCollection: "このコレクションにはまだ項目がありません。",
        noCollectionsYet: "コレクションを作成して、テキスト、リンク、画像、ファイルを整理して保存できます。",
        advancedPrivacy: "詳細とプライバシー",
        accessibilityPasteHint: "アクセシビリティ権限を許可するとアクティブな App へ直接ペーストできます。未許可の場合はコピーのみ行われます。",
        itemCountFormat: "%d 件",
        deleteConfirmFormat: "コレクション「%@」を削除しますか？",
        deleteConfirmMessage: "このコレクション内の項目は削除されず、履歴に残ります。"
    )

    static let ko = ClipboardCollectionsStrings(
        title: "컬렉션",
        allHistory: "전체",
        newCollection: "새 컬렉션",
        editCollection: "컬렉션 편집",
        deleteCollection: "컬렉션 삭제",
        nameLabel: "이름",
        namePlaceholder: "컬렉션 이름",
        colorLabel: "색상",
        iconLabel: "아이콘",
        addToCollection: "컬렉션에 추가",
        removeFromCollection: "컬렉션에서 제거",
        moveLeft: "왼쪽으로 이동",
        moveRight: "오른쪽으로 이동",
        pinWindow: "하단 바 고정",
        unpinWindow: "하단 바 자동 숨김",
        switchToList: "목록 보기로 전환",
        switchToCards: "하단 바로 전환",
        emptyCollection: "이 컬렉션에는 아직 항목이 없습니다.",
        noCollectionsYet: "컬렉션을 만들어 텍스트, 링크, 이미지, 파일을 분류하고 보관하세요.",
        advancedPrivacy: "고급 및 개인정보",
        accessibilityPasteHint: "손쉬운 사용 권한을 허용하면 현재 앱에 바로 붙여넣을 수 있습니다. 권한이 없으면 클립보드에 복사만 됩니다.",
        itemCountFormat: "%d개 항목",
        deleteConfirmFormat: "“%@” 컬렉션을 삭제할까요?",
        deleteConfirmMessage: "이 컬렉션의 항목은 삭제되지 않고 클립보드 기록에 유지됩니다."
    )

    static let zhHans = ClipboardCollectionsStrings(
        title: "合集",
        allHistory: "全部",
        newCollection: "新建合集",
        editCollection: "编辑合集",
        deleteCollection: "删除合集",
        nameLabel: "名称",
        namePlaceholder: "合集名称",
        colorLabel: "颜色",
        iconLabel: "图标",
        addToCollection: "添加到合集",
        removeFromCollection: "移出合集",
        moveLeft: "左移",
        moveRight: "右移",
        pinWindow: "固定底部栏",
        unpinWindow: "取消固定底部栏",
        switchToList: "切换为列表视图",
        switchToCards: "切换为底部卡片栏",
        emptyCollection: "此合集暂无内容",
        noCollectionsYet: "创建合集，分类长期收藏常用文本、链接、图片和文件。",
        advancedPrivacy: "高级与隐私",
        accessibilityPasteHint: "授予辅助功能权限后可直接粘贴到当前输入焦点；未授权时仅拷贝到剪贴板。",
        itemCountFormat: "%d 项",
        deleteConfirmFormat: "删除合集“%@”？",
        deleteConfirmMessage: "合集内的项目不会被删除，仍会保留在剪贴板历史中。"
    )

    static let zhTW = ClipboardCollectionsStrings(
        title: "合集",
        allHistory: "全部",
        newCollection: "新增合集",
        editCollection: "編輯合集",
        deleteCollection: "刪除合集",
        nameLabel: "名稱",
        namePlaceholder: "合集名稱",
        colorLabel: "顏色",
        iconLabel: "圖示",
        addToCollection: "加入合集",
        removeFromCollection: "移出合集",
        moveLeft: "左移",
        moveRight: "右移",
        pinWindow: "固定底部列",
        unpinWindow: "取消固定底部列",
        switchToList: "切換為列表檢視",
        switchToCards: "切換為底部卡片列",
        emptyCollection: "此合集目前沒有內容",
        noCollectionsYet: "建立合集，分類永久收藏常用文字、連結、圖片與檔案。",
        advancedPrivacy: "進階與隱私",
        accessibilityPasteHint: "授予輔助使用權限後可直接貼上到目前輸入焦點；未授權時僅拷貝到剪貼簿。",
        itemCountFormat: "%d 項",
        deleteConfirmFormat: "刪除合集「%@」？",
        deleteConfirmMessage: "合集內的項目不會被刪除，仍會保留在剪貼簿紀錄中。"
    )

    static let zhHK = ClipboardCollectionsStrings(
        title: "合集",
        allHistory: "全部",
        newCollection: "新增合集",
        editCollection: "編輯合集",
        deleteCollection: "刪除合集",
        nameLabel: "名稱",
        namePlaceholder: "合集名稱",
        colorLabel: "顏色",
        iconLabel: "圖示",
        addToCollection: "加入合集",
        removeFromCollection: "移出合集",
        moveLeft: "左移",
        moveRight: "右移",
        pinWindow: "固定底部欄",
        unpinWindow: "取消固定底部欄",
        switchToList: "切換為列表檢視",
        switchToCards: "切換為底部卡片欄",
        emptyCollection: "此合集暫無內容",
        noCollectionsYet: "建立合集，分類永久收藏常用文字、連結、圖片及檔案。",
        advancedPrivacy: "進階與私隱",
        accessibilityPasteHint: "授予輔助使用權限後可直接貼上至目前輸入焦點；未授權時只會拷貝至剪貼簿。",
        itemCountFormat: "%d 項",
        deleteConfirmFormat: "刪除合集「%@」？",
        deleteConfirmMessage: "合集內的項目不會被刪除，仍會保留在剪貼簿紀錄中。"
    )

    static let uk = ClipboardCollectionsStrings(
        title: "Колекції",
        allHistory: "Усе",
        newCollection: "Нова колекція",
        editCollection: "Редагувати колекцію",
        deleteCollection: "Видалити колекцію",
        nameLabel: "Назва",
        namePlaceholder: "Назва колекції",
        colorLabel: "Колір",
        iconLabel: "Іконка",
        addToCollection: "Додати до колекції",
        removeFromCollection: "Прибрати з колекції",
        moveLeft: "Посунути ліворуч",
        moveRight: "Посунути праворуч",
        pinWindow: "Закріпити панель",
        unpinWindow: "Автоматично ховати панель",
        switchToList: "Перемкнути на список",
        switchToCards: "Перемкнути на нижню панель",
        emptyCollection: "У цій колекції ще немає елементів.",
        noCollectionsYet: "Створюйте колекції, щоб впорядковувати та зберігати текст, посилання, зображення і файли.",
        advancedPrivacy: "Додатково та приватність",
        accessibilityPasteHint: "Надайте дозвіл Спеціальних можливостей для прямої вставки в активну програму. Без нього елементи лише копіюються.",
        itemCountFormat: "%d елементів",
        deleteConfirmFormat: "Видалити колекцію «%@»?",
        deleteConfirmMessage: "Елементи з цієї колекції залишаться в історії буфера обміну."
    )
}
