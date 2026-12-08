// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Imperative handle so toolbar buttons and clickable validation rows can open
/// the find bar, toggle comments, or jump straight to a line.
final class HostsEditorController {
    fileprivate weak var textView: HostsSyntaxTextView?
    fileprivate var onToggleComment: (() -> Void)?

    func openFindBar() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        textView.performFindPanelAction(item)
    }

    func toggleComment() {
        onToggleComment?()
    }

    func jumpToLine(_ lineNumber: Int) {
        guard let textView, lineNumber > 0 else { return }
        let nsText = textView.string as NSString
        var currentLine = 1
        var location = 0
        while location < nsText.length && currentLine < lineNumber {
            let range = nsText.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(range)
            currentLine += 1
        }
        let targetRange = nsText.lineRange(for: NSRange(location: min(location, nsText.length), length: 0))
        var cleanLength = targetRange.length
        while cleanLength > 0 {
            let ch = nsText.character(at: targetRange.location + cleanLength - 1)
            if ch == 0x0A || ch == 0x0D { cleanLength -= 1 } else { break }
        }
        let selectRange = NSRange(location: targetRange.location, length: cleanLength)
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(selectRange)
        textView.scrollRangeToVisible(targetRange)
        textView.showFindIndicator(for: selectRange)
    }
}

/// NSScrollView subclass that keeps clipping enabled on macOS 14+ and keeps
/// the document `NSTextView`'s size synced with the visible viewport (excluding
/// the vertical ruler and any active content insets).
final class HostsEditorScrollView: NSScrollView {
    var wrapsLines = true

    /// Visible document area inside the clip view after subtracting the
    /// vertical line-number ruler and any active insets.
    var visibleViewportSize: NSSize {
        let insets = contentView.contentInsets
        return NSSize(
            width: max(0, contentView.bounds.width - insets.left - insets.right),
            height: max(0, contentView.bounds.height - insets.top - insets.bottom)
        )
    }

    func syncDocumentSize() {
        guard let textView = documentView as? HostsSyntaxTextView else { return }
        let viewport = visibleViewportSize
        guard viewport.width > 0, viewport.height > 0 else { return }

        if abs(textView.minSize.width - viewport.width) > 0.5
            || abs(textView.minSize.height - viewport.height) > 0.5 {
            textView.minSize = viewport
        }
        if wrapsLines {
            if let container = textView.textContainer {
                let targetWidth = max(1, viewport.width - textView.textContainerInset.width * 2)
                if abs(container.containerSize.width - targetWidth) > 0.5 {
                    container.containerSize = NSSize(width: targetWidth,
                                                     height: CGFloat.greatestFiniteMagnitude)
                }
            }
            if abs(textView.frame.size.width - viewport.width) > 0.5 {
                textView.frame.size.width = viewport.width
                textView.sizeToFit()
            } else if textView.frame.size.height < viewport.height {
                textView.frame.size.height = viewport.height
            }
        } else {
            var targetWidth = viewport.width
            if let layoutManager = textView.layoutManager, let container = textView.textContainer {
                layoutManager.ensureLayout(for: container)
                let used = layoutManager.usedRect(for: container)
                let neededWidth = ceil(used.maxX + textView.textContainerInset.width * 2)
                targetWidth = max(viewport.width, neededWidth)
            }
            if abs(textView.frame.size.width - targetWidth) > 0.5 {
                textView.frame.size.width = targetWidth
            }
            if textView.frame.size.height < viewport.height {
                textView.frame.size.height = viewport.height
            }
        }
        textView.lineNumberRuler?.needsDisplay = true
    }

    override func layout() {
        super.layout()
        syncDocumentSize()
    }
}

/// Native AppKit code editor tailored for `/etc/hosts` and hosts profiles:
/// monospaced font, synced line-number gutter, syntax highlighting, managed
/// block markers, error line tinting, find bar (`⌘F`), comment toggle (`⌘/`),
/// and line movement (`⌥↑`/`⌥↓`).
struct HostsCodeEditor: NSViewRepresentable {
    @Binding var text: String
    var documentID: String
    var isReadOnly: Bool
    var wrapsLines: Bool
    var errorLines: Set<Int>
    var managedStartBadge: String
    var managedEndBadge: String
    var controller: HostsEditorController?
    var onSave: (() -> Void)? = nil

