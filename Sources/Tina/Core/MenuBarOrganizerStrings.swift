// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct MenuBarOrganizerStrings {
    static func localized(_ language: AppLanguage) -> Self { Self(language) }

    let title: String
    let shortcut: String
    let showHidden: String
    let hideHidden: String
    let showAll: String
    let hideBoth: String
    let hiddenDivider: String
    let alwaysHiddenDivider: String
    let instructions: String
    let checkSystemAllowance: String
    let unsupportedSystem: String
    let placement: String
    let floatingBar: String
    let floatingBarHint: String
    let nativeExpand: String
    let controlIconTitle: String
    let controlIconCaption: String
    let controlIconOther: String
    let controlIconOtherCaption: String
    let controlIconReset: String
    let layoutTitle: String
    let layoutCaption: String
    let layoutVisibleSection: String
    let layoutHiddenSection: String
    let layoutAlwaysHiddenSection: String
    let layoutEmptyHidden: String
    let layoutEmptyAlwaysHidden: String
    let layoutEmptyVisible: String
    let layoutSyncFromBar: String
    let layoutApply: String
    let layoutReset: String
    let layoutSavedCountFormat: String
    let layoutMoveLeft: String
    let layoutMoveRight: String
    let layoutMoveToPrefix: String
    let layoutRemoveOffline: String
    let layoutOfflineTag: String
    let layoutNeedsPermission: String
    let layoutUnavailableNotice: String
    let layoutPartialNotice: String
    let layoutPinnedTina: String

    init(_ language: AppLanguage) {
        (floatingBar, floatingBarHint, nativeExpand) = Self.floatingBarLabels(language)
        (controlIconTitle, controlIconCaption, controlIconOther, controlIconOtherCaption, controlIconReset) = Self.controlIconLabels(language)
        let layout = Self.layoutLabels(language)
        layoutTitle = layout.title
        layoutCaption = layout.caption
        layoutVisibleSection = layout.visible
        layoutHiddenSection = layout.hidden
        layoutAlwaysHiddenSection = layout.alwaysHidden
        layoutEmptyVisible = layout.emptyVisible
        layoutEmptyHidden = layout.emptyHidden
        layoutEmptyAlwaysHidden = layout.emptyAlwaysHidden
        layoutSyncFromBar = layout.syncFromBar
        layoutApply = layout.apply
        layoutReset = layout.reset
        layoutSavedCountFormat = layout.savedCountFormat
        layoutMoveLeft = layout.moveLeft
        layoutMoveRight = layout.moveRight
        layoutMoveToPrefix = layout.moveToPrefix
        layoutRemoveOffline = layout.removeOffline
        layoutOfflineTag = layout.offlineTag
        layoutNeedsPermission = layout.needsPermission
        layoutUnavailableNotice = layout.unavailableNotice
        layoutPartialNotice = layout.partialNotice
        layoutPinnedTina = layout.pinnedTina
        switch language {
        case .zhHans:
            title = "菜单栏图标整理"
            shortcut = "切换隐藏的菜单栏图标"
            showHidden = "展开隐藏图标"
            hideHidden = "收起隐藏图标"
            showAll = "显示全部"
            hideBoth = "收起两区"
            hiddenDivider = "隐藏区分隔线"
            alwaysHiddenDivider = "始终隐藏区分隔线"
            instructions = "先点「显示全部」，再按住 ⌘ 拖动图标。将 Tina 的入口和箭头留在右侧：单线右侧常显，两条分隔线之间可收起，双线左侧只在「显示全部」时展开。点击箭头切换隐藏区，按住 ⌥ 点击可显示全部分区。刘海及空间不足仍可能遮住图标。"
            checkSystemAllowance = "如果看不到 Tina 的箭头，请腾出菜单栏空间，并检查系统设置 → 菜单栏中的「允许在菜单栏中显示」。"
            unsupportedSystem = "当前 macOS 版本不支持此菜单栏布局。"
            placement = "已停止收起图标。请点「显示全部」，确保双线、单线、箭头依次从左到右排列，再将 Tina 的入口拖到单线右侧。"
        case .zhTW, .zhHK:
            title = "選單列圖示整理"
            shortcut = "切換隱藏的選單列圖示"
            showHidden = "展開隱藏圖示"
            hideHidden = "收合隱藏圖示"
            showAll = "顯示全部"
            hideBoth = "收合兩區"
            hiddenDivider = "隱藏區分隔線"
            alwaysHiddenDivider = "永遠隱藏區分隔線"
            instructions = "先按一下「顯示全部」，再按住 ⌘ 拖曳圖示。將 Tina 的入口與箭頭留在右側：單線右側固定顯示，兩條分隔線之間可收合，雙線左側僅會在「顯示全部」時展開。按一下箭頭切換隱藏區，按住 ⌥ 並按一下箭頭可顯示全部區域。螢幕瀏海或空間不足仍可能遮住圖示。"
            checkSystemAllowance = "如果看不到 Tina 的箭頭，請騰出選單列空間，並檢查「系統設定 → 選單列」中的「允許在選單列中顯示」。"
            unsupportedSystem = "目前的 macOS 版本不支援此選單列版面。"
            placement = "已停止收合圖示。請按一下「顯示全部」，確認由左至右為雙線、單線及箭頭，再將 Tina 的入口拖曳至單線右側。"
        default:
            title = "Menu bar organizer"
            shortcut = "Toggle hidden menu bar icons"
            showHidden = "Show Hidden Icons"
            hideHidden = "Hide Icons"
            showAll = "Show All"
            hideBoth = "Hide Both Sections"
            hiddenDivider = "Hidden section divider"
            alwaysHiddenDivider = "Always-hidden section divider"
            instructions = "Click Show All, then hold ⌘ and drag icons. Keep Tina and the chevron on the right. Icons right of the single line stay visible, icons between the dividers can be collapsed, and icons left of the double line appear only with Show All. Click the chevron to toggle the hidden section, or Option-click to show all sections. A notch or crowded bar can still obscure icons."
            checkSystemAllowance = "If Tina’s chevron is missing, free up menu bar space and check whether Tina is allowed in System Settings → Menu Bar."
            unsupportedSystem = "This menu bar layout is unavailable on your macOS version."
            placement = "Icons are no longer hidden. Click Show All, then arrange the double line, single line, and chevron from left to right, with Tina to the right of the single line."
        }
    }

    private static func floatingBarLabels(_ language: AppLanguage) -> (String, String, String) {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return ("Floating bar", "Show hidden icons below the menu bar. Requires Accessibility and Screen Recording.",
                    "Show in Menu Bar")
        case .ptBR:
            return ("Barra flutuante", "Mostra os ícones ocultos abaixo da barra de menus. Requer Acessibilidade e Gravação da Tela.",
                    "Mostrar na barra de menus")
        case .tr:
            return ("Kayan çubuk", "Gizli simgeleri menü çubuğunun altında gösterir. Erişilebilirlik ve Ekran Kaydı izinleri gerekir.",
                    "Menü çubuğunda göster")
        case .ru:
            return ("Плавающая панель", "Показывает скрытые значки под строкой меню. Требуются разрешения на универсальный доступ и запись экрана.",
                    "Показать в строке меню")
        case .es:
            return ("Barra flotante", "Muestra los iconos ocultos debajo de la barra de menús. Requiere Accesibilidad y Grabación de pantalla.",
                    "Mostrar en la barra de menús")
        case .sk:
            return ("Plávajúca lišta", "Zobrazuje skryté ikony pod lištou ponúk. Vyžaduje Prístupnosť a Záznam obrazovky.",
                    "Zobraziť v lište ponúk")
        case .de:
            return ("Schwebende Leiste", "Zeigt ausgeblendete Symbole unter der Menüleiste. Erfordert Bedienungshilfen und Bildschirmaufnahme.",
                    "In der Menüleiste anzeigen")
        case .fr:
            return ("Barre flottante", "Affiche les icônes masquées sous la barre des menus. Nécessite Accès facilité et Enregistrement de l’écran.",
                    "Afficher dans la barre des menus")
        case .it:
            return ("Barra flottante", "Mostra le icone nascoste sotto la barra dei menu. Richiede Accessibilità e Registrazione schermo.",
                    "Mostra nella barra dei menu")
        case .ja:
            return ("フローティングバー", "非表示のアイコンをメニューバーの下に表示します。アクセシビリティと画面収録の許可が必要です。",
                    "メニューバーに表示")
        case .ko:
            return ("플로팅 바", "숨겨진 아이콘을 메뉴 막대 아래에 표시합니다. 손쉬운 사용 및 화면 기록 권한이 필요합니다.",
                    "메뉴 막대에 표시")
        case .uk:
            return ("Плаваюча панель", "Показує приховані іконки під смугою меню. Потрібні дозволи на доступність і запис екрана.",
                    "Показати у смузі меню")
        case .zhHans:
            return ("隐藏图标浮层", "在菜单栏下方显示隐藏图标，需要辅助功能和屏幕录制权限。", "在菜单栏显示")
        case .zhTW, .zhHK:
            return ("隱藏圖示浮層", "在選單列下方顯示隱藏圖示，需要輔助使用和螢幕錄製權限。", "在選單列顯示")
        }
    }

    private static func controlIconLabels(_ language: AppLanguage) -> (String, String, String, String, String) {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return ("Toggle icon", "Choose the menu bar icon used to collapse and expand hidden items.",
                    "Other symbol", "Type the name of any SF Symbol. Leave it empty to use the default chevron.",
                    "Use default chevron")
        case .ptBR:
            return ("Ícone de alternância", "Escolha o ícone na barra de menus usado para recolher e expandir itens ocultos.",
                    "Outro símbolo", "Digite o nome de qualquer SF Symbol. Deixe vazio para usar a seta padrão.",
                    "Usar seta padrão")
        case .tr:
            return ("Geçiş simgesi", "Gizli öğeleri daraltmak ve genişletmek için menü çubuğunda gösterilen simgeyi seçin.",
                    "Başka simge", "Herhangi bir SF Symbol adını yazın. Varsayılan ok için boş bırakın.",
                    "Varsayılan oku kullan")
        case .ru:
            return ("Значок переключения", "Выберите значок в строке меню для сворачивания и раскрытия скрытых элементов.",
                    "Другой символ", "Введите имя любого SF Symbol. Оставьте пустым, чтобы использовать стрелку по умолчанию.",
                    "Использовать стрелку по умолчанию")
        case .es:
            return ("Icono de alternancia", "Elige el icono en la barra de menús para contraer y expandir los elementos ocultos.",
                    "Otro símbolo", "Escribe el nombre de cualquier SF Symbol. Déjalo vacío para usar la flecha predeterminada.",
                    "Usar flecha predeterminada")
        case .sk:
            return ("Ikona prepínača", "Vyberte ikonu v lište ponúk na zbalenie a rozbalenie skrytých položiek.",
                    "Iný symbol", "Zadajte názov ľubovoľného SF Symbolu. Ponechajte prázdne pre predvolenú šípku.",
                    "Použiť predvolenú šípku")
        case .de:
            return ("Umschaltsymbol", "Wähle das Symbol in der Menüleiste zum Ein- und Ausblenden ausgeblendeter Einträge.",
                    "Anderes Symbol", "Gib den Namen eines beliebigen SF-Symbols ein. Leer lassen für den Standardpfeil.",
                    "Standardpfeil verwenden")
        case .fr:
            return ("Icône de bascule", "Choisissez l’icône dans la barre des menus pour replier et afficher les éléments masqués.",
                    "Autre symbole", "Saisissez le nom d’un SF Symbol. Laissez vide pour utiliser le chevron par défaut.",
                    "Utiliser le chevron par défaut")
        case .it:
            return ("Icona di controllo", "Scegli l’icona nella barra dei menu per comprimere ed espandere gli elementi nascosti.",
                    "Altro simbolo", "Inserisci il nome di un SF Symbol. Lascia vuoto per usare la freccia predefinita.",
                    "Usa freccia predefinita")
        case .ja:
            return ("切り替えアイコン", "非表示アイテムを折りたたむ・展開するためのメニューバーアイコンを選びます。",
                    "その他のシンボル", "任意の SF Symbol 名を入力してください。空にするとデフォルトの矢印を使用します。",
                    "デフォルトの矢印を使用")
        case .ko:
            return ("전환 아이콘", "숨겨진 항목을 접고 펼칠 때 메뉴 막대에 표시할 아이콘을 선택합니다.",
                    "다른 기호", "원하는 SF Symbol 이름을 입력하세요. 비워 두면 기본 화살표를 사용합니다.",
                    "기본 화살표 사용")
        case .uk:
            return ("Значок перемикання", "Виберіть значок у смузі меню для згортання та розгортання прихованих елементів.",
                    "Інший символ", "Введіть назву будь-якого SF Symbol. Залиште порожнім, щоб використовувати стандартну стрілку.",
                    "Використовувати стандартну стрілку")
        case .zhHans:
            return ("折叠开关图标", "选择菜单栏中用于展开和收起隐藏图标的图标样式。",
                    "其他符号", "输入任意 SF Symbol 名称，留空则恢复默认箭头。",
                    "使用默认箭头")
        case .zhTW, .zhHK:
            return ("收合開關圖示", "選擇選單列中用於展開與收合隱藏圖示的圖示樣式。",
                    "其他符號", "輸入任一 SF Symbol 名稱，留空則恢復預設箭頭。",
                    "使用預設箭頭")
        }
    }

    private struct LayoutLabels {
        let title: String
        let caption: String
        let visible: String
        let hidden: String
        let alwaysHidden: String
        let emptyVisible: String
        let emptyHidden: String
        let emptyAlwaysHidden: String
        let syncFromBar: String
        let apply: String
        let reset: String
        let savedCountFormat: String
        let moveLeft: String
        let moveRight: String
        let moveToPrefix: String
        let removeOffline: String
        let offlineTag: String
        let needsPermission: String
        let unavailableNotice: String
        let partialNotice: String
        let pinnedTina: String
    }

    private static func layoutLabels(_ language: AppLanguage) -> LayoutLabels {
        switch language {
        case .zhHans:
            return LayoutLabels(
                title: "菜单栏布局",
                caption: "拖动图标即可配置显示、隐藏和排列顺序。配置会自动保存，关闭再开启整理功能后也会自动恢复。",
                visible: "常显区",
                hidden: "隐藏区",
                alwaysHidden: "始终隐藏区",
                emptyVisible: "将需要始终显示的图标拖到这里",
                emptyHidden: "将点击开关时收起的图标拖到这里",
                emptyAlwaysHidden: "将仅在「显示全部」时出现的图标拖到这里",
                syncFromBar: "从菜单栏读取",
                apply: "应用布局",
                reset: "清除保存",
                savedCountFormat: "已保存 %d 个图标的布局配置，重新开启后将自动恢复。",
                moveLeft: "向左移动",
                moveRight: "向右移动",
                moveToPrefix: "移至",
                removeOffline: "从配置中移除",
                offlineTag: "未运行",
                needsPermission: "自动排列菜单栏图标需要辅助功能权限。",
                unavailableNotice: "当前无法读取菜单栏分隔线，请先点击「显示全部」确保分隔线可见。",
                partialNotice: "部分图标未能移动，可能受系统限制或菜单栏空间不足。",
                pinnedTina: "Tina（固定常显）"
            )
        case .zhTW, .zhHK:
            return LayoutLabels(
                title: "選單列版面",
                caption: "拖曳圖示即可設定顯示、隱藏與排列順序。設定會自動保存，關閉再重新開啟整理功能後也會自動還原。",
                visible: "常顯區",
                hidden: "隱藏區",
                alwaysHidden: "永遠隱藏區",
                emptyVisible: "將需要固定顯示的圖示拖曳到這裡",
                emptyHidden: "將按一下開關時收合的圖示拖曳到這裡",
                emptyAlwaysHidden: "將僅在「顯示全部」時顯示的圖示拖曳到這裡",
                syncFromBar: "從選單列讀取",
                apply: "套用版面",
                reset: "清除保存",
                savedCountFormat: "已保存 %d 個圖示的版面設定，重新開啟後將自動還原。",
                moveLeft: "向左移動",
                moveRight: "向右移動",
                moveToPrefix: "移至",
                removeOffline: "從設定中移除",
                offlineTag: "未執行",
                needsPermission: "自動排列選單列圖示需要輔助使用權限。",
                unavailableNotice: "目前無法讀取選單列分隔線，請先按一下「顯示全部」確認分隔線可見。",
                partialNotice: "部分圖示未能移動，可能受系統限制或選單列空間不足。",
                pinnedTina: "Tina（固定常顯）"
            )
        case .ja:
            return LayoutLabels(
                title: "メニューバーのレイアウト",
                caption: "アイコンをドラッグして表示・非表示と並び順を設定します。設定は保存され、オフにして再度オンにしたときも自動で復元されます。",
                visible: "常に表示",
                hidden: "非表示",
                alwaysHidden: "常に非表示",
                emptyVisible: "常に表示したいアイコンをここにドラッグ",
                emptyHidden: "トグルで隠すアイコンをここにドラッグ",
                emptyAlwaysHidden: "「すべて表示」時のみ表示するアイコンをここにドラッグ",
                syncFromBar: "メニューバーから読み込む",
                apply: "レイアウトを適用",
                reset: "保存をクリア",
                savedCountFormat: "%d 個のアイコン配置が保存されています。再度オンにすると自動で復元されます。",
                moveLeft: "左へ移動",
                moveRight: "右へ移動",
                moveToPrefix: "移動先:",
                removeOffline: "保存済みから削除",
                offlineTag: "未起動",
                needsPermission: "メニューバーアイコンの自動並べ替えにはアクセシビリティ権限が必要です。",
                unavailableNotice: "メニューバーの区切り線を読み取れません。まず「すべて表示」を押してください。",
                partialNotice: "一部のアイコンは移動できませんでした。システムの制限またはスペース不足の可能性があります。",
                pinnedTina: "Tina（固定表示）"
            )
        case .ko:
            return LayoutLabels(
                title: "메뉴 막대 레이아웃",
                caption: "아이콘을 드래그해 표시, 숨김 및 순서를 설정하세요. 설정은 저장되며 기능을 껐다 다시 켜도 자동으로 복원됩니다.",
                visible: "항상 표시",
                hidden: "숨김",
                alwaysHidden: "항상 숨김",
                emptyVisible: "항상 표시할 아이콘을 여기로 드래그하세요",
                emptyHidden: "전환 시 숨길 아이콘을 여기로 드래그하세요",
                emptyAlwaysHidden: "모두 표시할 때만 보일 아이콘을 여기로 드래그하세요",
                syncFromBar: "메뉴 막대에서 읽기",
                apply: "레이아웃 적용",
                reset: "저장 지우기",
                savedCountFormat: "아이콘 %d개의 레이아웃이 저장되어 있습니다. 다시 켜면 자동으로 복원됩니다.",
                moveLeft: "왼쪽으로 이동",
                moveRight: "오른쪽으로 이동",
                moveToPrefix: "이동:",
                removeOffline: "저장된 목록에서 제거",
                offlineTag: "실행 안 됨",
                needsPermission: "메뉴 막대 아이콘을 자동으로 정렬하려면 손쉬운 사용 권한이 필요합니다.",
                unavailableNotice: "메뉴 막대 구분선을 읽을 수 없습니다. 먼저 모두 표시를 눌러 주세요.",
                partialNotice: "일부 아이콘을 이동하지 못했습니다. 시스템 제한이나 메뉴 막대 공간 부족일 수 있습니다.",
                pinnedTina: "Tina (항상 표시)"
            )
        case .de:
            return LayoutLabels(
                title: "Menüleisten-Layout",
                caption: "Ziehe Symbole in die Bereiche, um Sichtbarkeit und Reihenfolge dauerhaft zu speichern. Beim erneuten Aktivieren wird das Layout automatisch wiederhergestellt.",
                visible: "Immer sichtbar",
                hidden: "Ausgeblendet",
                alwaysHidden: "Immer ausgeblendet",
                emptyVisible: "Symbole hierher ziehen, die immer sichtbar bleiben sollen",
                emptyHidden: "Symbole hierher ziehen, die eingeklappt werden sollen",
                emptyAlwaysHidden: "Symbole hierher ziehen, die nur bei Alle anzeigen erscheinen",
                syncFromBar: "Aus Menüleiste lesen",
                apply: "Layout anwenden",
                reset: "Speicherung löschen",
                savedCountFormat: "Layout für %d Symbole gespeichert. Wird beim erneuten Aktivieren automatisch wiederhergestellt.",
                moveLeft: "Nach links bewegen",
                moveRight: "Nach rechts bewegen",
                moveToPrefix: "Verschieben nach",
                removeOffline: "Aus Layout entfernen",
                offlineTag: "Nicht aktiv",
                needsPermission: "Zum automatischen Anordnen von Menüleisten-Symbolen werden Bedienungshilfen benötigt.",
                unavailableNotice: "Trennlinien in der Menüleiste nicht lesbar. Klicke zuerst auf Alle anzeigen.",
                partialNotice: "Einige Symbole konnten nicht verschoben werden, etwa wegen Systemgrenzen oder Platzmangel.",
                pinnedTina: "Tina (immer sichtbar)"
            )
        case .fr:
            return LayoutLabels(
                title: "Disposition de la barre des menus",
                caption: "Faites glisser les icônes pour enregistrer ce qui reste visible, masqué et dans quel ordre. La disposition est restaurée automatiquement à la réactivation.",
                visible: "Visible",
                hidden: "Masqué",
                alwaysHidden: "Toujours masqué",
                emptyVisible: "Glissez ici les icônes à garder visibles",
                emptyHidden: "Glissez ici les icônes à replier",
                emptyAlwaysHidden: "Glissez ici les icônes affichées uniquement avec Tout afficher",
                syncFromBar: "Lire depuis la barre",
                apply: "Appliquer",
                reset: "Effacer",
                savedCountFormat: "Disposition enregistrée pour %d icônes. Elle sera restaurée à la réactivation.",
                moveLeft: "Déplacer à gauche",
                moveRight: "Déplacer à droite",
                moveToPrefix: "Déplacer vers",
                removeOffline: "Retirer de la disposition",
                offlineTag: "Fermée",
                needsPermission: "L’autorisation Accès facilité est requise pour réorganiser automatiquement les icônes.",
                unavailableNotice: "Impossible de lire les séparateurs. Cliquez d’abord sur Tout afficher.",
                partialNotice: "Certaines icônes n’ont pas pu être déplacées en raison d’une limite système ou du manque d’espace.",
                pinnedTina: "Tina (toujours visible)"
            )
        case .es:
            return LayoutLabels(
                title: "Diseño de la barra de menús",
                caption: "Arrastra iconos para guardar qué se muestra, qué se oculta y su orden. Al volver a activar la función, el diseño se restaura automáticamente.",
                visible: "Visible",
                hidden: "Oculto",
                alwaysHidden: "Siempre oculto",
                emptyVisible: "Arrastra aquí los iconos que quieras mantener visibles",
                emptyHidden: "Arrastra aquí los iconos que quieras contraer",
                emptyAlwaysHidden: "Arrastra aquí los iconos que solo aparecen con Mostrar todo",
                syncFromBar: "Leer de la barra",
                apply: "Aplicar diseño",
                reset: "Borrar guardado",
                savedCountFormat: "Diseño guardado para %d iconos. Se restaurará automáticamente al volver a activar.",
                moveLeft: "Mover a la izquierda",
                moveRight: "Mover a la derecha",
                moveToPrefix: "Mover a",
                removeOffline: "Quitar del diseño",
                offlineTag: "Sin abrir",
                needsPermission: "Se requiere permiso de Accesibilidad para reorganizar automáticamente los iconos.",
                unavailableNotice: "No se pueden leer los separadores. Pulsa primero Mostrar todo.",
                partialNotice: "No se pudieron mover algunos iconos por límites del sistema o falta de espacio.",
                pinnedTina: "Tina (siempre visible)"
            )
        case .it:
            return LayoutLabels(
                title: "Layout barra dei menu",
                caption: "Trascina le icone per salvare visibilità e ordine. Alla riattivazione il layout salvato viene ripristinato automaticamente.",
                visible: "Visibile",
                hidden: "Nascosto",
                alwaysHidden: "Sempre nascosto",
                emptyVisible: "Trascina qui le icone da tenere sempre visibili",
                emptyHidden: "Trascina qui le icone da comprimere",
                emptyAlwaysHidden: "Trascina qui le icone mostrate solo con Mostra tutto",
                syncFromBar: "Leggi dalla barra",
                apply: "Applica layout",
                reset: "Cancella salvato",
                savedCountFormat: "Layout salvato per %d icone. Verrà ripristinato automaticamente alla riattivazione.",
                moveLeft: "Sposta a sinistra",
                moveRight: "Sposta a destra",
                moveToPrefix: "Sposta in",
                removeOffline: "Rimuovi dal layout",
                offlineTag: "Non attiva",
                needsPermission: "Per riordinare automaticamente le icone serve l’autorizzazione Accessibilità.",
                unavailableNotice: "Impossibile leggere i separatori. Fai prima clic su Mostra tutto.",
                partialNotice: "Alcune icone non sono state spostate per limiti di sistema o spazio insufficiente.",
                pinnedTina: "Tina (sempre visibile)"
            )
        case .ptBR:
            return LayoutLabels(
                title: "Layout da barra de menus",
                caption: "Arraste os ícones para salvar o que fica visível, oculto e a ordem. Ao reativar o organizador, o layout salvo é restaurado automaticamente.",
                visible: "Visível",
                hidden: "Oculto",
                alwaysHidden: "Sempre oculto",
                emptyVisible: "Arraste aqui os ícones que devem ficar visíveis",
                emptyHidden: "Arraste aqui os ícones que podem ser recolhidos",
                emptyAlwaysHidden: "Arraste aqui os ícones exibidos só com Mostrar tudo",
                syncFromBar: "Ler da barra",
                apply: "Aplicar layout",
                reset: "Limpar salvo",
                savedCountFormat: "Layout salvo para %d ícones. Será restaurado automaticamente ao reativar.",
                moveLeft: "Mover para a esquerda",
                moveRight: "Mover para a direita",
                moveToPrefix: "Mover para",
                removeOffline: "Remover do layout",
                offlineTag: "Fechado",
                needsPermission: "A permissão de Acessibilidade é necessária para reorganizar os ícones automaticamente.",
                unavailableNotice: "Não foi possível ler os separadores. Clique primeiro em Mostrar tudo.",
                partialNotice: "Alguns ícones não puderam ser movidos devido a limites do sistema ou falta de espaço.",
                pinnedTina: "Tina (sempre visível)"
            )
        case .ru:
            return LayoutLabels(
                title: "Раскладка строки меню",
                caption: "Перетаскивайте значки, чтобы сохранить их видимость и порядок. После выключения и повторного включения раскладка восстановится автоматически.",
                visible: "Видимые",
                hidden: "Скрытые",
                alwaysHidden: "Всегда скрытые",
                emptyVisible: "Перетащите сюда значки, которые должны оставаться видимыми",
                emptyHidden: "Перетащите сюда значки для сворачивания",
                emptyAlwaysHidden: "Перетащите сюда значки только для режима Показать все",
                syncFromBar: "Считать со строки",
                apply: "Применить",
                reset: "Сбросить",
                savedCountFormat: "Сохранена раскладка для %d значков. Она восстановится при повторном включении.",
                moveLeft: "Сдвинуть влево",
                moveRight: "Сдвинуть вправо",
                moveToPrefix: "Переместить в",
                removeOffline: "Убрать из раскладки",
                offlineTag: "Не запущено",
                needsPermission: "Для автоматического перемещения значков нужен доступ к универсальному доступу.",
                unavailableNotice: "Не удалось прочитать разделители. Сначала нажмите Показать все.",
                partialNotice: "Некоторые значки не удалось переместить из-за ограничений системы или нехватки места.",
                pinnedTina: "Tina (всегда виден)"
            )
        case .uk:
            return LayoutLabels(
                title: "Розташування на смузі меню",
                caption: "Перетягуйте значки, щоб зберегти їх видимість і порядок. Після вимкнення та повторного ввімкнення розташування відновиться автоматично.",
                visible: "Видимі",
                hidden: "Приховані",
                alwaysHidden: "Завжди приховані",
                emptyVisible: "Перетягніть сюди значки, які мають залишатися видимими",
                emptyHidden: "Перетягніть сюди значки для згортання",
                emptyAlwaysHidden: "Перетягніть сюди значки лише для режиму Показати все",
                syncFromBar: "Зчитати зі смуги",
                apply: "Застосувати",
                reset: "Очистити",
                savedCountFormat: "Збережено розташування для %d значків. Воно відновиться після повторного ввімкнення.",
                moveLeft: "Зсунути ліворуч",
                moveRight: "Зсунути праворуч",
                moveToPrefix: "Перемістити до",
                removeOffline: "Вилучити з конфігурації",
                offlineTag: "Не запущено",
                needsPermission: "Для автоматичного переміщення значків потрібен дозвіл Доступність.",
                unavailableNotice: "Не вдалося зчитати роздільники. Спочатку натисніть Показати все.",
                partialNotice: "Деякі значки не вдалося перемістити через обмеження системи або брак місця.",
                pinnedTina: "Tina (завжди видимий)"
            )
        case .tr:
            return LayoutLabels(
                title: "Menü çubuğu düzeni",
                caption: "Görünürlüğü ve sırayı kalıcı olarak kaydetmek için simgeleri sürükleyin. Özellik kapatılıp yeniden açıldığında düzen otomatik geri yüklenir.",
                visible: "Görünür",
                hidden: "Gizli",
                alwaysHidden: "Her zaman gizli",
                emptyVisible: "Her zaman görünür kalacak simgeleri buraya sürükleyin",
                emptyHidden: "Daraltılacak simgeleri buraya sürükleyin",
                emptyAlwaysHidden: "Yalnızca Tümünü Göster ile görünecek simgeleri buraya sürükleyin",
                syncFromBar: "Çubuktan oku",
                apply: "Düzeni uygula",
                reset: "Kayıtlıyı temizle",
                savedCountFormat: "%d simge için düzen kaydedildi. Yeniden açıldığında otomatik geri yüklenir.",
                moveLeft: "Sola taşı",
                moveRight: "Sağa taşı",
                moveToPrefix: "Taşı:",
                removeOffline: "Düzenden kaldır",
                offlineTag: "Çalışmıyor",
                needsPermission: "Menü çubuğu simgelerini otomatik sıralamak için Erişilebilirlik izni gerekir.",
                unavailableNotice: "Menü çubuğu ayırıcıları okunamadı. Önce Tümünü Göster düğmesine tıklayın.",
                partialNotice: "Sistem sınırları veya alan yetersizliği nedeniyle bazı simgeler taşınamadı.",
                pinnedTina: "Tina (her zaman görünür)"
            )
        case .sk:
            return LayoutLabels(
                title: "Rozloženie lišty ponúk",
                caption: "Potiahnutím ikon uložíte, čo zostane viditeľné, skryté a v akom poradí. Po vypnutí a opätovnom zapnutí sa rozloženie automaticky obnoví.",
                visible: "Viditeľné",
                hidden: "Skryté",
                alwaysHidden: "Vždy skryté",
                emptyVisible: "Sem potiahnite ikony, ktoré majú zostať viditeľné",
                emptyHidden: "Sem potiahnite ikony, ktoré sa majú zbaliť",
                emptyAlwaysHidden: "Sem potiahnite ikony zobrazené len pri Zobraziť všetko",
                syncFromBar: "Načítať z lišty",
                apply: "Použiť rozloženie",
                reset: "Vymazať uložené",
                savedCountFormat: "Uložené rozloženie pre %d ikon. Po opätovnom zapnutí sa automaticky obnoví.",
                moveLeft: "Posunúť doľava",
                moveRight: "Posunúť doprava",
                moveToPrefix: "Presunúť do",
                removeOffline: "Odstrániť z rozloženia",
                offlineTag: "Nebeží",
                needsPermission: "Na automatické usporiadanie ikon v lište ponúk je potrebné povolenie Prístupnosť.",
                unavailableNotice: "Nepodarilo sa načítať oddeľovače. Najprv kliknite na Zobraziť všetko.",
                partialNotice: "Niektoré ikony sa nepodarilo presunúť kvôli obmedzeniam systému alebo nedostatku miesta.",
                pinnedTina: "Tina (vždy viditeľné)"
            )
        case .enUS, .nl, .cs, .ca:
            return LayoutLabels(
                title: "Menu bar layout",
                caption: "Drag icons between sections to save what stays visible, hidden, and in what order. Your layout is persisted and automatically restored when you turn the organizer back on.",
                visible: "Visible",
                hidden: "Hidden",
                alwaysHidden: "Always hidden",
                emptyVisible: "Drag icons here to keep them always visible",
                emptyHidden: "Drag icons here to collapse them with the toggle",
                emptyAlwaysHidden: "Drag icons here to show them only with Show All",
                syncFromBar: "Read from Menu Bar",
                apply: "Apply Layout",
                reset: "Clear Saved",
                savedCountFormat: "Saved layout for %d icons. It will be restored automatically when you turn this back on.",
                moveLeft: "Move Left",
                moveRight: "Move Right",
                moveToPrefix: "Move to",
                removeOffline: "Remove from Saved Layout",
                offlineTag: "Not running",
                needsPermission: "Accessibility permission is required to rearrange menu bar icons automatically.",
                unavailableNotice: "Couldn’t read the menu bar dividers. Click Show All first so the dividers are visible.",
                partialNotice: "Some icons couldn’t be moved due to system limits or limited menu bar space.",
                pinnedTina: "Tina (always visible)"
            )
        }
    }
}
