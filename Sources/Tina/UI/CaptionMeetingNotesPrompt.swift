// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

enum CaptionExportPrompt {
    static func resolve(_ request: CaptionExportRequest, language: AppLanguage,
                        onPublished: @escaping (URL) -> Void) {
        do {
            if let url = try request.publish(to: .saveFolder) { onPublished(url) }
        } catch {
            let strings = FeatureStrings.captions(language)
            let alert = failureAlert(strings)
            let offersRetry = request.canRetryInDefaultFolder
            if offersRetry {
                alert.addButton(withTitle: strings.retryExportInDefaultFolder)
                alert.buttons.first?.keyEquivalent = ""
                alert.addButton(withTitle: L10n.shared.s.uninstallerCancel)
                alert.buttons.last?.keyEquivalent = "\u{1b}"
            }
            NonModalAlert.present(alert) { response in
                guard offersRetry, response == .alertFirstButtonReturn else { return }
                do {
                    if let url = try request.publish(to: .defaultFolder) { onPublished(url) }
                } catch {
                    NonModalAlert.present(failureAlert(strings)) { _ in }
                }
            }
        }
    }

    private static func failureAlert(_ strings: CaptionFeatureStrings) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = strings.title
        alert.informativeText = strings.exportFailed
        return alert
    }
}

enum CaptionMeetingNotesPrompt {
    static func present(fileURL: URL, language: AppLanguage) {
        let strings = FeatureStrings.captionMeetingNotes(language)
        guard let handoff = try? CaptionMeetingNotesHandoff.prepare(
            strings: strings, exportMarkdown: { fileURL }, copy: copy
        ) else { return }
        let alert = NSAlert()
        alert.messageText = strings.title
        alert.informativeText = strings.privacyNote
        alert.accessoryView = NSHostingView(
            rootView:
                CaptionMeetingNotesPromptView(handoff: handoff, strings: strings)
                .frame(width: 560, height: 380))
        NonModalAlert.present(alert) { _ in }
    }

    static func copy(_ prompt: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(prompt, forType: .string)
    }
}

private struct CaptionMeetingNotesPromptView: View {
    @State var handoff: CaptionMeetingNotesHandoff
    let strings: CaptionMeetingNotesStrings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                Text(handoff.prompt)
                    .font(.system(size: 13))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(handoff.copied ? strings.copied : strings.copyFailed)
                .font(.callout)
                .foregroundStyle(handoff.copied ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
            Button(strings.copyPrompt) {
                handoff.copy(using: CaptionMeetingNotesPrompt.copy)
            }
        }
    }
}
