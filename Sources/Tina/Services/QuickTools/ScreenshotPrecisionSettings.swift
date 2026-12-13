// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

enum ScreenshotPrecisionText: Int {
    case adjust, blur, history, element, exclude, grid, crosshair, coordinates, off, middle, double, invalid, all, name, step, portable, retake, actual, loop

    func label(_ language: AppLanguage = L10n.shared.language) -> String {
        let row: String
        switch language {
        case .enUS, .nl, .cs, .ca: row = "Adjust after release|Cancel on focus loss|Region history|Detect controls via Accessibility|Excluded apps|Grid|Crosshair|Coordinates|Disable magnifier|Middle click|Double click|Check dimensions or reselect display|All displays|Preset name|Zoom step|Portable size template|Recapture|Actual pixels|Loop"
        case .ptBR: row = "Ajustar ao soltar|Cancelar ao perder foco|Histórico de regiões|Detectar controles via Acessibilidade|Apps excluídos|Grade|Mira|Coordenadas|Desativar lupa|Clique do meio|Clique duplo|Verifique dimensões ou selecione a tela|Todas as telas|Nome da predefinição|Passo de zoom|Modelo de tamanho portátil|Capturar novamente|Pixels reais|Repetir"
        case .tr: row = "Bırakınca ayarla|Odak kaybında iptal et|Bölge geçmişi|Erişilebilirlik ile denetimleri algıla|Hariç tutulan uygulamalar|Izgara|Artı işareti|Koordinatlar|Büyüteci kapat|Orta tıklama|Çift tıklama|Boyutları kontrol edin veya ekranı seçin|Tüm ekranlar|Ön ayar adı|Yakınlaştırma adımı|Taşınabilir boyut şablonu|Yeniden yakala|Gerçek pikseller|Döngü"
        case .ru: row = "Настроить после отпускания|Отмена при потере фокуса|История областей|Поиск элементов через Универсальный доступ|Исключённые приложения|Сетка|Прицел|Координаты|Отключить лупу|Средняя кнопка|Двойной щелчок|Проверьте размеры или выберите экран|Все экраны|Название шаблона|Шаг масштаба|Переносимый шаблон размера|Снять повторно|Исходные пиксели|По кругу"
        case .es: row = "Ajustar al soltar|Cancelar al perder el foco|Historial de regiones|Detectar controles con Accesibilidad|Apps excluidas|Cuadrícula|Mira|Coordenadas|Desactivar lupa|Clic central|Doble clic|Verifica las medidas o selecciona la pantalla|Todas las pantallas|Nombre del ajuste|Paso de zoom|Plantilla de tamaño portátil|Volver a capturar|Píxeles reales|Repetir"
        case .sk: row = "Upraviť po uvoľnení|Zrušiť pri strate zamerania|História oblastí|Zistiť prvky cez Prístupnosť|Vylúčené aplikácie|Mriežka|Kríž|Súradnice|Vypnúť lupu|Stredné tlačidlo|Dvojklik|Skontrolujte rozmery alebo vyberte displej|Všetky displeje|Názov predvoľby|Krok priblíženia|Prenosná šablóna veľkosti|Zachytiť znova|Skutočné pixely|Opakovať"
        case .de: row = "Nach Loslassen anpassen|Bei Fokusverlust abbrechen|Bereichsverlauf|Elemente über Bedienungshilfen erkennen|Ausgeschlossene Apps|Raster|Fadenkreuz|Koordinaten|Lupe ausschalten|Mittelklick|Doppelklick|Maße prüfen oder Bildschirm wählen|Alle Bildschirme|Vorlagenname|Zoomschritt|Übertragbare Größenvorlage|Erneut aufnehmen|Originalpixel|Wiederholen"
        case .fr: row = "Ajuster après relâchement|Annuler à la perte du focus|Historique des zones|Détecter les contrôles via Accessibilité|Apps exclues|Grille|Réticule|Coordonnées|Désactiver la loupe|Clic central|Double clic|Vérifiez les dimensions ou choisissez un écran|Tous les écrans|Nom du préréglage|Pas du zoom|Modèle de taille portable|Recapturer|Pixels réels|En boucle"
        case .it: row = "Regola al rilascio|Annulla alla perdita di focus|Cronologia aree|Rileva controlli con Accessibilità|App escluse|Griglia|Mirino|Coordinate|Disattiva lente|Clic centrale|Doppio clic|Verifica dimensioni o scegli lo schermo|Tutti gli schermi|Nome predefinito|Passo zoom|Modello di dimensioni portatile|Cattura di nuovo|Pixel reali|Ripeti"
        case .ja: row = "ボタンを離してから調整|フォーカスを失うとキャンセル|範囲履歴|アクセシビリティでコントロールを検出|除外するアプリ|グリッド|十字線|座標|拡大鏡を無効化|中クリック|ダブルクリック|サイズを確認するか画面を再選択|すべての画面|プリセット名|ズーム幅|持ち運べるサイズテンプレート|再撮影|実ピクセル|ループ"
        case .ko: row = "놓은 후 조정|초점 상실 시 취소|영역 기록|손쉬운 사용으로 컨트롤 감지|제외 앱|격자|십자선|좌표|확대경 끄기|가운데 클릭|이중 클릭|크기 확인 또는 화면 다시 선택|모든 화면|프리셋 이름|확대 단계|휴대용 크기 템플릿|다시 캡처|실제 픽셀|반복"
        case .uk: row = "Змінити після відпускання|Скасувати при втраті фокуса|Історія ділянок|Пошук елементів через Доступність|Виключені програми|Сітка|Приціл|Координати|Вимкнути лупу|Середня кнопка|Подвійний клік|Перевірте розмір або виберіть екран|Усі екрани|Назва шаблону|Крок масштабу|Переносний шаблон розміру|Зняти повторно|Фактичні пікселі|По колу"
        case .zhHans: row = "松手后调整|失焦取消|选区历史|通过辅助功能探测控件|排除应用|网格|十字线|坐标|关闭放大镜|中键|双击|检查尺寸或重新选择屏幕|所有屏幕|预设名称|缩放步长|可移植尺寸模板|重新截图|实际像素|循环"
        case .zhTW, .zhHK: row = "放開後調整|失焦取消|選區記錄|透過輔助使用偵測控制項|排除應用程式|格線|十字線|座標|關閉放大鏡|中鍵|按兩下|檢查尺寸或重新選擇螢幕|所有螢幕|預設名稱|縮放步長|可攜式尺寸範本|重新截圖|實際像素|循環"
        }
        return String(row.split(separator: "|")[rawValue])
    }
}


