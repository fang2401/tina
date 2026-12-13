// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct SwitcherWindowGroupStrings {
    fileprivate(set) var title: String
    let caption: String
    fileprivate(set) var newGroup: String
    fileprivate(set) var name: String
    fileprivate(set) var addWindow: String
    fileprivate(set) var unavailable: String
}

extension FeatureStrings {
    static func switcherWindowGroups(_ language: AppLanguage) -> SwitcherWindowGroupStrings {
        switch language {
        case .nl:
            var text = switcherWindowGroups(.enUS)
            text.title = "Venstergroepen"
            text.newGroup = "Nieuwe groep"
            text.name = "Groepsnaam"
            text.addWindow = "Voeg venster toe"
            text.unavailable = "Niet beschikbaar op dit bureaublad"
            return text
        case .cs:
            var text = switcherWindowGroups(.enUS)
            text.title = "Skupiny oken"
            text.newGroup = "Nová skupina"
            text.name = "Název skupiny"
            text.addWindow = "Přidat okno"
            text.unavailable = "Na této ploše není dostupné"
            return text
        case .ca:
            var text = switcherWindowGroups(.enUS)
            text.title = "Grups de finestres"
            text.newGroup = "Grup nou"
            text.name = "Nom del grup"
            text.addWindow = "Afegeix una finestra"
            text.unavailable = "No disponible en aquest escriptori"
            return text
        case .enUS:
            return .init(title: "Window groups",
                         caption: "Save named groups of windows. Switcher raises matching windows in order on the current display. Groups stay on this Mac.",
                         newGroup: "New group",
                         name: "Group name",
                         addWindow: "Add a window",
                         unavailable: "Unavailable on this desktop")
        case .ptBR:
            return .init(title: "Grupos de janelas",
                         caption: "Salve grupos de janelas com nome. O Alternador traz as janelas correspondentes para a frente, em ordem, na tela atual. Os grupos ficam neste Mac.",
                         newGroup: "Novo grupo",
                         name: "Nome do grupo",
                         addWindow: "Adicionar uma janela",
                         unavailable: "Indisponível nesta área de trabalho")
        case .tr:
            return .init(title: "Pencere grupları",
                         caption: "Adlandırılmış pencere gruplarını kaydedin. Değiştirici, eşleşen pencereleri geçerli ekranda sırayla öne getirir. Gruplar bu Mac’te kalır.",
                         newGroup: "Yeni grup",
                         name: "Grup adı",
                         addWindow: "Pencere ekle",
                         unavailable: "Bu masaüstünde kullanılamıyor")
        case .ru:
            return .init(title: "Группы окон",
                         caption: "Сохраняйте группы окон с именами. Переключатель по очереди выводит подходящие окна на передний план на текущем дисплее. Группы хранятся на этом Mac.",
                         newGroup: "Новая группа",
                         name: "Название группы",
                         addWindow: "Добавить окно",
                         unavailable: "Недоступно на этом рабочем столе")
        case .es:
            return .init(title: "Grupos de ventanas",
                         caption: "Guarda grupos de ventanas con nombre. El Selector trae al frente las ventanas que coinciden, en orden, en la pantalla actual. Los grupos se quedan en este Mac.",
                         newGroup: "Nuevo grupo",
                         name: "Nombre del grupo",
                         addWindow: "Añadir una ventana",
                         unavailable: "No disponible en este escritorio")
        case .sk:
            return .init(title: "Skupiny okien",
                         caption: "Uložte si pomenované skupiny okien. Prepínač postupne presunie zodpovedajúce okná do popredia na aktuálnom displeji. Skupiny zostanú na tomto Macu.",
                         newGroup: "Nová skupina",
                         name: "Názov skupiny",
                         addWindow: "Pridať okno",
                         unavailable: "Nedostupné na tejto ploche")
        case .de:
            return .init(title: "Fenstergruppen",
                         caption: "Speichere benannte Fenstergruppen. Der Umschalter holt passende Fenster auf dem aktuellen Bildschirm der Reihe nach in den Vordergrund. Die Gruppen bleiben auf diesem Mac.",
                         newGroup: "Neue Gruppe",
                         name: "Gruppenname",
                         addWindow: "Fenster hinzufügen",
                         unavailable: "Auf diesem Schreibtisch nicht verfügbar")
        case .fr:
            return .init(title: "Groupes de fenêtres",
                         caption: "Enregistrez des groupes de fenêtres nommés. Le sélecteur place les fenêtres correspondantes au premier plan, dans l’ordre, sur l’écran actuel. Les groupes restent sur ce Mac.",
                         newGroup: "Nouveau groupe",
                         name: "Nom du groupe",
                         addWindow: "Ajouter une fenêtre",
                         unavailable: "Indisponible sur ce bureau")
        case .it:
            return .init(title: "Gruppi di finestre",
                         caption: "Salva gruppi di finestre con un nome. Il commutatore porta in primo piano le finestre corrispondenti, in ordine, sullo schermo attuale. I gruppi restano su questo Mac.",
                         newGroup: "Nuovo gruppo",
                         name: "Nome del gruppo",
                         addWindow: "Aggiungi una finestra",
                         unavailable: "Non disponibile su questa scrivania")
        case .ja:
            return .init(title: "ウインドウグループ",
                         caption: "ウインドウにグループ名を付けて保存できます。スイッチャーは、該当するウインドウを現在のディスプレイで順番に前面に表示します。グループはこのMacに保存されます。",
                         newGroup: "新規グループ",
                         name: "グループ名",
                         addWindow: "ウインドウを追加",
                         unavailable: "このデスクトップでは利用できません")
        case .ko:
            return .init(title: "윈도우 그룹",
                         caption: "윈도우를 이름이 있는 그룹으로 저장하세요. 전환기는 일치하는 윈도우를 현재 디스플레이에서 순서대로 앞으로 가져옵니다. 그룹은 이 Mac에만 저장됩니다.",
                         newGroup: "새 그룹",
                         name: "그룹 이름",
                         addWindow: "윈도우 추가",
                         unavailable: "이 데스크탑에서 사용할 수 없음")
        case .uk:
            return .init(title: "Групи вікон",
                         caption: "Зберігайте іменовані групи вікон. Перемикач по черзі виводить відповідні вікна на передній план на поточному дисплеї. Групи зберігаються на цьому Mac.",
                         newGroup: "Нова група",
                         name: "Назва групи",
                         addWindow: "Додати вікно",
                         unavailable: "Недоступне на цьому робочому столі")
        case .zhHans:
            return .init(title: "窗口组",
                         caption: "保存命名的窗口组。切换器会在当前显示器上按顺序将匹配的窗口置于前台。窗口组仅保存在此 Mac 上。",
                         newGroup: "新建组",
                         name: "组名称",
                         addWindow: "添加窗口",
                         unavailable: "在此桌面上不可用")
        case .zhTW:
            return .init(title: "視窗群組",
                         caption: "儲存已命名的視窗群組。切換器會在目前的顯示器上依序將相符的視窗帶到最前面。群組只會儲存在這部 Mac 上。",
                         newGroup: "新增群組",
                         name: "群組名稱",
                         addWindow: "加入視窗",
                         unavailable: "無法在此桌面使用")
        case .zhHK:
            return .init(title: "視窗群組",
                         caption: "儲存已命名的視窗群組。切換器會在目前的顯示器上依次將相符的視窗帶到最前方。群組只會儲存在這部 Mac 上。",
                         newGroup: "新增群組",
                         name: "群組名稱",
                         addWindow: "加入視窗",
                         unavailable: "此桌面無法使用")
        }
    }
}
