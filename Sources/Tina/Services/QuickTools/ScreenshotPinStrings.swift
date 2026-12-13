// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit

enum PinLabel: Int, CaseIterable {
    case pins, group, hidden, show, destroy, unlock, top, spaces, find, frame, gray, invert, thumbnail, align,
        resize, session, storage, memory, failed, loop, transparent, select, rename, rotate, flip

    static func labels(_ language: AppLanguage) -> [String] {
        let row: String
        switch language {
        case .enUS, .nl, .cs, .ca:
            row =
                "Pins|Group|Hidden|Show|Destroy permanently|Unlock all|Always on top|All desktops|Recover offscreen|Current frame only|Grayscale|Invert|Thumbnail|Snap|Resize edges|Restore on launch|Local static images and layout · Clear here · Days|Free space or reduce image|Failed|Loop|Transparent pixels|Select|Rename|Rotate|Flip"
        case .ptBR:
            row =
                "Imagens fixadas|Grupo|Ocultas|Mostrar|Destruir para sempre|Desbloquear tudo|Sempre no topo|Todas as mesas|Recuperar fora da tela|Só quadro atual|Cinza|Inverter|Miniatura|Alinhar|Redimensionar bordas|Restaurar ao iniciar|Imagens estáticas e layout locais · Limpe aqui · Dias|Libere espaço ou reduza a imagem|Falha|Repetir|Pixels transparentes|Selecionar|Renomear|Girar|Espelhar"
        case .tr:
            row =
                "Sabit resimler|Grup|Gizli|Göster|Kalıcı sil|Tüm kilitleri aç|Üstte tut|Tüm masaüstleri|Ekran dışından getir|Yalnız geçerli kare|Gri tonlar|Ters çevir|Küçük resim|Hizala|Kenardan boyutlandır|Başlatırken geri yükle|Yerel sabit resimler ve düzen · Buradan temizle · Gün|Yer açın veya resmi küçültün|Başarısız|Döngü|Saydam pikseller|Seç|Yeniden adlandır|Döndür|Yansıt"
        case .ru:
            row =
                "Закреплённые|Группа|Скрыто|Показать|Удалить навсегда|Разблокировать все|Поверх окон|Все рабочие столы|Вернуть на экран|Только текущий кадр|Оттенки серого|Инверсия|Миниатюра|Привязка|Размер за края|Восстанавливать при запуске|Статичные снимки и расположение локально · Очистка здесь · Дни|Освободите место или уменьшите снимок|Ошибка|Повтор|Прозрачные пиксели|Выбрать|Переименовать|Повернуть|Отразить"
        case .es:
            row =
                "Imágenes fijadas|Grupo|Ocultas|Mostrar|Eliminar para siempre|Desbloquear todo|Siempre encima|Todos los escritorios|Recuperar fuera de pantalla|Solo fotograma actual|Escala de grises|Invertir|Miniatura|Alinear|Ajustar bordes|Restaurar al iniciar|Imágenes estáticas y diseño locales · Borrar aquí · Días|Libere espacio o reduzca la imagen|Error|Repetir|Píxeles transparentes|Seleccionar|Renombrar|Girar|Reflejar"
        case .sk:
            row =
                "Pripnuté obrázky|Skupina|Skryté|Zobraziť|Natrvalo odstrániť|Odomknúť všetky|Vždy navrchu|Všetky plochy|Vrátiť na obrazovku|Len aktuálna snímka|Odtiene sivej|Invertovať|Miniatúra|Prichytiť|Zmeniť veľkosť okrajmi|Obnoviť pri spustení|Lokálne statické obrázky a rozloženie · Vymazať tu · Dni|Uvoľnite miesto alebo zmenšite obrázok|Chyba|Opakovať|Priehľadné pixely|Vybrať|Premenovať|Otočiť|Prevrátiť"
        case .de:
            row =
                "Angeheftet|Gruppe|Ausgeblendet|Anzeigen|Endgültig löschen|Alle entsperren|Immer oben|Alle Schreibtische|Auf Bildschirm holen|Nur aktuelles Bild|Graustufen|Invertieren|Miniatur|Einrasten|Randgröße ändern|Beim Start wiederherstellen|Lokale Standbilder und Anordnung · Hier löschen · Tage|Platz schaffen oder Bild verkleinern|Fehler|Schleife|Transparente Pixel|Auswählen|Umbenennen|Drehen|Spiegeln"
        case .fr:
            row =
                "Épingles|Groupe|Masquées|Afficher|Supprimer définitivement|Tout déverrouiller|Toujours devant|Tous les bureaux|Ramener à l’écran|Image actuelle seule|Niveaux de gris|Inverser|Miniature|Aligner|Redimensionner par les bords|Restaurer au démarrage|Images fixes et disposition locales · Effacer ici · Jours|Libérez de l’espace ou réduisez l’image|Échec|Boucle|Pixels transparents|Sélectionner|Renommer|Tourner|Retourner"
        case .it:
            row =
                "Immagini fissate|Gruppo|Nascoste|Mostra|Elimina definitivamente|Sblocca tutto|Sempre in primo piano|Tutte le scrivanie|Riporta sullo schermo|Solo fotogramma attuale|Scala di grigi|Inverti|Miniatura|Allinea|Ridimensiona dai bordi|Ripristina all’avvio|Immagini statiche e disposizione locali · Cancella qui · Giorni|Libera spazio o riduci l’immagine|Errore|Ripeti|Pixel trasparenti|Seleziona|Rinomina|Ruota|Rifletti"
        case .ja:
            row =
                "ピン留め|グループ|非表示|表示|完全に削除|すべて解除|最前面|すべてのデスクトップ|画面内に戻す|現在のフレームのみ|グレースケール|反転|サムネイル|吸着|端でサイズ変更|起動時に復元|静止画と配置をローカル保存・ここで消去・日数|空き容量を増やすか画像を縮小|失敗|ループ|透明ピクセル|選択|名前変更|回転|反転"
        case .ko:
            row =
                "고정 이미지|그룹|숨김|표시|영구 삭제|모두 잠금 해제|항상 위|모든 데스크탑|화면으로 복귀|현재 프레임만|회색조|반전|축소판|맞춤|가장자리 크기 조정|시작 시 복원|로컬 정지 이미지와 배치 · 여기서 삭제 · 일수|공간 확보 또는 이미지 축소|실패|반복|투명 픽셀|선택|이름 변경|회전|뒤집기"
        case .uk:
            row =
                "Закріплені|Група|Приховано|Показати|Видалити назавжди|Розблокувати всі|Поверх вікон|Усі столи|Повернути на екран|Лише поточний кадр|Відтінки сірого|Інверсія|Мініатюра|Прив’язка|Змінити розмір за краї|Відновити при запуску|Локальні статичні знімки та розташування · Очистити тут · Дні|Звільніть місце або зменште знімок|Помилка|Повтор|Прозорі пікселі|Вибрати|Перейменувати|Повернути|Віддзеркалити"
        case .zhHans:
            row =
                "贴图|组|隐藏|显示|永久销毁|解除全部穿透|置顶|所有桌面|找回屏幕外贴图|仅当前帧|灰度|反色|缩略|吸附|拖边缩放|下次启动恢复贴图|本地保存静态成品和布局 · 在此清除 · 保留天数|请释放空间或缩小图片|失败|循环|透明像素|选择|重命名|旋转|翻转"
        case .zhTW, .zhHK:
            row =
                "貼圖|群組|隱藏|顯示|永久銷毀|解除全部穿透|置頂|所有桌面|找回螢幕外貼圖|僅目前影格|灰階|反色|縮圖|吸附|拖邊縮放|下次啟動復原貼圖|本機儲存靜態成品與佈局 · 在此清除 · 保留天數|請釋放空間或縮小圖片|失敗|循環|透明像素|選取|重新命名|旋轉|翻轉"
        }
        return row.components(separatedBy: "|")
    }
}
func pinText(_ key: PinLabel) -> String { PinLabel.labels(L10n.shared.language)[key.rawValue] }

