// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// Putting entries into a root-owned system file is the risky part of hosts
/// profiles, so validation, block composition and backup retention are pure
/// functions and pinned here without touching `/etc/hosts`.
enum HostsProfilesTests {
    private static func profile(_ content: String,
                                enabled: Bool = true,
                                name: String = "Test") -> HostsProfile {
        HostsProfile(name: name, content: content, isEnabled: enabled)
    }

    private static func reasons(_ content: String) -> [HostsValidationIssue.Reason] {
        HostsProfilesSupport.validate(profile(content)).map(\.reason)
    }

    static func run(_ suite: TestSuite) {
        // MARK: Valid input

        let valid = """
        # Local overrides

        127.0.0.1 localhost
        127.0.0.1 api.local app.local # inline comment
        10.0.0.5 gateway.internal.
        """.replacingOccurrences(of: "gateway.internal.", with: "gateway.internal")
        suite.expect(HostsProfilesSupport.validate(profile(valid)).isEmpty,
                     "IPv4 entries, comments, blank lines and inline comments validate")
        suite.expect(HostsProfilesSupport.validate(profile(
            "::1 localhost\nfe80::1%lo0 localhost\n2001:db8::1 service.example")).isEmpty,
                     "IPv6, scoped IPv6 and multiple host names validate")
        suite.expect(HostsProfilesSupport.validate(profile(
            "  127.0.0.1\tspaced.local   ")).isEmpty,
                     "tabs and surrounding whitespace are accepted")
        suite.expect(HostsProfilesSupport.validate(profile("")).isEmpty,
                     "an empty profile is valid, it just contributes nothing")

        // MARK: Invalid addresses and host names

        suite.expect(reasons("999.1.1.1 api") == [.invalidAddress],
                     "an out-of-range IPv4 address is rejected")
        suite.expect(reasons("1.2.3 api") == [.invalidAddress],
                     "an incomplete IPv4 address is rejected")
        suite.expect(reasons("127.0.0.1") == [.missingHostname],
                     "an address with no host name is rejected")
        suite.expect(reasons("127.0.0.1 bad/host") == [.invalidHostname],
                     "a slash in a host name is rejected")
        suite.expect(reasons("127.0.0.1 a..b") == [.invalidHostname],
                     "empty labels are rejected")
        suite.expect(reasons("127.0.0.1 -bad.example") == [.invalidHostname],
                     "a label cannot start with a hyphen")
        suite.expect(reasons("127.0.0.1 bad-.example") == [.invalidHostname],
                     "a label cannot end with a hyphen")
        suite.expect(reasons("127.0.0.1 *.example.com") == [.invalidHostname],
                     "wildcards are rejected")

        for injected in ["evil;rm -rf /", "foo>bar", "$(whoami)", "`id`",
                         "../../etc/passwd", "a|b", "a&b", "a\nb"] {
            let issues = reasons("127.0.0.1 \(injected)")
            suite.expect(!issues.isEmpty, "\(injected.debugDescription) never validates")
        }

        suite.expect(reasons("127.0.0.1 api\u{0007}.local") == [.controlCharacter],
                     "a control character is reported, not pasted through")
        suite.expect(reasons(HostsProfilesSupport.managedBlockStart) == [.reservedMarker],
                     "a pasted managed block marker is refused")
        suite.expect(reasons(HostsProfilesSupport.managedBlockEnd) == [.reservedMarker],
                     "a pasted managed block end marker is refused")
        suite.expect(reasons("127.0.0.1 " + String(repeating: "a", count: 2000)) == [.lineTooLong],
                     "an overlong line is refused")
        suite.expect(reasons(String(repeating: "127.0.0.1 a\n", count: 20_000)).first == .contentTooLarge,
                     "an overlong profile is refused before line parsing")

        // MARK: Direct address and host-name checks

        for address in ["0.0.0.0", "255.255.255.255", "::", "::1", "fd00::1",
                        "2001:db8::1", "fe80::1%en0", "fe80::1%lo0"] {
            suite.expect(HostsProfilesSupport.isValidAddress(address),
                         "\(address) is a valid address")
        }
        for address in ["", "1.2.3", "256.1.1.1", "1.2.3.4.5", "example.com",
                        "fe80::1%", "fe80::1%en 0", "::gg"] {
            suite.expect(!HostsProfilesSupport.isValidAddress(address),
                         "\(address.debugDescription) is not a valid address")
        }
        for host in ["example.com", "api", "a_b", "API.LOCAL", "xn--bcher-kva.example"] {
            suite.expect(HostsProfilesSupport.isValidHostname(host), "\(host) is a valid host name")
        }
        for host in ["", "a..b", "-a", "a-", ".a", "a.", "a b", "a/b", "a:b",
                     "*.example.com", String(repeating: "a", count: 254)] {
            suite.expect(!HostsProfilesSupport.isValidHostname(host),
                         "\(host.debugDescription) is not a valid host name")
        }

        // MARK: Managed block

        let local = profile("127.0.0.1 api.local\n127.0.0.1 app.local", name: "Local")
        let staging = profile("10.0.0.5 api.example.com", name: "Staging")
        let disabled = profile("192.168.1.10 ignored.local", enabled: false, name: "Disabled")
        let block = HostsProfilesSupport.managedBlock(for: [local, staging, disabled])
        suite.expect(block.hasPrefix(HostsProfilesSupport.managedBlockStart + "\n"),
                     "the block opens with the reserved marker")
        suite.expect(block.hasSuffix(HostsProfilesSupport.managedBlockEnd + "\n"),
                     "the block closes with the reserved marker")
        suite.expect(block.contains("# === Local ===\n127.0.0.1 api.local\n127.0.0.1 app.local"),
                     "enabled profiles keep their order and name")
        suite.expect(block.contains("# === Staging ===\n10.0.0.5 api.example.com"),
                     "the second enabled profile follows the first")
        suite.expect(!block.contains("ignored.local"),
                     "a disabled profile is not written")
        suite.expect(HostsProfilesSupport.managedBlock(for: [disabled]).isEmpty,
                     "with nothing enabled there is no block")

        suite.expect(HostsProfilesSupport.effectiveLineCount(of: block) == 3,
                     "only mapping lines count as active, not headers or comments")

        // Applying keeps the rest of the system file byte-identical.
        let system = "127.0.0.1 localhost\n255.255.255.255 broadcasthost\n"
        let applied = HostsProfilesSupport.applying(block: block, to: system)
        suite.expect(applied?.hasPrefix(system) == true,
                     "the system's own lines stay at the top of the file")
        suite.expect(applied?.contains(HostsProfilesSupport.managedBlockStart) == true,
                     "the managed block is appended")
        suite.expect(HostsProfilesSupport.removingManagedBlock(from: applied ?? "") == system,
                     "removing the block returns the original file")

        // Reapplying replaces the old block instead of stacking a second one.
        let replacement = HostsProfilesSupport.managedBlock(for: [staging])
        let reapplied = HostsProfilesSupport.applying(block: replacement, to: applied ?? "")
        suite.expect(reapplied?.components(separatedBy: HostsProfilesSupport.managedBlockStart).count == 2,
                     "a second apply leaves exactly one managed block")
        suite.expect(reapplied?.contains("api.local") == false
                && reapplied?.contains("10.0.0.5 api.example.com") == true,
                     "the new block replaces the old contents")
        suite.expect(reapplied?.contains("127.0.0.1 localhost") == true,
                     "reapplying still keeps the system's own lines")

        // Clearing: an empty block removes the managed section only.
        let cleared = HostsProfilesSupport.applying(block: "", to: reapplied ?? "")
        suite.expect(cleared == system,
                     "clearing the block restores the file without touching other lines")

        // Unbalanced or stray markers refuse to proceed.
        let unbalanced = "127.0.0.1 localhost\n\(HostsProfilesSupport.managedBlockStart)\n1.1.1.1 a\n"
        suite.expect(HostsProfilesSupport.removingManagedBlock(from: unbalanced) == nil,
                     "an unterminated managed block is refused")
        suite.expect(HostsProfilesSupport.applying(block: block, to: unbalanced) == nil,
                     "no write is offered over an unterminated block")
        let stray = "127.0.0.1 localhost\n\(HostsProfilesSupport.managedBlockEnd)\n"
        suite.expect(HostsProfilesSupport.removingManagedBlock(from: stray) == nil,
                     "a stray end marker is refused")

        // CRLF input is normalized before it reaches the block.
        let crlf = HostsProfilesSupport.managedBlock(for: [profile("1.1.1.1 a\r\n2.2.2.2 b\r\n")])
        suite.expect(!crlf.contains("\r"), "CRLF content is normalized to LF")

        // Derived state.
        suite.expect(HostsProfilesSupport.isApplied(currentHosts: applied ?? "",
                                                    profiles: [local, staging, disabled]),
                     "the file matches the enabled profiles after applying")
        suite.expect(!HostsProfilesSupport.isApplied(currentHosts: applied ?? "",
                                                     profiles: [staging]),
                     "changing the enabled set makes the state not applied")
        suite.expect(HostsProfilesSupport.managedBlock(in: applied ?? "") == block,
                     "the block can be read back from the file")

        // Signature: stable and sensitive to content.
        suite.expect(HostsProfilesSupport.signature(block) == HostsProfilesSupport.signature(block),
                     "the same block has the same signature")
        suite.expect(HostsProfilesSupport.signature(block) != HostsProfilesSupport.signature(replacement),
                     "a different block has a different signature")

        // MARK: Backup naming and retention

        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let first = HostsProfilesSupport.backupFileName(at: base, reason: "apply")
        let second = HostsProfilesSupport.backupFileName(
            at: base.addingTimeInterval(1.5), reason: "restore")
        suite.expect(first < second, "backup names sort by time")
        suite.expect(first.hasPrefix("hosts-") && first.hasSuffix("-apply.bak"),
                     "an apply backup is named for what it preceded")
        suite.expect(second.hasSuffix("-restore.bak"),
                     "a restore backup is named for what it preceded")

        let names = (0..<14).map { "hosts-20260101-0000\(String(format: "%02d", $0))-000-x.bak" }
        let deleted = HostsProfilesSupport.backupsToDelete(names, keeping: 10)
        suite.expect(deleted == Array(names.prefix(4)),
                     "retention removes the four oldest and keeps the newest ten")
        suite.expect(HostsProfilesSupport.backupsToDelete(names, keeping: 20).isEmpty,
                     "retention does nothing while the count fits")

        // MARK: Stored format

        let stored = [local, disabled]
        let encoded = HostsProfilesSupport.encodeProfiles(stored) ?? ""
        suite.expect(HostsProfilesSupport.decodeProfiles(encoded) == stored,
                     "profiles round-trip through the stored JSON")
        suite.expect(HostsProfilesSupport.decodeProfiles(nil).isEmpty
                && HostsProfilesSupport.decodeProfiles("not json").isEmpty,
                     "missing or corrupt stored data reads as an empty list")

        // MARK: Editor syntax analysis, stats and comment toggling

        let sampleHosts = """
        # System header
        127.0.0.1 localhost
        fe80::1%lo0 scoped.local # inline
        \(HostsProfilesSupport.managedBlockStart)
        # === Local ===
        10.0.0.2 api.local
        \(HostsProfilesSupport.managedBlockEnd)
        """
        let analysis = HostsProfilesSupport.analyzeSyntax(in: sampleHosts, highlightInvalid: true)
        let nsSample = sampleHosts as NSString
        let kindsAndTexts = analysis.tokens.map { ($0.kind, nsSample.substring(with: $0.range)) }
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .comment && $0.1 == "# System header" }),
                     "full-line comments tokenize as comments")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .address && $0.1 == "127.0.0.1" }),
                     "IPv4 addresses tokenize as addresses")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .hostname && $0.1 == "localhost" }),
                     "host names tokenize as hostnames")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .address && $0.1 == "fe80::1%lo0" }),
                     "scoped IPv6 addresses tokenize as addresses")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .comment && $0.1 == "# inline" }),
                     "inline comments tokenize as comments")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .managedStart }),
                     "managed block start marker is detected")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .managedEnd }),
                     "managed block end marker is detected")
        suite.expect(kindsAndTexts.contains(where: { $0.0 == .profileHeader && $0.1 == "# === Local ===" }),
                     "profile section headers tokenize distinctly")
        suite.expect(analysis.managedMarkers.map(\.boundary) == [.start, .end],
                     "managed boundary lines record start and end markers in order")

        let invalidSyntax = HostsProfilesSupport.analyzeSyntax(in: "999.1.1.1 bad/host\n", highlightInvalid: true)
        suite.expect(invalidSyntax.tokens.filter { $0.kind == .invalid }.count == 2,
                     "invalid addresses and invalid host names highlight as invalid in edit mode")
        let readOnlySyntax = HostsProfilesSupport.analyzeSyntax(in: "999.1.1.1 bad/host\n", highlightInvalid: false)
        suite.expect(readOnlySyntax.tokens.filter { $0.kind == .invalid }.isEmpty,
                     "read-only mode does not underline invalid tokens")

        let switchHostsSample = "# --- SWITCHHOSTS_CONTENT_START ---\n127.0.0.1 demo.local\n# --- SWITCHHOSTS_CONTENT_END ---\n"
        let switchAnalysis = HostsProfilesSupport.analyzeSyntax(in: switchHostsSample, highlightInvalid: false)
        suite.expect(switchAnalysis.managedMarkers.map(\.boundary) == [.start, .end],
                     "SwitchHosts managed markers are also recognized in system hosts view")

        let stats = HostsProfilesSupport.documentStats(for: sampleHosts)
        suite.expect(stats.lineCount == 7 && stats.entryCount == 3 && stats.byteCount == sampleHosts.utf8.count,
                     "document stats count lines, active mapping entries and UTF-8 bytes")
        suite.expect(HostsProfilesSupport.documentStats(for: "").lineCount == 1,
                     "an empty document still reports line 1")
        suite.expect(HostsProfilesSupport.formattedByteCount(852) == "852 B",
                     "small byte counts format as bytes")
        suite.expect(HostsProfilesSupport.formattedByteCount(2048) == "2.0 KB",
                     "kilobyte counts format cleanly")

        // Comment toggling
        let singleComment = HostsProfilesSupport.togglingComments(
            in: "127.0.0.1 api.local\n",
            selection: NSRange(location: 4, length: 0))
        suite.expect(singleComment?.replacement == "# 127.0.0.1 api.local\n"
                && singleComment?.selection == NSRange(location: 6, length: 0),
                     "toggling comment prefixes an active line and shifts the caret")

        let singleUncomment = HostsProfilesSupport.togglingComments(
            in: "  # 127.0.0.1 api.local\n",
            selection: NSRange(location: 6, length: 0))
        suite.expect(singleUncomment?.replacement == "  127.0.0.1 api.local\n"
                && singleUncomment?.selection == NSRange(location: 4, length: 0),
                     "toggling comment removes '# ' while keeping indentation")

        let mixedBlock = "# 127.0.0.1 a.local\n127.0.0.1 b.local\n"
        let commentMixed = HostsProfilesSupport.togglingComments(
            in: mixedBlock,
            selection: NSRange(location: 0, length: (mixedBlock as NSString).length))
        suite.expect(commentMixed?.replacement == "# # 127.0.0.1 a.local\n# 127.0.0.1 b.local\n",
                     "a mixed selection comments every non-empty line")

        let allCommented = "# 127.0.0.1 a.local\n\n#127.0.0.1 b.local\n"
        let uncommentAll = HostsProfilesSupport.togglingComments(
            in: allCommented,
            selection: NSRange(location: 0, length: (allCommented as NSString).length))
        suite.expect(uncommentAll?.replacement == "127.0.0.1 a.local\n\n127.0.0.1 b.local\n",
                     "when all non-empty lines are commented, toggling uncomments both '# ' and '#' and keeps blank lines")

        // MARK: Copy

        var fields = 0
        for language in AppLanguage.allCases {
            let strings = FeatureStrings.hostsProfiles(language)
            let values = Mirror(reflecting: strings).children.compactMap { $0.value as? String }
            fields = values.count
            suite.expect(values.allSatisfy { !$0.isEmpty },
                         "every hosts profile string is filled in \(language.rawValue)")
            suite.expect(values.allSatisfy { !$0.contains("\u{2014}") },
                         "no em-dash in visible hosts profile copy (\(language.rawValue))")
            suite.expect(strings.adminPrompt.contains("%") == false,
                         "the administrator prompt has no unbound format placeholders (\(language.rawValue))")
        }
        suite.expect(fields >= 40, "the strings set is complete, got \(fields) fields")
        suite.expect(FeatureStrings.hostsProfiles(.zhHans).title != FeatureStrings.hostsProfiles(.enUS).title,
                     "the Chinese title is translated")

        // MARK: Defaults

        suite.expect(Defaults.registeredDefaults[DefaultsKey.panelUtilityHostsProfiles] as? Bool == true,
                     "the hosts row ships visible like its siblings")
        suite.expect(Defaults.registeredDefaults[DefaultsKey.hostsProfilesData] as? String == "",
                     "an empty profile list is the registered default")
        suite.expect(!SettingsBackupSupport.exportKeys().isDisjoint(with: [DefaultsKey.hostsProfilesData]),
                     "profiles travel in settings backups")

        // MARK: Editor viewport width and horizontal scrollbar

        let shortHosts = (1...40).map { "127.0.0.1 service\($0).mac.local" }.joined(separator: "\n")
        let longHosts = shortHosts + "\n127.0.0.1 " + String(repeating: "very-long-hostname.", count: 10) + "local\n"

        for style in [NSScroller.Style.overlay, .legacy] {
            let styleName = style == .legacy ? "legacy" : "overlay"

            // Wrapped mode: no horizontal scroller and text view width matches ruler-inset viewport.
            let wrapped = HostsCodeEditor.makeConfiguredViews(
                frame: NSRect(x: 0, y: 0, width: 900, height: 400),
                text: longHosts,
                isReadOnly: true,
                wrapsLines: true
            )
            wrapped.scroll.scrollerStyle = style
            wrapped.scroll.layoutSubtreeIfNeeded()
            wrapped.scroll.layoutSubtreeIfNeeded()
            let wrappedViewport = wrapped.scroll.visibleViewportSize
            suite.expect(!wrapped.scroll.hasHorizontalScroller,
                         "wrapped editor disables the horizontal scroller (\(styleName))")
            suite.expect(wrappedViewport.width < wrapped.scroll.contentSize.width,
                         "visible viewport excludes the vertical line-number ruler (\(styleName))")
            suite.expect(abs(wrapped.textView.frame.size.width - wrappedViewport.width) <= 0.5,
                         "wrapped text view matches visible viewport width rather than full contentSize (\(styleName))")

            // Unwrapped mode with short lines: never overflows by the ruler width or shows a horizontal scrollbar.
            let unwrappedShort = HostsCodeEditor.makeConfiguredViews(
                frame: NSRect(x: 0, y: 0, width: 900, height: 400),
                text: shortHosts,
                isReadOnly: true,
                wrapsLines: false
            )
            unwrappedShort.scroll.scrollerStyle = style
            unwrappedShort.scroll.layoutSubtreeIfNeeded()
            unwrappedShort.scroll.layoutSubtreeIfNeeded()
            let shortViewport = unwrappedShort.scroll.visibleViewportSize
            suite.expect(abs(unwrappedShort.textView.frame.size.width - shortViewport.width) <= 0.5,
                         "unwrapped short document fits visible viewport without ruler overhang (\(styleName))")
            suite.expect(unwrappedShort.scroll.horizontalScroller?.isHidden == true,
                         "unwrapped short document keeps the horizontal scrollbar hidden (\(styleName))")

            // Shrinking the window with short lines shrinks the text view back to the narrower viewport.
            unwrappedShort.scroll.frame = NSRect(x: 0, y: 0, width: 680, height: 400)
            unwrappedShort.scroll.layoutSubtreeIfNeeded()
            unwrappedShort.scroll.layoutSubtreeIfNeeded()
            let narrowerViewport = unwrappedShort.scroll.visibleViewportSize
            suite.expect(abs(unwrappedShort.textView.frame.size.width - narrowerViewport.width) <= 0.5
                    && unwrappedShort.scroll.horizontalScroller?.isHidden == true,
                         "shrinking the editor keeps short unwrapped text free of a horizontal scrollbar (\(styleName))")

            // Control: unwrapped mode with a genuinely long line widens and shows the horizontal scrollbar.
            let unwrappedLong = HostsCodeEditor.makeConfiguredViews(
                frame: NSRect(x: 0, y: 0, width: 900, height: 400),
                text: longHosts,
                isReadOnly: false,
                wrapsLines: false
            )
            unwrappedLong.scroll.scrollerStyle = style
            unwrappedLong.scroll.layoutSubtreeIfNeeded()
            unwrappedLong.scroll.layoutSubtreeIfNeeded()
            suite.expect(unwrappedLong.textView.frame.size.width > unwrappedLong.scroll.visibleViewportSize.width + 10
                    && unwrappedLong.scroll.horizontalScroller?.isHidden == false,
                         "unwrapped long line still widens and enables horizontal scrolling (\(styleName))")

            // Toggling wrapping back on removes horizontal overflow and disables the horizontal scroller.
            HostsCodeEditor.applyWrapping(true, scrollView: unwrappedLong.scroll, textView: unwrappedLong.textView)
            unwrappedLong.scroll.layoutSubtreeIfNeeded()
            unwrappedLong.scroll.layoutSubtreeIfNeeded()
            suite.expect(!unwrappedLong.scroll.hasHorizontalScroller
                    && abs(unwrappedLong.textView.frame.size.width - unwrappedLong.scroll.visibleViewportSize.width) <= 0.5,
                         "toggling wrap on snaps text view width back to visible viewport (\(styleName))")
        }
    }
}