    func sizeThatFits(_ proposal: ProposedViewSize,
                      nsView: HostsEditorScrollView,
                      context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 420, height: 240))
    }

    static func makeConfiguredViews(
        frame: NSRect = NSRect(x: 0, y: 0, width: 480, height: 320),
        text: String,
        isReadOnly: Bool,
        wrapsLines: Bool,
        errorLines: Set<Int> = [],
        managedStartBadge: String = "Managed start",
        managedEndBadge: String = "Managed end"
    ) -> (scroll: HostsEditorScrollView, textView: HostsSyntaxTextView, ruler: HostsLineNumberRulerView) {
        let scroll = HostsEditorScrollView(frame: frame)
        scroll.clipsToBounds = true
        scroll.contentView.clipsToBounds = true
        scroll.wrapsLines = wrapsLines
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = !wrapsLines
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let contentSize = scroll.contentSize
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)

        let textContainer = NSTextContainer(
            size: NSSize(width: wrapsLines ? max(1, contentSize.width) : CGFloat.greatestFiniteMagnitude,
                         height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = wrapsLines
        textContainer.lineFragmentPadding = 8
        layoutManager.addTextContainer(textContainer)

        let textView = HostsSyntaxTextView(
            frame: NSRect(origin: .zero, size: contentSize),
            textContainer: textContainer)
        textView.clipsToBounds = true
        textView.minSize = contentSize
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !wrapsLines
        textView.autoresizingMask = wrapsLines ? [.width] : []
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: 6, height: 10)
        textView.allowsUndo = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.isEditable = !isReadOnly
        textView.isSelectable = true

        textView.highlightInvalid = !isReadOnly
        textView.errorLines = errorLines
        textView.managedStartBadge = managedStartBadge
        textView.managedEndBadge = managedEndBadge

        scroll.documentView = textView

        let ruler = HostsLineNumberRulerView(scrollView: scroll, textView: textView)
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        textView.lineNumberRuler = ruler

        textView.string = text
        textView.applySyntaxHighlighting()
        ruler.updateThicknessAndRedraw()
        scroll.tile()
        scroll.syncDocumentSize()

        return (scroll, textView, ruler)
    }

    func makeNSView(context: Context) -> HostsEditorScrollView {
        context.coordinator.isApplyingExternalText = true
        let (scroll, textView, ruler) = Self.makeConfiguredViews(
            text: text,
            isReadOnly: isReadOnly,
            wrapsLines: wrapsLines,
            errorLines: errorLines,
            managedStartBadge: managedStartBadge,
            managedEndBadge: managedEndBadge
        )
        context.coordinator.isApplyingExternalText = false

        context.coordinator.documentID = documentID
        context.coordinator.wrapsLines = wrapsLines
        context.coordinator.textView = textView
        context.coordinator.ruler = ruler
        context.coordinator.onSave = onSave
        context.coordinator.bind(controller: controller)

        textView.delegate = context.coordinator
        context.coordinator.installObservers(scrollView: scroll, textView: textView)
        context.coordinator.installKeyMonitor(for: textView)

        return scroll
    }

    static func dismantleNSView(_ nsView: HostsEditorScrollView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    func updateNSView(_ nsView: HostsEditorScrollView, context: Context) {
        guard let textView = nsView.documentView as? HostsSyntaxTextView else { return }
        context.coordinator.text = $text
        context.coordinator.onSave = onSave
        context.coordinator.bind(controller: controller)

        let editableChanged = textView.isEditable != !isReadOnly
        if editableChanged {
            textView.isEditable = !isReadOnly
            textView.highlightInvalid = !isReadOnly
        }

        let badgesChanged = textView.managedStartBadge != managedStartBadge
            || textView.managedEndBadge != managedEndBadge
        if badgesChanged {
            textView.managedStartBadge = managedStartBadge
            textView.managedEndBadge = managedEndBadge
        }

        let errorsChanged = textView.errorLines != errorLines
        if errorsChanged {
            textView.errorLines = errorLines
        }

        if context.coordinator.wrapsLines != wrapsLines {
            context.coordinator.wrapsLines = wrapsLines
            nsView.wrapsLines = wrapsLines
            applyWrapping(wrapsLines, scrollView: nsView, textView: textView)
        }

        let switchedDocument = context.coordinator.documentID != documentID
        if switchedDocument {
            context.coordinator.documentID = documentID
        }

        let needsTextSync = textView.string != text && !textView.hasMarkedText()
        if needsTextSync {
            let savedSelection = textView.selectedRange()
            context.coordinator.isApplyingExternalText = true
            textView.string = text
            textView.applySyntaxHighlighting()
            context.coordinator.isApplyingExternalText = false

            if switchedDocument {
                textView.undoManager?.removeAllActions()
                textView.setSelectedRange(NSRange(location: 0, length: 0))
                textView.scrollToBeginningOfDocument(nil)
            } else {
                let maxLen = (text as NSString).length
                let clampedLoc = min(savedSelection.location, maxLen)
                let clampedLen = min(savedSelection.length, maxLen - clampedLoc)
                textView.setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
            }
            context.coordinator.ruler?.updateThicknessAndRedraw()
            textView.sizeToFit()
            nsView.syncDocumentSize()
            nsView.needsLayout = true
        } else if editableChanged || badgesChanged || errorsChanged {
            if editableChanged {
                textView.applySyntaxHighlighting()
            }
            textView.needsDisplay = true
            context.coordinator.ruler?.needsDisplay = true
        }
    }

    static func applyWrapping(_ wraps: Bool, scrollView: HostsEditorScrollView, textView: HostsSyntaxTextView) {
        scrollView.wrapsLines = wraps
        scrollView.hasHorizontalScroller = !wraps
        textView.isHorizontallyResizable = !wraps
        textView.autoresizingMask = wraps ? [.width] : []
        if let container = textView.textContainer {
            container.widthTracksTextView = wraps
            if wraps {
                let width = max(1, scrollView.visibleViewportSize.width - textView.textContainerInset.width * 2)
                container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            } else {
                container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                                 height: CGFloat.greatestFiniteMagnitude)
            }
            textView.layoutManager?.ensureLayout(for: container)
        }
        scrollView.syncDocumentSize()
        textView.sizeToFit()
        scrollView.syncDocumentSize()
        scrollView.needsLayout = true
        textView.needsDisplay = true
        textView.lineNumberRuler?.needsDisplay = true
    }

    private func applyWrapping(_ wraps: Bool, scrollView: HostsEditorScrollView, textView: HostsSyntaxTextView) {
        Self.applyWrapping(wraps, scrollView: scrollView, textView: textView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var documentID: String = ""
        var wrapsLines: Bool = true
        var isApplyingExternalText = false
        var onSave: (() -> Void)?
        weak var textView: HostsSyntaxTextView?
        weak var ruler: HostsLineNumberRulerView?
        private var keyMonitor: Any?
        private var observers: [NSObjectProtocol] = []

        init(text: Binding<String>) {
            self.text = text
        }

        func bind(controller: HostsEditorController?) {
            controller?.textView = textView
            controller?.onToggleComment = { [weak self] in
                guard let self, let textView = self.textView, textView.isEditable else { return }
                _ = self.toggleComment(in: textView)
            }
        }

        func installObservers(scrollView: NSScrollView, textView: HostsSyntaxTextView) {
            scrollView.contentView.postsBoundsChangedNotifications = true
            let boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: scrollView.contentView,
                queue: .main
            ) { [weak self] _ in
                self?.ruler?.needsDisplay = true
                self?.textView?.needsDisplay = true
            }
            let frameObserver = NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: textView,
                queue: .main
            ) { [weak self] _ in
                self?.ruler?.updateThicknessAndRedraw()
            }
            observers = [boundsObserver, frameObserver]
        }

        func installKeyMonitor(for textView: HostsSyntaxTextView) {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self,
                      let textView = self.textView,
                      event.window === textView.window,
                      textView.window?.firstResponder === textView,
                      !textView.hasMarkedText()
                else { return event }

                let flags = event.modifierFlags.intersection([.command, .option, .shift, .control])

                // Cmd+S saves the active profile.
                if flags == .command && Int(event.keyCode) == kVK_ANSI_S {
                    guard textView.isEditable, let onSave = self.onSave else { return event }
                    DispatchQueue.main.async { onSave() }
                    return nil
                }

                // Cmd+/ toggles comments on the active or selected lines.
                if flags == .command && Int(event.keyCode) == kVK_ANSI_Slash {
                    guard textView.isEditable else { return event }
                    return self.toggleComment(in: textView) ? nil : event
                }

                // Option+Up / Option+Down moves the active line or selection block.
                if flags == .option {
                    let direction: PlainTextLineMover.Direction
                    switch Int(event.keyCode) {
                    case kVK_UpArrow: direction = .up
                    case kVK_DownArrow: direction = .down
                    default: return event
                    }
                    return self.moveLine(direction, in: textView) ? nil : event
                }

                return event
            }
        }

        func teardown() {
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
                self.keyMonitor = nil
            }
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
            observers.removeAll()
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingExternalText, let textView = notification.object as? HostsSyntaxTextView else { return }
            let current = textView.string
            if text.wrappedValue != current {
                text.wrappedValue = current
            }
            if !textView.hasMarkedText() {
                textView.applySyntaxHighlighting()
            }
            ruler?.updateThicknessAndRedraw()
            if !wrapsLines, let scrollView = textView.enclosingScrollView as? HostsEditorScrollView {
                scrollView.syncDocumentSize()
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isApplyingExternalText, let textView = notification.object as? HostsSyntaxTextView else { return }
            textView.needsDisplay = true
            ruler?.needsDisplay = true
        }

        private func toggleComment(in textView: HostsSyntaxTextView) -> Bool {
            let before = textView.selectedRange()
            guard let edit = HostsProfilesSupport.togglingComments(in: textView.string, selection: before)
            else { return false }
            textView.breakUndoCoalescing()
            Self.keepSelection(before, whenUndoing: true, in: textView)
            guard textView.shouldChangeText(in: edit.span, replacementString: edit.replacement) else { return false }
            textView.textStorage?.replaceCharacters(in: edit.span, with: edit.replacement)
            textView.didChangeText()
            Self.keepSelection(edit.selection, whenUndoing: false, in: textView)
            textView.setSelectedRange(edit.selection)
            textView.scrollRangeToVisible(edit.selection)
            return true
        }

        private func moveLine(_ direction: PlainTextLineMover.Direction, in textView: HostsSyntaxTextView) -> Bool {
            guard textView.isEditable else { return false }
            let before = textView.selectedRange()
            guard let result = PlainTextLineMover.moving(direction, in: textView.string, selection: before)
            else { return false }
            let full = textView.string as NSString
            let block = full.lineRange(for: before)
            let span = direction == .up
                ? NSUnionRange(full.lineRange(for: NSRange(location: block.location - 1, length: 0)), block)
                : NSUnionRange(block, full.lineRange(for: NSRange(location: NSMaxRange(block), length: 0)))
            let replacement = (result.text as NSString).substring(with: span)
            if replacement != full.substring(with: span) {
                textView.breakUndoCoalescing()
                Self.keepSelection(before, whenUndoing: true, in: textView)
                guard textView.shouldChangeText(in: span, replacementString: replacement) else { return false }
                textView.textStorage?.replaceCharacters(in: span, with: replacement)
                textView.didChangeText()
                Self.keepSelection(result.selection, whenUndoing: false, in: textView)
            }
            textView.setSelectedRange(result.selection)
            textView.scrollRangeToVisible(result.selection)
            return true
        }

        private static func keepSelection(_ selection: NSRange, whenUndoing: Bool, in textView: NSTextView) {
            textView.undoManager?.registerUndo(withTarget: textView) { textView in
                if textView.undoManager?.isUndoing == whenUndoing { textView.setSelectedRange(selection) }
                keepSelection(selection, whenUndoing: whenUndoing, in: textView)
            }
        }
    }
}