private struct PrecisionActionPicker: View {
    let label: String
    @Binding var value: String
    var body: some View {
        let s = FeatureStrings.screenshot(L10n.shared.language)
        Picker(label, selection: $value) {
            Text(s.defaultActionLabel).tag("")
            Text(s.copyButton).tag("copy")
            Text(s.pinButton).tag("pin")
            Text(s.editButton).tag("edit")
            Text(s.saveButton).tag("save")
        }
    }
}

struct ScreenshotPrecisionSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(DefaultsKey.precisionAdjust) private var adjust = false
    @AppStorage(DefaultsKey.precisionLimit) private var limit = 10
    @AppStorage(DefaultsKey.precisionLoop) private var loop = true
    @AppStorage(DefaultsKey.precisionBlur) private var blur = false
    @AppStorage(DefaultsKey.precisionAX) private var ax = false
    @AppStorage(DefaultsKey.precisionExcluded) private var excluded = ""
    @AppStorage(DefaultsKey.precisionOff) private var off = false
    @AppStorage(DefaultsKey.precisionEnter) private var enter = ""
    @AppStorage(DefaultsKey.precisionDouble) private var double = "copy"
    @AppStorage(DefaultsKey.precisionMiddle) private var middle = "pin"
    @AppStorage(DefaultsKey.precisionGrid) private var grid = true
    @AppStorage(DefaultsKey.precisionCross) private var cross = true
    @AppStorage(DefaultsKey.precisionCoordinates) private var coordinates = true
    @AppStorage(DefaultsKey.precisionStep) private var step = 1.0
    @AppStorage(DefaultsKey.precisionP3) private var p3 = false
    @State private var screens = NSScreen.screens
    @ObservedObject private var permissions = Permissions.shared

    var body: some View {
        let s = FeatureStrings.screenshot(l10n.language)
        VStack(alignment: .leading, spacing: 8) {
            Toggle(ScreenshotPrecisionText.adjust.label(), isOn: $adjust)
            Text("⌥ · ⇧ · Tab · ← ↑ ↓ → · ␣ · X · R / ⇧R · , / . · E · P").font(.caption)
            Toggle(ScreenshotPrecisionText.blur.label(), isOn: $blur)
            PrecisionActionPicker(label: "↩", value: $enter)
            PrecisionActionPicker(label: ScreenshotPrecisionText.double.label(), value: $double)
            PrecisionActionPicker(label: ScreenshotPrecisionText.middle.label(), value: $middle)
            HStack {
                Stepper("\(ScreenshotPrecisionText.history.label()) × \(limit)", value: $limit, in: 1...100)
                Toggle(ScreenshotPrecisionText.loop.label(), isOn: $loop)
            }
            Toggle(ScreenshotPrecisionText.element.label(), isOn: $ax)
            if ax {
                TextField(ScreenshotPrecisionText.exclude.label() + " (com.apple.Safari)", text: $excluded)
                if !permissions.accessibility {
                    Button("⚠︎ " + ScreenshotPrecisionText.element.label()) { Permissions.shared.requestAccessibility() }
                }
            }
            Toggle(ScreenshotPrecisionText.off.label(), isOn: $off)
            if !off {
                HStack {
                    Toggle(ScreenshotPrecisionText.grid.label(), isOn: $grid)
                    Toggle(ScreenshotPrecisionText.crosshair.label(), isOn: $cross)
                    Toggle(ScreenshotPrecisionText.coordinates.label(), isOn: $coordinates)
                }
                Stepper("\(ScreenshotPrecisionText.step.label()) × \(step.formatted())", value: $step, in: 0.5...4, step: 0.5)
            }
            Toggle("Display P3", isOn: $p3)
            HStack {
                Menu(s.fullScreenCaptureButton) {
                    ForEach(screens, id: \.displayID) { screen in
                        Button(screen.localizedName) { ScreenshotPrecisionCapture.captureDisplays([screen.displayID]) }
                    }
                    Button(ScreenshotPrecisionText.all.label()) { ScreenshotPrecisionCapture.captureDisplays(screens.map(\.displayID)) }
                }
                Button(s.captureButton + " · X") { ScreenCaptureService.shared.capture(initial: .screenshot) }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.screens
        }
    }
}

