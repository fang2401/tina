// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

struct CaptionTranslationStrings {
    let title: String
    let mode: String
    let original: String
    let translated: String
    let bilingual: String
    let target: String
    let system: String
    let offline: String
    let newerOS: String
    let prepare: String
    let checking: String
    let needsDownload: String
    let preparing: String
    let ready: String
    let unavailable: String
    let failed: String

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS, .nl, .cs, .ca:
            return Self(
                title: "Caption translation",
                mode: "Display",
                original: "Original only",
                translated: "Translation only",
                bilingual: "Original and translation",
                target: "Translate to",
                system: "System language",
                offline: "Translation runs on this Mac. Prepare languages before use.",
                newerOS: "Caption translation requires macOS 15 or later.",
                prepare: "Prepare Languages",
                checking: "Checking languages…",
                needsDownload: "Download required",
                preparing: "Preparing languages…",
                ready: "Languages ready",
                unavailable: "This language pair is unavailable.",
                failed: "Couldn’t prepare translation languages. Try again.")
        case .ptBR:
            return Self(
                title: "Tradução de legendas",
                mode: "Exibição",
                original: "Somente o original",
                translated: "Somente a tradução",
                bilingual: "Original e tradução",
                target: "Traduzir para",
                system: "Idioma do sistema",
                offline: "A tradução é feita neste Mac. Prepare os idiomas antes de usar o recurso.",
                newerOS: "A tradução de legendas exige o macOS 15 ou posterior.",
                prepare: "Preparar idiomas",
                checking: "Verificando idiomas…",
                needsDownload: "Download necessário",
                preparing: "Preparando idiomas…",
                ready: "Idiomas prontos",
                unavailable: "Este par de idiomas não está disponível.",
                failed: "Não foi possível preparar os idiomas para tradução. Tente novamente.")
        case .tr:
            return Self(
                title: "Altyazı çevirisi",
                mode: "Görünüm",
                original: "Yalnızca özgün metin",
                translated: "Yalnızca çeviri",
                bilingual: "Özgün metin ve çeviri",
                target: "Çeviri dili",
                system: "Sistem dili",
                offline: "Çeviri bu Mac’te yapılır. Kullanmadan önce dilleri hazırlayın.",
                newerOS: "Altyazı çevirisi macOS 15 veya üstünü gerektirir.",
                prepare: "Dilleri hazırla",
                checking: "Diller kontrol ediliyor…",
                needsDownload: "İndirme gerekli",
                preparing: "Diller hazırlanıyor…",
                ready: "Diller hazır",
                unavailable: "Bu dil çifti kullanılamıyor.",
                failed: "Çeviri dilleri hazırlanamadı. Yeniden deneyin.")
        case .ru:
            return Self(
                title: "Перевод субтитров",
                mode: "Отображение",
                original: "Только оригинал",
                translated: "Только перевод",
                bilingual: "Оригинал и перевод",
                target: "Язык перевода",
                system: "Язык системы",
                offline: "Перевод выполняется на этом Mac. Подготовьте языки перед использованием.",
                newerOS: "Для перевода субтитров требуется macOS 15 или новее.",
                prepare: "Подготовить языки",
                checking: "Проверяем языки…",
                needsDownload: "Требуется загрузка",
                preparing: "Подготавливаем языки…",
                ready: "Языки готовы",
                unavailable: "Эта языковая пара недоступна.",
                failed: "Не удалось подготовить языки для перевода. Попробуйте ещё раз.")
        case .es:
            return Self(
                title: "Traducción de subtítulos",
                mode: "Visualización",
                original: "Solo el original",
                translated: "Solo la traducción",
                bilingual: "Original y traducción",
                target: "Traducir a",
                system: "Idioma del sistema",
                offline: "La traducción se realiza en este Mac. Prepara los idiomas antes de usarla.",
                newerOS: "La traducción de subtítulos requiere macOS 15 o posterior.",
                prepare: "Preparar idiomas",
                checking: "Comprobando idiomas…",
                needsDownload: "Se requiere una descarga",
                preparing: "Preparando idiomas…",
                ready: "Idiomas listos",
                unavailable: "Este par de idiomas no está disponible.",
                failed: "No se pudieron preparar los idiomas para la traducción. Inténtalo de nuevo.")
        case .sk:
            return Self(
                title: "Preklad titulkov",
                mode: "Zobrazenie",
                original: "Iba originál",
                translated: "Iba preklad",
                bilingual: "Originál a preklad",
                target: "Cieľový jazyk",
                system: "Jazyk systému",
                offline: "Preklad prebieha na tomto Macu. Pred použitím pripravte jazyky.",
                newerOS: "Preklad titulkov vyžaduje macOS 15 alebo novší.",
                prepare: "Pripraviť jazyky",
                checking: "Kontrolujú sa jazyky…",
                needsDownload: "Vyžaduje sa stiahnutie",
                preparing: "Pripravujú sa jazyky…",
                ready: "Jazyky sú pripravené",
                unavailable: "Táto jazyková dvojica nie je dostupná.",
                failed: "Jazyky na preklad sa nepodarilo pripraviť. Skúste to znova.")
        case .de:
            return Self(
                title: "Untertitelübersetzung",
                mode: "Anzeige",
                original: "Nur Original",
                translated: "Nur Übersetzung",
                bilingual: "Original und Übersetzung",
                target: "Übersetzen in",
                system: "Systemsprache",
                offline: "Die Übersetzung erfolgt auf diesem Mac. Bereite die Sprachen vor der ersten Verwendung vor.",
                newerOS: "Die Untertitelübersetzung erfordert macOS 15 oder neuer.",
                prepare: "Sprachen vorbereiten",
                checking: "Sprachen werden geprüft…",
                needsDownload: "Download erforderlich",
                preparing: "Sprachen werden vorbereitet…",
                ready: "Sprachen sind bereit",
                unavailable: "Dieses Sprachpaar ist nicht verfügbar.",
                failed: "Die Sprachen für die Übersetzung konnten nicht vorbereitet werden. Versuche es erneut.")
        case .fr:
            return Self(
                title: "Traduction des sous-titres",
                mode: "Affichage",
                original: "Original uniquement",
                translated: "Traduction uniquement",
                bilingual: "Original et traduction",
                target: "Traduire en",
                system: "Langue du système",
                offline: "La traduction s’effectue sur ce Mac. Préparez les langues avant de les utiliser.",
                newerOS: "La traduction des sous-titres nécessite macOS 15 ou ultérieur.",
                prepare: "Préparer les langues",
                checking: "Vérification des langues…",
                needsDownload: "Téléchargement nécessaire",
                preparing: "Préparation des langues…",
                ready: "Langues prêtes",
                unavailable: "Cette paire de langues n’est pas disponible.",
                failed: "Impossible de préparer les langues pour la traduction. Réessayez.")
        case .it:
            return Self(
                title: "Traduzione dei sottotitoli",
                mode: "Visualizzazione",
                original: "Solo originale",
                translated: "Solo traduzione",
                bilingual: "Originale e traduzione",
                target: "Traduci in",
                system: "Lingua di sistema",
                offline: "La traduzione avviene su questo Mac. Prepara le lingue prima dell’uso.",
                newerOS: "La traduzione dei sottotitoli richiede macOS 15 o successivo.",
                prepare: "Prepara le lingue",
                checking: "Verifica delle lingue…",
                needsDownload: "Download necessario",
                preparing: "Preparazione delle lingue…",
                ready: "Lingue pronte",
                unavailable: "Questa coppia di lingue non è disponibile.",
                failed: "Impossibile preparare le lingue per la traduzione. Riprova.")
        case .ja:
            return Self(
                title: "字幕の翻訳",
                mode: "表示",
                original: "原文のみ",
                translated: "翻訳のみ",
                bilingual: "原文と翻訳",
                target: "翻訳先の言語",
                system: "システム言語",
                offline: "翻訳はこの Mac 上で実行されます。使用前に言語を準備してください。",
                newerOS: "字幕の翻訳には macOS 15 以降が必要です。",
                prepare: "言語を準備",
                checking: "言語を確認中…",
                needsDownload: "ダウンロードが必要",
                preparing: "言語を準備中…",
                ready: "言語の準備完了",
                unavailable: "この言語の組み合わせは利用できません。",
                failed: "翻訳に必要な言語を準備できませんでした。もう一度お試しください。")
        case .ko:
            return Self(
                title: "자막 번역",
                mode: "표시 방식",
                original: "원문만",
                translated: "번역만",
                bilingual: "원문 및 번역",
                target: "번역 대상 언어",
                system: "시스템 언어",
                offline: "번역은 이 Mac에서 실행됩니다. 사용하기 전에 언어를 준비하세요.",
                newerOS: "자막 번역에는 macOS 15 이상이 필요합니다.",
                prepare: "언어 준비",
                checking: "언어 확인 중…",
                needsDownload: "다운로드 필요",
                preparing: "언어 준비 중…",
                ready: "언어 준비 완료",
                unavailable: "이 언어 조합은 사용할 수 없습니다.",
                failed: "번역에 사용할 언어를 준비하지 못했습니다. 다시 시도하세요.")
        case .uk:
            return Self(
                title: "Переклад субтитрів",
                mode: "Відображення",
                original: "Лише оригінал",
                translated: "Лише переклад",
                bilingual: "Оригінал і переклад",
                target: "Мова перекладу",
                system: "Мова системи",
                offline: "Переклад виконується на цьому Mac. Підготуйте мови перед використанням.",
                newerOS: "Для перекладу субтитрів потрібна macOS 15 або новіша версія.",
                prepare: "Підготувати мови",
                checking: "Перевіряємо мови…",
                needsDownload: "Потрібне завантаження",
                preparing: "Готуємо мови…",
                ready: "Мови готові",
                unavailable: "Ця мовна пара недоступна.",
                failed: "Не вдалося підготувати мови для перекладу. Спробуйте ще раз.")
        case .zhHans:
            return Self(
                title: "字幕翻译",
                mode: "显示方式",
                original: "仅显示原文",
                translated: "仅显示译文",
                bilingual: "原文和译文",
                target: "翻译为",
                system: "系统语言",
                offline: "翻译在这台 Mac 上进行。使用前请先准备所需语言。",
                newerOS: "字幕翻译需要 macOS 15 或更高版本。",
                prepare: "准备语言",
                checking: "正在检查语言…",
                needsDownload: "需要下载",
                preparing: "正在准备语言…",
                ready: "语言已就绪",
                unavailable: "此语言组合不可用。",
                failed: "无法准备翻译所需的语言。请重试。")
        case .zhTW:
            return Self(
                title: "字幕翻譯",
                mode: "顯示方式",
                original: "只顯示原文",
                translated: "只顯示譯文",
                bilingual: "原文與譯文",
                target: "翻譯成",
                system: "系統語言",
                offline: "翻譯在這部 Mac 上執行。使用前請先準備所需語言。",
                newerOS: "字幕翻譯需要 macOS 15 或更新版本。",
                prepare: "準備語言",
                checking: "正在檢查語言…",
                needsDownload: "需要下載",
                preparing: "正在準備語言…",
                ready: "語言已就緒",
                unavailable: "無法使用這組語言搭配。",
                failed: "無法準備翻譯所需的語言。請再試一次。")
        case .zhHK:
            return Self(
                title: "字幕翻譯",
                mode: "顯示方式",
                original: "只顯示原文",
                translated: "只顯示譯文",
                bilingual: "原文和譯文",
                target: "翻譯為",
                system: "系統語言",
                offline: "翻譯在這部 Mac 上進行。使用前請先準備所需語言。",
                newerOS: "字幕翻譯需要 macOS 15 或以上版本。",
                prepare: "準備語言",
                checking: "正在檢查語言…",
                needsDownload: "需要下載",
                preparing: "正在準備語言…",
                ready: "語言已準備就緒",
                unavailable: "此語言組合無法使用。",
                failed: "未能準備翻譯所需的語言。請再試一次。")
        }
    }
}
