// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

enum CaptionMeetingNotesPrompt {
    static func present(exportMarkdown: () -> URL?, language: AppLanguage) {
        let strings = FeatureStrings.captionMeetingNotes(language)
        do {
            let handoff = try CaptionMeetingNotesHandoff.prepare(
                strings: strings, exportMarkdown: exportMarkdown, copy: copy)
            let alert = NSAlert()
            alert.messageText = strings.title
            alert.informativeText = strings.privacyNote
            alert.accessoryView = NSHostingView(
                rootView:
                    CaptionMeetingNotesPromptView(handoff: handoff, strings: strings)
                    .frame(width: 560, height: 380))
            NonModalAlert.present(alert) { _ in }
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = strings.title
            alert.informativeText = FeatureStrings.captions(language).exportFailed
            NonModalAlert.present(alert) { _ in }
        }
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