struct ScreenshotRegionEditor: View {
    @State var form: ScreenshotRegionForm
    let layout: [ScreenshotRegionDisplay]
    let apply: (ScreenshotRegionForm, ScreenshotRegion, CGFloat) -> Void
    let close: () -> Void
    @AppStorage("screenshotPrecisionLocalPresets") private var data = Data()
    @AppStorage("screenshotPrecisionSizeTemplates") private var templates = Data()
    @State private var portable = false

    private var presets: [ScreenshotRegionForm] {
        if portable {
            return ((try? JSONDecoder().decode([ScreenshotSizeTemplate].self, from: templates)) ?? [])
                .map(ScreenshotRegionForm.init(template:))
        }
        return ((try? JSONDecoder().decode([ScreenshotRegionForm].self, from: data)) ?? []).filter { $0.fields.count == 5 }
    }

    private func binding(_ id: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    private func load(_ item: ScreenshotRegionForm) {
        form = item
        form.displayID = layout.first { item.binding != nil && binding($0.id) == item.binding }?.id ?? 0
    }

    private func save(_ items: [ScreenshotRegionForm]) {
        if portable {
            let sizes = items.compactMap { ScreenshotSizeTemplate($0) }
            if let encoded = try? JSONEncoder().encode(sizes) { templates = encoded }
        } else if let encoded = try? JSONEncoder().encode(items) { data = encoded }
    }

    private func link(_ index: Int) {
        guard let lock = form.lock, let value = Double(form.fields[index]),
              let screen = layout.first(where: { $0.id == form.displayID }) else { return }
        let factor = form.pixels ? 1 : screen.scale
        let linked = index == 2 ? value / lock : value * lock
        form.fields[index == 2 ? 3 : 2] = String(Double((linked * factor).rounded() / factor))
    }

    var body: some View {
        let s = FeatureStrings.screenshot(L10n.shared.language)
        let result = ScreenshotSupport.allowedDelays.contains(form.delay)
            && ["", "copy", "pin", "edit", "save"].contains(form.action) ? form.resolve(layout) : nil
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker(s.fullScreenCaptureButton, selection: $form.displayID) {
                    if form.displayID == 0 { Text(ScreenshotPrecisionText.invalid.label()).tag(UInt32(0)) }
                    ForEach(NSScreen.screens, id: \.displayID) { screen in
                        Text("\(screen.localizedName) · \(screen.displayID)").tag(screen.displayID)
                    }
                }
                Button(form.pixels ? "px ⇄ pt" : "pt ⇄ px") {
                    guard let display = layout.first(where: { $0.id == form.displayID }) else { return }
                    form.switchUnits(scale: display.scale)
                }.disabled(result == nil)
            }
            HStack {
                ForEach(0..<5) { i in
                    VStack {
                        Text(["X","Y","W","H",s.backdropCornersLabel][i])
                        TextField("", text: Binding(get: { form.fields[i] }, set: { value in
                            form.fields[i] = value
                            if i == 2 || i == 3 { link(i) }
                        })).accessibilityLabel(["X","Y","W","H",s.backdropCornersLabel][i])
                    }
                }
                Text(form.pixels ? "px" : "pt")
            }
            HStack {
                TextField("W:H", text: Binding(get: { form.ratio }, set: { form.ratio = $0; link(2) }))
                ForEach(["1:1","4:3","16:9","9:16"], id: \.self) { ratio in
                    Button(ratio) { form.ratio = ratio; link(2) }
                }
                Button("W:H") { form.ratio = form.fields[2] + ":" + form.fields[3] }
                Button("×") { form.ratio = "" }
            }
            HStack {
                Toggle(s.pointerToggle, isOn: $form.pointer)
                Picker(s.delayLabel, selection: $form.delay) {
                    ForEach(ScreenshotSupport.allowedDelays, id: \.self) { Text("\($0) s").tag($0) }
                }
            }
            PrecisionActionPicker(label: s.defaultActionLabel, value: $form.action)
            Toggle(ScreenshotPrecisionText.portable.label(), isOn: $portable)
                .onChange(of: portable) { _, _ in form.id = UUID() }
            HStack {
                Menu(s.backdropSavePreset) {
                    ForEach(presets) { item in Button(item.name) { load(item) } }
                }
                TextField(ScreenshotPrecisionText.name.label(), text: $form.name)
                Button(s.saveButton) {
                    form.binding = portable ? nil : binding(form.displayID)
                    var items = presets
                    if let i = items.firstIndex(where: { $0.id == form.id }) { items[i] = form }
                    else { items.append(form) }
                    save(items)
                }.disabled(result == nil || form.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let i = presets.firstIndex(where: { $0.id == form.id }) {
                HStack {
                    Button(s.copyButton) {
                        form.id = UUID()
                        form.name += " 2"
                        save(presets + [form])
                    }.disabled(result == nil || form.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("↑") { var items = presets; items.swapAt(i, i - 1); save(items) }.disabled(i == 0)
                    Button("↓") { var items = presets; items.swapAt(i, i + 1); save(items) }.disabled(i + 1 == presets.count)
                    Button(s.backdropDeletePreset) { save(presets.filter { $0.id != form.id }); form.id = UUID() }
                }
            }
            HStack {
                if let (region, _) = result {
                    Text("\(Int(region.rect.width * region.display.scale)) × \(Int(region.rect.height * region.display.scale)) px")
                } else { Text(ScreenshotPrecisionText.invalid.label()).foregroundStyle(.red) }
                Spacer()
                Button(s.cancel, action: close)
                Button(s.done) { if let (r, radius) = result { apply(form, r, radius) } }.disabled(result == nil)
            }
        }.padding().frame(width: 540).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}