var pinStrings: ScreenshotFeatureStrings { FeatureStrings.screenshot(L10n.shared.language) }

final class PinAction: NSMenuItem {
    let generation = ScreenshotPinController.shared.generation
    var performAction: (() -> Void)?
    @objc func runAction() {
        guard AppFeature.screenshot.isAvailable, generation == ScreenshotPinController.shared.generation,
            !ScreenshotPinController.shared.locked
        else { return }
        performAction?()
    }
}

extension NSMenu {
    func pinAction(_ name: String, _ checked: Bool = false, _ action: @escaping () -> Void) {
        let item = PinAction(title: name, action: #selector(PinAction.runAction), keyEquivalent: "")
        item.target = item
        item.state = checked ? .on : .off
        item.performAction = action
        addItem(item)
    }
    func pinSub(_ title: String) -> NSMenu {
        let sub = NSMenu()
        addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
        return sub
    }
}

func pinPrompt(_ title: String, _ initial: String? = nil, accept: String = "OK", cancel: String? = nil) -> String?
{
    let alert = NSAlert()
    alert.messageText = title
    let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 260, height: 24))
    if let initial {
        field.stringValue = initial
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
    }
    alert.addButton(withTitle: accept)
    alert.addButton(withTitle: cancel ?? pinStrings.cancel)
    guard alert.runModal() == .alertFirstButtonReturn, AppFeature.screenshot.isAvailable else { return nil }
    return field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
}

func pinWarning(_ message: String) {
    QuickToolHUD.show(icon: "exclamationmark.triangle", message: message)
}
