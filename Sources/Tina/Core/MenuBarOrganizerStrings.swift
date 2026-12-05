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

    init(_ language: AppLanguage) {
        (floatingBar, floatingBarHint, nativeExpand) = Self.floatingBarLabels(language)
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
        case .enUS:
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
}