// MARK: - Syntax-highlighting NSTextView

final class HostsSyntaxTextView: NSTextView {
    static let editorFontSize: CGFloat = 12.5
    static let lineSpacing: CGFloat = 4.0

    var highlightInvalid = true
    var errorLines: Set<Int> = []
    var managedStartBadge: String = "Managed start"
    var managedEndBadge: String = "Managed end"
    weak var lineNumberRuler: HostsLineNumberRulerView?
    private(set) var managedMarkers: [HostsProfilesSupport.ManagedMarkerLine] = []

    var baseFont: NSFont {
        .monospacedSystemFont(ofSize: Self.editorFontSize, weight: .regular)
    }

    private var boldFont: NSFont {
        .monospacedSystemFont(ofSize: Self.editorFontSize, weight: .semibold)
    }

    private var baseParagraphStyle: NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = Self.lineSpacing
        return style
    }

    override func paste(_ sender: Any?) {
        pasteAsPlainText(sender)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applySyntaxHighlighting()
        lineNumberRuler?.needsDisplay = true
    }

    func applySyntaxHighlighting() {
        guard let storage = textStorage else { return }
        let fullText = string
        let fullRange = NSRange(location: 0, length: (fullText as NSString).length)
        let paragraph = baseParagraphStyle
        let regular = baseFont
        let bold = boldFont

        let defaultAttrs: [NSAttributedString.Key: Any] = [
            .font: regular,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        typingAttributes = defaultAttrs

        let analysis = HostsProfilesSupport.analyzeSyntax(in: fullText, highlightInvalid: highlightInvalid)
        managedMarkers = analysis.managedMarkers

        guard fullRange.length > 0 else {
            needsDisplay = true
            return
        }

        let ipColor = NSColor.systemPurple
        let commentColor = NSColor.secondaryLabelColor.withAlphaComponent(0.75)
        let markerColor = NSColor.systemPink.withAlphaComponent(0.85)
        let profileHeaderColor = NSColor.controlAccentColor
        let invalidColor = NSColor.systemOrange

        storage.beginEditing()
        storage.setAttributes(defaultAttrs, range: fullRange)

        for token in analysis.tokens {
            guard NSMaxRange(token.range) <= fullRange.length else { continue }
            switch token.kind {
            case .address:
                storage.addAttributes([
                    .font: bold,
                    .foregroundColor: ipColor,
                ], range: token.range)
            case .hostname:
                storage.addAttributes([
                    .foregroundColor: NSColor.labelColor,
                ], range: token.range)
            case .comment:
                storage.addAttributes([
                    .foregroundColor: commentColor,
                ], range: token.range)
            case .managedStart, .managedEnd:
                storage.addAttributes([
                    .font: regular,
                    .foregroundColor: markerColor,
                ], range: token.range)
            case .profileHeader:
                storage.addAttributes([
                    .font: bold,
                    .foregroundColor: profileHeaderColor,
                ], range: token.range)
            case .invalid:
                storage.addAttributes([
                    .foregroundColor: invalidColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: invalidColor,
                ], range: token.range)
            }
        }
        storage.endEditing()
        needsDisplay = true
    }

    override func drawBackground(in rect: NSRect) {
        let clipped = rect.intersection(bounds)
        guard !clipped.isEmpty else { return }
        super.drawBackground(in: clipped)

        guard let layoutManager, let textContainer else { return }
        let origin = textContainerOrigin
        let nsText = string as NSString

        // 1. Subtle current-line highlight in editable mode.
        if isEditable && selectedRange().length == 0 {
            let loc = min(selectedRange().location, nsText.length)
            var lineRect: NSRect
            if nsText.length == 0 || (loc == nsText.length && nsText.character(at: nsText.length - 1) == 0x0A) {
                lineRect = layoutManager.extraLineFragmentRect
            } else {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: min(loc, max(0, nsText.length - 1)))
                lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
            }
            if lineRect.height > 0 {
                let highlight = NSRect(x: clipped.minX,
                                       y: lineRect.minY + origin.y,
                                       width: clipped.width,
                                       height: lineRect.height)
                if highlight.intersects(clipped) {
                    NSColor.labelColor.withAlphaComponent(0.035).setFill()
                    highlight.fill()
                }
            }
        }

        // 2. Warm tint on lines with validation errors.
        if !errorLines.isEmpty && nsText.length > 0 {
            let errorFill = NSColor.systemOrange.withAlphaComponent(0.09)
            errorFill.setFill()
            var lineNumber = 1
            var location = 0
            while location < nsText.length {
                let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
                if errorLines.contains(lineNumber) {
                    let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
                    if glyphRange.length > 0 {
                        let fragRect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)
                        let band = NSRect(x: clipped.minX,
                                          y: fragRect.minY + origin.y,
                                          width: clipped.width,
                                          height: fragRect.height)
                        if band.intersects(clipped) {
                            band.fill()
                        }
                    }
                }
                location = NSMaxRange(lineRange)
                lineNumber += 1
            }
        }

        // 3. Managed block boundary bands + pill badges (SwitchHosts-inspired).
        if !managedMarkers.isEmpty && nsText.length > 0 {
            let accent = NSColor.systemPink
            let visibleX = visibleRect.minX
            let visibleWidth = visibleRect.width

            for marker in managedMarkers {
                guard NSMaxRange(marker.lineRange) <= nsText.length else { continue }
                let glyphRange = layoutManager.glyphRange(forCharacterRange: marker.lineRange,
                                                          actualCharacterRange: nil)
                guard glyphRange.length > 0 else { continue }
                let frag = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
                let band = NSRect(x: clipped.minX,
                                  y: frag.minY + origin.y - 1,
                                  width: clipped.width,
                                  height: frag.height + 1)
                guard band.intersects(clipped) else { continue }

                accent.withAlphaComponent(0.055).setFill()
                band.fill()

                accent.withAlphaComponent(0.55).setFill()
                NSRect(x: clipped.minX, y: band.minY, width: clipped.width, height: 1).fill()
                accent.withAlphaComponent(0.28).setFill()
                NSRect(x: clipped.minX, y: band.maxY - 1, width: clipped.width, height: 1).fill()

                let badgeText = marker.boundary == .start ? managedStartBadge : managedEndBadge
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: accent.withAlphaComponent(0.95),
                ]
                let textSize = (badgeText as NSString).size(withAttributes: attrs)
                let pillWidth = textSize.width + 14
                let pillHeight = min(frag.height - 2, textSize.height + 4)
                let pillX = visibleX + visibleWidth - pillWidth - 10
                if pillX > visibleX + 80 {
                    let pillRect = NSRect(x: pillX,
                                          y: band.midY - pillHeight / 2,
                                          width: pillWidth,
                                          height: pillHeight)
                    let path = NSBezierPath(roundedRect: pillRect, xRadius: 4, yRadius: 4)
                    accent.withAlphaComponent(0.13).setFill()
                    path.fill()
                    let textPoint = NSPoint(x: pillRect.minX + 7,
                                            y: pillRect.midY - textSize.height / 2)
                    (badgeText as NSString).draw(at: textPoint, withAttributes: attrs)
                }
            }
        }
    }
}

