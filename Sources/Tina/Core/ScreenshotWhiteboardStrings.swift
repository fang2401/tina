// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct ScreenshotWhiteboardStrings {
    let title: String
    let draw: String
    let desktop: String
    let hide: String
    let show: String
    let composite: String
    let record: String
    let source: String
    let printLabel: String
    let failed: String
    let saveChanges: String

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return Self(title: "Whiteboard",
                        draw: "Draw",
                        desktop: "Use desktop",
                        hide: "Hide ink",
                        show: "Show ink",
                        composite: "Save with screen",
                        record: "Include ink in recording?",
                        source: "Requires a source image",
                        printLabel: "Print",
                        failed: "Action failed",
                        saveChanges: "Save changes?")
        case .zhHans:
            return Self(title: "白板",
                        draw: "绘制",
                        desktop: "操作桌面",
                        hide: "隐藏笔迹",
                        show: "显示笔迹",
                        composite: "连同屏幕保存",
                        record: "录屏包含笔迹？",
                        source: "需要底图",
                        printLabel: "打印",
                        failed: "操作失败",
                        saveChanges: "保存更改？")
        case .zhTW, .zhHK:
            return Self(title: "白板",
                        draw: "繪製",
                        desktop: "操作桌面",
                        hide: "隱藏筆跡",
                        show: "顯示筆跡",
                        composite: "連同螢幕儲存",
                        record: "錄影包含筆跡？",
                        source: "需要底圖",
                        printLabel: "列印",
                        failed: "操作失敗",
                        saveChanges: "儲存變更？")
        case .ja:
            return Self(title: "ホワイトボード",
                        draw: "描画",
                        desktop: "デスクトップを操作",
                        hide: "描画を隠す",
                        show: "描画を表示",
                        composite: "画面と一緒に保存",
                        record: "録画に描画を含めますか？",
                        source: "元画像が必要です",
                        printLabel: "プリント",
                        failed: "操作に失敗しました",
                        saveChanges: "変更を保存しますか？")
        case .ko:
            return Self(title: "화이트보드",
                        draw: "그리기",
                        desktop: "데스크탑 조작",
                        hide: "필기 숨기기",
                        show: "필기 표시",
                        composite: "화면과 함께 저장",
                        record: "녹화에 필기를 포함할까요?",
                        source: "원본 이미지 필요",
                        printLabel: "인쇄",
                        failed: "작업 실패",
                        saveChanges: "변경 사항을 저장할까요?")
        case .ptBR:
            return Self(title: "Quadro branco",
                        draw: "Desenhar",
                        desktop: "Usar a mesa",
                        hide: "Ocultar traços",
                        show: "Mostrar traços",
                        composite: "Salvar com a tela",
                        record: "Gravar os traços?",
                        source: "Requer imagem de origem",
                        printLabel: "Imprimir",
                        failed: "Falha na ação",
                        saveChanges: "Salvar alterações?")
        case .tr:
            return Self(title: "Beyaz tahta",
                        draw: "Çiz",
                        desktop: "Masaüstünü kullan",
                        hide: "Çizimi gizle",
                        show: "Çizimi göster",
                        composite: "Ekranla kaydet",
                        record: "Çizim kayda eklensin mi?",
                        source: "Kaynak görsel gerekir",
                        printLabel: "Yazdır",
                        failed: "İşlem başarısız",
                        saveChanges: "Değişiklikler kaydedilsin mi?")
        case .ru:
            return Self(title: "Доска",
                        draw: "Рисовать",
                        desktop: "Рабочий стол",
                        hide: "Скрыть штрихи",
                        show: "Показать штрихи",
                        composite: "Сохранить с экраном",
                        record: "Включить штрихи в запись?",
                        source: "Нужно исходное изображение",
                        printLabel: "Печать",
                        failed: "Ошибка операции",
                        saveChanges: "Сохранить изменения?")
        case .uk:
            return Self(title: "Дошка",
                        draw: "Малювати",
                        desktop: "Робочий стіл",
                        hide: "Сховати штрихи",
                        show: "Показати штрихи",
                        composite: "Зберегти з екраном",
                        record: "Додати штрихи до запису?",
                        source: "Потрібне вихідне зображення",
                        printLabel: "Друк",
                        failed: "Помилка операції",
                        saveChanges: "Зберегти зміни?")
        case .es:
            return Self(title: "Pizarra",
                        draw: "Dibujar",
                        desktop: "Usar escritorio",
                        hide: "Ocultar trazos",
                        show: "Mostrar trazos",
                        composite: "Guardar con pantalla",
                        record: "¿Incluir trazos en la grabación?",
                        source: "Requiere imagen de origen",
                        printLabel: "Imprimir",
                        failed: "Error en la operación",
                        saveChanges: "¿Guardar cambios?")
        case .sk:
            return Self(title: "Tabuľa",
                        draw: "Kresliť",
                        desktop: "Používať plochu",
                        hide: "Skryť ťahy",
                        show: "Zobraziť ťahy",
                        composite: "Uložiť s obrazovkou",
                        record: "Zahrnúť ťahy do záznamu?",
                        source: "Vyžaduje zdrojový obrázok",
                        printLabel: "Tlačiť",
                        failed: "Operácia zlyhala",
                        saveChanges: "Uložiť zmeny?")
        case .de:
            return Self(title: "Whiteboard",
                        draw: "Zeichnen",
                        desktop: "Schreibtisch bedienen",
                        hide: "Striche ausblenden",
                        show: "Striche anzeigen",
                        composite: "Mit Bildschirm sichern",
                        record: "Striche aufnehmen?",
                        source: "Quellbild erforderlich",
                        printLabel: "Drucken",
                        failed: "Aktion fehlgeschlagen",
                        saveChanges: "Änderungen sichern?")
        case .fr:
            return Self(title: "Tableau blanc",
                        draw: "Dessiner",
                        desktop: "Utiliser le bureau",
                        hide: "Masquer les traits",
                        show: "Afficher les traits",
                        composite: "Enregistrer avec l’écran",
                        record: "Inclure les traits dans la vidéo ?",
                        source: "Image source requise",
                        printLabel: "Imprimer",
                        failed: "Échec de l’opération",
                        saveChanges: "Enregistrer les modifications ?")
        case .it:
            return Self(title: "Lavagna",
                        draw: "Disegna",
                        desktop: "Usa la scrivania",
                        hide: "Nascondi tratti",
                        show: "Mostra tratti",
                        composite: "Salva con schermo",
                        record: "Includere i tratti nella registrazione?",
                        source: "Serve un’immagine sorgente",
                        printLabel: "Stampa",
                        failed: "Operazione non riuscita",
                        saveChanges: "Salvare le modifiche?")
        }
    }
}
