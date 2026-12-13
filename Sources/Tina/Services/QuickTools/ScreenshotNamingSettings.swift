// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import SwiftUI

extension QuickToolHUD {
    /// Only for completed outputs. Errors, authorization and partial results use show directly.
    @MainActor static func screenshotSuccess(icon: String = "camera.viewfinder", message: String,
                                             silent: Bool? = nil) {
        let defaults = UserDefaults.standard
        let feedback = ScreenshotNaming.Feedback.success(
            silent: silent ?? defaults.bool(forKey: ScreenshotNaming.silentKey),
            sound: defaults.bool(forKey: ScreenshotNaming.soundKey))
        guard feedback != .silent else { return }
        if feedback == .hudAndSound { NSSound(named: "Pop")?.play() }
        show(icon: icon, message: message)
    }
}

struct ScreenshotNamingSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @AppStorage(ScreenshotNaming.titleKey) private var title = false
    @AppStorage(ScreenshotNaming.metadataKey) private var metadata = false
    @AppStorage(ScreenshotNaming.soundKey) private var sound = false
    @AppStorage(ScreenshotNaming.silentKey) private var silent = false
    @AppStorage(DefaultsKey.screenshotFileNamePattern) private var pattern = ""
    @AppStorage(DefaultsKey.screenshotFileNumberNext) private var number = 1

    var body: some View {
        let labels = ScreenshotNamingStrings(l10n.language)
        VStack(alignment: .leading, spacing: 6) {
            Text(labels.tokens).font(.caption).foregroundStyle(.secondary)
            if pattern.contains("%app") || pattern.contains("%title") {
                Text(ScreenshotSupport.expandFileNamePattern(pattern, date: Date(), number: number,
                                                            source: .example, allowTitle: title) + ".png")
                    .font(.caption.monospaced()).textSelection(.enabled)
            }
            Toggle(labels.title, isOn: $title)
            Toggle(labels.metadata, isOn: $metadata)
            Toggle(labels.sound, isOn: $sound).disabled(silent)
            Toggle(labels.silent, isOn: $silent)
        }
    }
}

private struct ScreenshotNamingStrings {
    let tokens, title, metadata, sound, silent: String

    init(_ language: AppLanguage) {
        switch language {
        case .enUS, .nl, .cs, .ca:
            (tokens, title, metadata, sound, silent) = ("%app application · %title window title", "Allow private window titles in filenames", "Tag files with Tina as creator", "Play a sound on success", "Hide success messages and sounds")
        case .ptBR:
            (tokens, title, metadata, sound, silent) = ("%app aplicativo · %title título da janela", "Permitir títulos privados nos nomes de arquivo", "Marcar Tina como criador dos arquivos", "Tocar som ao concluir", "Ocultar mensagens e sons de sucesso")
        case .tr:
            (tokens, title, metadata, sound, silent) = ("%app uygulama · %title pencere başlığı", "Dosya adlarında özel pencere başlıklarına izin ver", "Dosyayı oluşturan olarak Tina’yı işaretle", "Başarı sesi çal", "Başarı mesajlarını ve seslerini kapat")
        case .ru:
            (tokens, title, metadata, sound, silent) = ("%app приложение · %title заголовок окна", "Разрешить личные заголовки окон в именах файлов", "Указывать Tina как создателя файлов", "Звук при успехе", "Отключить сообщения и звуки об успехе")
        case .es:
            (tokens, title, metadata, sound, silent) = ("%app aplicación · %title título de ventana", "Permitir títulos privados en los nombres de archivo", "Indicar Tina como creador de los archivos", "Reproducir sonido al finalizar", "Ocultar avisos y sonidos de éxito")
        case .sk:
            (tokens, title, metadata, sound, silent) = ("%app aplikácia · %title názov okna", "Povoliť súkromné názvy okien v názvoch súborov", "Označiť Tinu ako tvorcu súborov", "Prehrať zvuk pri úspechu", "Skryť správy a zvuky pri úspechu")
        case .de:
            (tokens, title, metadata, sound, silent) = ("%app Anwendung · %title Fenstertitel", "Private Fenstertitel in Dateinamen erlauben", "Tina als Ersteller der Dateien speichern", "Ton bei Erfolg abspielen", "Erfolgsmeldungen und Töne deaktivieren")
        case .fr:
            (tokens, title, metadata, sound, silent) = ("%app application · %title titre de fenêtre", "Autoriser les titres privés dans les noms de fichiers", "Indiquer Tina comme créateur des fichiers", "Jouer un son en cas de succès", "Masquer les messages et sons de réussite")
        case .it:
            (tokens, title, metadata, sound, silent) = ("%app applicazione · %title titolo finestra", "Consenti titoli privati nei nomi dei file", "Indica Tina come creatore dei file", "Riproduci un suono al completamento", "Nascondi messaggi e suoni di successo")
        case .ja:
            (tokens, title, metadata, sound, silent) = ("%app アプリ · %title ウインドウタイトル", "個人情報を含む可能性のあるタイトルをファイル名に許可", "作成元として Tina を記録", "成功時に音を鳴らす", "成功時の通知と音をオフにする")
        case .ko:
            (tokens, title, metadata, sound, silent) = ("%app 앱 · %title 창 제목", "파일 이름에 개인 정보가 포함된 창 제목 허용", "파일 생성자로 Tina 기록", "성공 시 소리 재생", "성공 메시지와 소리 끄기")
        case .uk:
            (tokens, title, metadata, sound, silent) = ("%app програма · %title заголовок вікна", "Дозволити приватні заголовки вікон у назвах файлів", "Позначати Tina як творця файлів", "Звук у разі успіху", "Вимкнути повідомлення та звуки успіху")
        case .zhHans:
            (tokens, title, metadata, sound, silent) = ("%app 应用名 · %title 窗口标题", "允许文件名包含可能涉及隐私的窗口标题", "在文件元数据中记录创建者 Tina", "成功时播放提示音", "成功时不显示提示或播放声音")
        case .zhTW, .zhHK:
            (tokens, title, metadata, sound, silent) = ("%app 應用程式名稱 · %title 視窗標題", "允許檔名包含可能涉及隱私的視窗標題", "在檔案中記錄建立者 Tina", "成功時播放提示音", "成功時不顯示提示或播放聲音")
        }
    }
}