// MARK: - Line number gutter

final class HostsLineNumberRulerView: NSRulerView {
    private weak var textView: HostsSyntaxTextView?

    override var isFlipped: Bool { true }

    init(scrollView: NSScrollView, textView: HostsSyntaxTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 40
        self.clipsToBounds = true
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateThicknessAndRedraw() {
        let lines = lineCount()
        let digits = max(2, String(lines).count)
        let needed = ceil(CGFloat(digits) * 7.6 + 20)
        if abs(ruleThickness - needed) > 0.5 {
            ruleThickness = needed
        }
        needsDisplay = true
    }

    private func lineCount() -> Int {
        guard let text = textView?.string, !text.isEmpty else { return 1 }
        var count = 1
        for byte in text.utf8 where byte == 0x0A {
            count += 1
        }
        return count
    }

    private func currentCaretLine() -> Int? {
        guard let textView, textView.isEditable else { return nil }
        let nsText = textView.string as NSString
        let loc = min(textView.selectedRange().location, nsText.length)
        var line = 1
        var index = 0
        while index < loc {
            if nsText.character(at: index) == 0x0A { line += 1 }
            index += 1
        }
        return line
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        // On macOS 14+, AppKit can pass a dirty rect larger than `bounds` when
        // ancestors do not clip; always clamp to `bounds` so the gutter never
        // paints over neighboring SwiftUI columns or toolbars.
        let clipped = rect.intersection(bounds)
        guard !clipped.isEmpty else { return }

        NSColor.textBackgroundColor.setFill()
        clipped.fill()

        // Subtle separator between gutter and editor text.
        NSColor.separatorColor.withAlphaComponent(0.45).setFill()
        NSRect(x: bounds.maxX - 1, y: clipped.minY, width: 1, height: clipped.height).fill()

        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let scrollView
        else { return }

        let visibleRect = scrollView.contentView.bounds
        let textOrigin = textView.textContainerOrigin
        let nsText = textView.string as NSString
        let activeLine = currentCaretLine()
        let errorLines = textView.errorLines

        let normalFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let activeFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let textLineHeight = layoutManager.defaultLineHeight(for: textView.baseFont)

        func drawNumber(_ number: Int, lineFragmentY: CGFloat) {
            let yInRuler = lineFragmentY + textOrigin.y - visibleRect.origin.y
            guard yInRuler + textLineHeight >= clipped.minY, yInRuler <= clipped.maxY else { return }
            let isError = errorLines.contains(number)
            let isActive = activeLine == number

            let color: NSColor
            if isError {
                color = .systemOrange
            } else if isActive {
                color = .labelColor
            } else {
                color = .tertiaryLabelColor
            }

            if isError {
                let dotSize: CGFloat = 5
                let dotRect = NSRect(x: 5,
                                     y: yInRuler + (textLineHeight - dotSize) / 2,
                                     width: dotSize,
                                     height: dotSize)
                NSColor.systemOrange.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }

            let label = "\(number)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: (isActive || isError) ? activeFont : normalFont,
                .foregroundColor: color,
            ]
            let size = label.size(withAttributes: attrs)
            let drawPoint = NSPoint(
                x: ruleThickness - size.width - 9,
                y: yInRuler + (textLineHeight - size.height) / 2
            )
            label.draw(at: drawPoint, withAttributes: attrs)
        }

        if nsText.length == 0 {
            let extra = layoutManager.extraLineFragmentRect
            drawNumber(1, lineFragmentY: extra.minY)
            return
        }

        let containerRect = NSRect(
            x: 0,
            y: max(0, visibleRect.origin.y - textOrigin.y - 40),
            width: textContainer.size.width,
            height: visibleRect.height + 80
        )
        let glyphRange = layoutManager.glyphRange(forBoundingRect: containerRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        // Count logical lines before the visible range.
        var lineNumber = 1
        var scan = 0
        while scan < charRange.location {
            let r = nsText.lineRange(for: NSRange(location: scan, length: 0))
            if NSMaxRange(r) <= charRange.location {
                lineNumber += 1
                scan = NSMaxRange(r)
            } else {
                break
            }
        }

        var index = scan
        while index < NSMaxRange(charRange) {
            let lineRange = nsText.lineRange(for: NSRange(location: index, length: 0))
            let lineGlyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            if lineGlyphRange.length > 0 {
                let firstFrag = layoutManager.lineFragmentRect(forGlyphAt: lineGlyphRange.location, effectiveRange: nil)
                drawNumber(lineNumber, lineFragmentY: firstFrag.minY)
            }
            index = NSMaxRange(lineRange)
            lineNumber += 1
        }

        // Draw the trailing empty line after a final newline.
        let extraRect = layoutManager.extraLineFragmentRect
        if extraRect.height > 0 && nsText.character(at: nsText.length - 1) == 0x0A {
            drawNumber(lineNumber, lineFragmentY: extraRect.minY)
        }
    }
}
