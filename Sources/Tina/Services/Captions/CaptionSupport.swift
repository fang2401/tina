// SPDX-License-Identifier: MIT
// Copyright (C) 2026 Vorssaint

import Darwin
import Foundation

/// One finalized line of a caption session, timed on the session's own clock.
/// A session starts at zero when listening starts, so a recording made hours
/// after the session began still exports a subtitle that starts at 00:00.
struct CaptionSegment: Codable, Equatable, Identifiable {
    var id: UUID
    var start: TimeInterval
    var end: TimeInterval
    var text: String
    var speaker: String?
    var source: String?
    var translations: [String: String]?

    init(id: UUID = UUID(), start: TimeInterval, end: TimeInterval, text: String) {
        let safeStart = CaptionSupport.isValidTime(start) ? start : 0
        let safeEnd = CaptionSupport.isValidTime(end) ? max(safeStart, end) : safeStart
        self.id = id
        self.start = safeStart
        self.end = safeEnd
        self.text = CaptionSupport.normalizedText(text)
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let start = try values.decode(TimeInterval.self, forKey: .start)
        let end = try values.decode(TimeInterval.self, forKey: .end)
        guard CaptionSupport.isValidTime(start), CaptionSupport.isValidTime(end), start <= end else {
            throw InvalidTiming()
        }
        id = try values.decode(UUID.self, forKey: .id)
        self.start = start
        self.end = end
        text = try values.decode(String.self, forKey: .text)
        speaker = try values.decodeIfPresent(String.self, forKey: .speaker)
        source = try values.decodeIfPresent(String.self, forKey: .source)
        translations = try values.decodeIfPresent([String: String].self, forKey: .translations)
    }

    struct InvalidTiming: Error {}

    var isEmpty: Bool { text.isEmpty }
}

/// Everything one listening run produced. It is written as JSON beside the
/// other sessions; nothing in it leaves the Mac.
struct CaptionSession: Codable, Equatable, Identifiable {
    var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var localeIdentifier: String
    var segments: [CaptionSegment]

    init(id: UUID = UUID(), startedAt: Date = Date(), endedAt: Date? = nil,
         localeIdentifier: String, segments: [CaptionSegment] = []) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.localeIdentifier = localeIdentifier
        self.segments = segments
    }

    /// The length of the spoken part, which is what the session row shows.
    /// A session stopped before its first final line has no duration yet.
    var duration: TimeInterval {
        let lastEnd = segments.map(\.end).max() ?? 0
        if lastEnd > 0 { return lastEnd }
        return max(0, endedAt?.timeIntervalSince(startedAt) ?? 0)
    }

    var spokenText: String {
        segments.map(\.text).filter { !$0.isEmpty }.joined(separator: " ")
    }

    var hasContent: Bool { segments.contains { !$0.isEmpty } }

    func mergingReviewTranslations(from snapshot: CaptionSession) -> CaptionSession {
        var result = self
        // Backfill may have finished while the review was frozen. Only carry
        // over missing translations of cues whose original text still matches.
        let cues = Dictionary(snapshot.segments.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (index, cue) in segments.enumerated() {
            guard let earlier = cues[cue.id], earlier.text == cue.text,
                  let translations = earlier.translations else { continue }
            result.segments[index].translations = translations.merging(cue.translations ?? [:]) { _, latest in latest }
        }
        return result
    }
}

enum CaptionExportFormat: String, CaseIterable, Identifiable, Codable {
    case srt
    case markdown
    case plainText

    var id: String { rawValue }

    var fileExtension: String {
        switch self {
        case .srt: return "srt"
        case .markdown: return "md"
        case .plainText: return "txt"
        }
    }
}

/// The text decisions the caption feature makes, kept apart from Speech and
/// AppKit so they can be checked without a microphone or a window.
enum CaptionSupport {
    /// The most a single recognition request is left running. The system
    /// engine ends long requests on its own; rotating before that gives a
    /// clean final line instead of a mid-word cutoff.
    static let recognitionRequestSeconds: TimeInterval = 50

    /// Voice activity that keeps a line on screen before it fades.
    static let silenceFadeSeconds: TimeInterval = 6

    static let fontSizeRange = 12.0...36.0
    static let maxLinesRange = 1...4

    static func sanitizedFontSize(_ value: Double) -> Double {
        guard value.isFinite else { return 20 }
        return min(fontSizeRange.upperBound, max(fontSizeRange.lowerBound, value.rounded()))
    }

    static func sanitizedMaxLines(_ value: Int) -> Int {
        min(maxLinesRange.upperBound, max(maxLinesRange.lowerBound, value))
    }

    static func normalizedText(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Speech's own comparison key: case and punctuation do not make a line
    /// new, but extra words do.
    static func speechKey(_ text: String) -> String {
        normalizedText(text).lowercased().filter {
            $0.isLetter || $0.isNumber || $0 == " "
        }
    }

    /// Only overlapping copies can correct an earlier line. Identical words
    /// spoken later (including at the previous line's end) are new content.
    /// A continuation also needs a whole-word boundary; a character prefix
    /// alone is ambiguous, especially for text without spaces.
    static func appending(_ incoming: [CaptionSegment], to existing: [CaptionSegment]) -> [CaptionSegment] {
        var result = existing
        for segment in incoming where !segment.isEmpty {
            guard let last = result.last, segment.start >= last.start,
                  segment.start < last.end, segment.end > last.start else {
                result.append(segment)
                continue
            }
            let oldKey = speechKey(last.text)
            let newKey = speechKey(segment.text)
            if !oldKey.isEmpty, oldKey == newKey {
                result[result.count - 1].text = segment.text
                result[result.count - 1].end = max(last.end, segment.end)
                continue
            }
            if !oldKey.isEmpty, newKey.hasPrefix(oldKey + " ") {
                result[result.count - 1].text = segment.text
                result[result.count - 1].end = max(last.end, segment.end)
                continue
            }
            result.append(segment)
        }
        return result
    }

    static func isValidTime(_ seconds: TimeInterval) -> Bool {
        seconds >= 0 && Int64(exactly: seconds.rounded(.down)) != nil
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int64(isValidTime(seconds) ? seconds.rounded(.down) : 0)
        return String(format: "%02lld:%02lld:%02lld", total / 3600, (total % 3600) / 60, total % 60)
    }

    /// SRT's comma before the milliseconds is the format, not a locale choice.
    static func srtTimestamp(_ seconds: TimeInterval) -> String {
        let clamped = isValidTime(seconds) ? seconds : 0
        let milliseconds = Int((clamped - clamped.rounded(.down)) * 1000)
        let total = Int64(clamped.rounded(.down))
        return String(format: "%02lld:%02lld:%02lld,%03d",
                      total / 3600, (total % 3600) / 60, total % 60,
                      min(999, max(0, milliseconds)))
    }

    static func srt(_ session: CaptionSession) -> String {
        var lines: [String] = []
        var index = 1
        for segment in session.segments where !segment.isEmpty {
            let start = srtTimestamp(segment.start)
            let end = srtTimestamp(max(segment.start + 0.001, segment.end))
            lines.append("\(index)")
            lines.append("\(start) --> \(end)")
            lines.append(segment.text)
            lines.append("")
            index += 1
        }
        guard !lines.isEmpty else { return "" }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Render an export copy only. The saved transcript and cue times stay intact.
    static func reviewExport(_ session: CaptionSession, mode: CaptionTranslationMode,
                             target: String, speakers: Bool, missingMark: String?) -> CaptionSession? {
        var copy = session
        for i in session.segments.indices {
            let segment = session.segments[i]
            guard !segment.isEmpty else { continue }
            var text = segment.text
            if mode != .original {
                let translation = normalizedText(segment.translations?[target] ?? "")
                if translation.isEmpty {
                    guard let missingMark else { return nil }
                    text = "[\(missingMark)] " + text
                } else if translation != text {
                    text = mode.rows(original: text, translation: translation).joined(separator: "\n")
                }
            }
            if speakers, let name = segment.speaker, !normalizedText(name).isEmpty {
                text = "[\(normalizedText(name))] " + text
            }
            copy.segments[i].text = text
        }
        return copy
    }

    static func markdown(_ session: CaptionSession, locale: Locale = .current,
                         timeZone: TimeZone = .current) -> String {
        var lines: [String] = []
        let startFormatter = DateFormatter()
        startFormatter.locale = locale
        startFormatter.timeZone = timeZone
        startFormatter.dateFormat = "yyyy-MM-dd HH:mm"
        lines.append("# \(CaptionSupport.sessionTitle(session, locale: locale, timeZone: timeZone))")
        lines.append("")
        lines.append("- \(CaptionSupport.clock(session.duration))")
        lines.append("")
        for segment in session.segments where !segment.isEmpty {
            lines.append("- **[\(clock(segment.start))]** \(segment.text)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func plainText(_ session: CaptionSession) -> String {
        let lines = session.segments.filter { !$0.isEmpty }.map(\.text)
        guard !lines.isEmpty else { return "" }
        return lines.joined(separator: "\n") + "\n"
    }

    static func export(_ session: CaptionSession, as format: CaptionExportFormat,
                       locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        switch format {
        case .srt: return srt(session)
        case .markdown: return markdown(session, locale: locale, timeZone: timeZone)
        case .plainText: return plainText(session)
        }
    }

    /// "Live Captions 2026-11-22 14.32.05". Colons are legal on APFS but
    /// Finder shows them as slashes, so the name uses dots for the clock.
    static func exportBaseName(_ session: CaptionSession, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return "Live Captions \(formatter.string(from: session.startedAt))"
    }

    static func sessionTitle(_ session: CaptionSession, locale: Locale = .current,
                             timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: session.startedAt)
    }

    /// Speech segments measured from the start of one recognition request,
    /// moved onto the session's clock. A result without segment timing still
    /// gets one line covering the time since the previous line ended.
    static func segments(from pieces: [CaptionSpeechSegment],
                         base: TimeInterval,
                         measuredFrom lastEnd: TimeInterval) -> [CaptionSegment] {
        var result: [CaptionSegment] = []
        for piece in pieces {
            let text = normalizedText(piece.text)
            guard !text.isEmpty else { continue }
            let start = base + max(0, piece.timestamp)
            let end = start + max(0.05, piece.duration)
            result.append(CaptionSegment(start: start, end: end, text: text))
        }
        if result.isEmpty { return [] }
        // A first segment that starts before the previous one ended would
        // only happen after a rotation; keep the timeline readable.
        if let first = result.first, first.start < lastEnd {
            let shift = lastEnd - first.start
            result = result.map {
                CaptionSegment(id: $0.id, start: $0.start + shift, end: $0.end + shift, text: $0.text)
            }
        }
        return result
    }

    /// One line for a result the engine returned without usable timing, such
    /// as its final flush when a request is closed.
    static func fallbackSegment(text: String, start: TimeInterval, end: TimeInterval) -> CaptionSegment? {
        let normalized = normalizedText(text)
        guard !normalized.isEmpty else { return nil }
        let safeEnd = end > start ? end : start + 0.5
        return CaptionSegment(start: start, end: safeEnd, text: normalized)
    }

    static func shouldRotate(requestStartedAt: Date, now: Date = Date(),
                             limit: TimeInterval = recognitionRequestSeconds) -> Bool {
        now.timeIntervalSince(requestStartedAt) >= limit
    }
}

/// A piece of Speech's own result, reduced to what the caption timeline needs.
struct CaptionSpeechSegment: Equatable {
    let timestamp: TimeInterval
    let duration: TimeInterval
    let text: String
}

/// Duplicate callbacks belong to one recognition request, not the whole
/// listening session. Compare original word timestamps before timeline repair
/// can move a repeated callback forward and make it look like new speech.
struct CaptionFinalDeduplicator {
    private var lastText: String?
    private var committedPieces: [CaptionSpeechSegment] = []

    /// nil means duplicate; an empty array means an accepted untimed result.
    /// Cumulative results can repeat earlier words before adding new ones.
    mutating func newFinalPieces(text: String, pieces: [CaptionSpeechSegment]) -> [CaptionSpeechSegment]? {
        guard !CaptionSupport.normalizedText(text).isEmpty else { return nil }
        let key = CaptionSupport.speechKey(text)
        if pieces.isEmpty {
            guard key != lastText else { return nil }
            lastText = key
            return []
        }
        let newPieces = pieces.filter { piece in
            !committedPieces.contains {
                $0.timestamp == piece.timestamp
                    && CaptionSupport.speechKey($0.text) == CaptionSupport.speechKey(piece.text)
            }
        }
        guard !newPieces.isEmpty else { return nil }
        committedPieces.append(contentsOf: newPieces)
        lastText = key
        return newPieces
    }

    /// A partial has no reliable timing. Within this request, do not flush
    /// the final text a second time; a fresh request gets a fresh filter.
    mutating func acceptPartial(text: String) -> Bool {
        guard !CaptionSupport.normalizedText(text).isEmpty else { return false }
        let key = CaptionSupport.speechKey(text)
        guard key != lastText else { return false }
        lastText = key
        return true
    }
}

/// Keeps the selected session available if its history folder rejects exports.
struct CaptionExportRequest {
    enum Destination { case saveFolder, defaultFolder }

    let session: CaptionSession
    let format: CaptionExportFormat
    let saveStore: CaptionSessionStore
    let defaultStore: CaptionSessionStore

    var canRetryInDefaultFolder: Bool {
        saveStore.directory.resolvingSymlinksInPath().standardizedFileURL
            != defaultStore.directory.resolvingSymlinksInPath().standardizedFileURL
    }

    func publish(to destination: Destination) throws -> URL? {
        let store = destination == .saveFolder ? saveStore : defaultStore
        return try store.export(session, as: format)
    }
}

/// Reads and writes sessions in one folder. The default folder is inside the
/// app's Application Support directory; a chosen folder is read and written
/// through the bookmark its chooser stored.
struct CaptionSessionStore {
    let directory: URL
    private let fileManager: FileManager
    private let fileIOHook: CaptionSessionFileIO.RenameHook?
    private struct SessionIdentity: Decodable {
        let id: UUID
        let startedAt: Date
    }

    init(
        directory: URL = CaptionSessionStore.defaultDirectory,
        fileManager: FileManager = .default,
        fileIOHook: CaptionSessionFileIO.RenameHook? = nil
    ) {
        self.directory = directory
        self.fileManager = fileManager
        self.fileIOHook = fileIOHook
    }

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tina", isDirectory: true)
            .appendingPathComponent("Captions", isDirectory: true)
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Writes the session, or nothing when it holds no finalized line. An
    /// interrupted or permission-less run must never leave an empty file
    /// that looks like a session.
    @discardableResult
    func save(_ session: CaptionSession, replacing original: CaptionSession? = nil) throws -> URL? {
        guard session.hasContent else { return nil }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let io = try CaptionSessionFileIO(directory: directory, hook: fileIOHook)
        _ = try io.lockNamespace(create: true)
        let existing = try ownedFiles(io).first {
            $0.session.id == session.id && matchesManagedName($0.name, session: session)
        }
        let name = existing?.name ?? fileName(for: session)
        if let original, existing?.session != original {
            throw CocoaError(.fileWriteFileExists)
        }
        // Encoding failure must not change either the public or recovery copy.
        let data = try Self.encoder().encode(session)
        var entry: CaptionSessionFileIO.Entry?
        if let transaction = existing?.recoveryTransaction {
            var selected: CaptionSessionFileIO.Recovery?
            try forEachRecovery(io) { recovery in
                if recovery.transactionName == transaction { selected = recovery }
            }
            guard let selected else { throw CocoaError(.fileReadNoSuchFile) }
            // The selected recovery is freshly validated and held, not an old
            // listing's inode identity used after its descriptor was closed.
            try io.restore(selected)
            entry = selected.entry
        } else if existing != nil {
            let current = try io.openEntry(name)
            guard let owned = ownedSession(name: name, data: current.data), owned.id == session.id,
                matchesManagedName(name, session: session)
            else { throw CocoaError(.fileWriteFileExists) }
            entry = current
            // A public checkpoint is authoritative independently of its text,
            // date or segment count. Retire its verified predecessors while it
            // is still public, before capture can hide that publication order.
            // A held FD does not promise recovery from an external actor
            // independently destroying this public checkpoint.
            try forEachRecovery(io, strict: true) { recovery in
                if recovery.sessionID == session.id && recovery.originalName == name {
                    try io.retire(recovery)
                }
            }
        }
        try io.publish(data, name: name, sessionID: session.id, replacing: entry)
        // Successful publication also supersedes remaining checkpoints for
        // this exact name. Other legacy names remain, just like public copies.
        try forEachRecovery(io) { recovery in
            if recovery.sessionID == session.id && recovery.originalName == name {
                try io.retire(recovery)
            }
        }
        return try io.url(for: name, preferredDirectory: directory)
    }

    func loadAll(limit: Int? = nil, onInvalidTiming: () -> Void = {}) -> [CaptionSession] {
        guard let io = try? CaptionSessionFileIO(directory: directory, hook: fileIOHook) else { return [] }
        let includeRecovery = (try? io.lockNamespace(create: false)) == true
        var seen = Set<UUID>()
        let sessions = ((try? ownedFiles(io, strictRecovery: false, includeRecovery: includeRecovery,
                                         onInvalidTiming: onInvalidTiming)) ?? [])
            .map(\.session)
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.startedAt > $1.startedAt }
        guard let limit else { return sessions }
        return Array(sessions.prefix(max(0, limit)))
    }

    func delete(_ session: CaptionSession) throws {
        try removeSessions(id: session.id)
    }

    func deleteAll() throws {
        try removeSessions(id: nil)
    }

    private func removeSessions(id: UUID?) throws {
        let io: CaptionSessionFileIO
        do {
            io = try CaptionSessionFileIO(directory: directory, hook: fileIOHook)
        } catch let failure as CaptionSessionFileIO.Failure where failure.code == ENOENT {
            return
        }
        _ = try io.lockNamespace(create: true)
        // An unreadable predecessor must not be left to reappear after we
        // delete the newer public snapshot. Delete quarantines are cleanup-only.
        try forEachRecovery(io, forCleanup: true, strict: true) { recovery in
            if id == nil || recovery.sessionID == id { try io.retire(recovery) }
        }
        // Decode and mutate one held candidate at a time. A previous listing is
        // not authority to delete a replacement at the same public basename.
        for name in try io.names() where couldMatchManagedName(name, id: id) {
            guard let entry = try io.candidateEntry(name, strict: true),
                let session = ownedSession(name: name, data: entry.data),
                id == nil || session.id == id
            else { continue }
            try io.remove(name, sessionID: session.id, entry: entry)
        }
    }

    /// A managed name and decoded ownership must describe the same held file.
    private func ownedSession(name: String, data: Data, onInvalidTiming: () -> Void = {}) -> CaptionSession? {
        guard couldMatchManagedName(name, id: nil) else { return nil }
        do {
            let session = try Self.decoder().decode(CaptionSession.self, from: data)
            return session.hasContent && matchesManagedName(name, session: session) ? session : nil
        } catch is CaptionSegment.InvalidTiming {
            if let identity = try? Self.decoder().decode(SessionIdentity.self, from: data),
               matchesManagedName(name, id: identity.id, startedAt: identity.startedAt) {
                onInvalidTiming()
            }
            return nil
        } catch {
            return nil
        }
    }

    private func forEachRecovery(
        _ io: CaptionSessionFileIO, forCleanup: Bool = false, strict: Bool = false,
        body: (CaptionSessionFileIO.Recovery) throws -> Void
    ) throws {
        try io.forEachRecovery(
            forCleanup: forCleanup, strict: strict,
            validate: { name, data in ownedSession(name: name, data: data)?.id }, body: body)
    }

    /// Screen impossible names before a read failure can block removal. A
    /// legacy short ID is only a candidate; decoded ownership still uses the full ID.
    private func couldMatchManagedName(_ name: String, id: UUID?) -> Bool {
        guard name.hasPrefix("caption-"), name.hasSuffix(".json") else { return false }
        let token = name.dropFirst("caption-".count).dropLast(".json".count)
        if let namedID = UUID(uuidString: String(token)), namedID.uuidString == token {
            return id == nil || namedID == id
        }
        guard name.range(of: Self.legacyNamePattern, options: .regularExpression) != nil else { return false }
        return id.map { name.hasSuffix("-\($0.uuidString.prefix(8)).json") } ?? true
    }

    private static let legacyNamePattern = #"^caption-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}-[0-9A-F]{8}\.json$"#

    private func matchesManagedName(_ name: String, session: CaptionSession) -> Bool {
        matchesManagedName(name, id: session.id, startedAt: session.startedAt)
    }

    private func matchesManagedName(_ name: String, id: UUID, startedAt: Date) -> Bool {
        if name == "caption-\(id.uuidString).json" { return true }
        // Historical names used local wall time and the first eight UUID digits.
        // Parse strictly, then check that startedAt could produce that wall time
        // in a supported fixed-offset timezone, independently of the current zone.
        guard
            name.range(of: Self.legacyNamePattern, options: .regularExpression) != nil,
            name.hasSuffix("-\(id.uuidString.prefix(8)).json")
        else { return false }
        let stamp = String(name.dropFirst("caption-".count).prefix(17))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        formatter.isLenient = false
        guard let wallTime = formatter.date(from: stamp), formatter.string(from: wallTime) == stamp else {
            return false
        }
        let offset = wallTime.timeIntervalSince1970 - floor(startedAt.timeIntervalSince1970)
        guard offset.isFinite, abs(offset) <= 18 * 3600,
            let zone = TimeZone(secondsFromGMT: Int(offset))
        else { return false }
        formatter.timeZone = zone
        return formatter.string(from: startedAt) == stamp
    }

    private struct OwnedFile {
        let name: String
        let session: CaptionSession
        let recoveryTransaction: String?
    }

    private func ownedFiles(
        _ io: CaptionSessionFileIO, strictRecovery: Bool = true,
        includeRecovery: Bool = true, onInvalidTiming: () -> Void = {}
    ) throws -> [OwnedFile] {
        var publicFiles: [OwnedFile] = []
        for name in try io.names() where name.hasPrefix("caption-") && name.hasSuffix(".json") {
            guard let entry = try? io.openEntry(name),
                let session = ownedSession(name: name, data: entry.data, onInvalidTiming: onInvalidTiming)
            else { continue }
            publicFiles.append(OwnedFile(name: name, session: session, recoveryTransaction: nil))
        }
        // An actually published checkpoint wins over its prior capture even if
        // timestamps/counts tie or the newer transcript is shorter.
        var files = publicFiles
        do {
            if includeRecovery {
                try forEachRecovery(io) { recovery in
                    guard
                        !publicFiles.contains(where: {
                            $0.name == recovery.originalName && $0.session.id == recovery.sessionID
                        }), let session = ownedSession(name: recovery.originalName, data: recovery.entry.data)
                    else { return }
                    files.append(
                        OwnedFile(
                            name: recovery.originalName, session: session,
                            recoveryTransaction: recovery.transactionName))
                }
            }
        } catch {
            // An unsafe reserved namespace must block mutation, not hide valid
            // independent public history during this read-only listing.
            if strictRecovery { throw error }
        }
        return files.sorted { lhs, rhs in
            let leftDate = lhs.session.endedAt ?? lhs.session.startedAt
            let rightDate = rhs.session.endedAt ?? rhs.session.startedAt
            if leftDate != rightDate { return leftDate > rightDate }
            if lhs.session.segments.count != rhs.session.segments.count {
                return lhs.session.segments.count > rhs.session.segments.count
            }
            return lhs.name < rhs.name
        }
    }

    /// The export sits beside the session it came from, so Reveal in Finder
    /// always has one place to show. This is the preferred name for the first export.
    func exportURL(
        for session: CaptionSession, as format: CaptionExportFormat,
        timeZone: TimeZone = .current
    ) -> URL {
        directory.appendingPathComponent(
            "\(CaptionSupport.exportBaseName(session, timeZone: timeZone)) \(session.id.uuidString).\(format.fileExtension)"
        )
    }

    @discardableResult
    func export(
        _ session: CaptionSession, as format: CaptionExportFormat,
        timeZone: TimeZone = .current
    ) throws -> URL? {
        guard session.hasContent else { return nil }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = exportURL(for: session, as: format, timeZone: timeZone)
        let text = CaptionSupport.export(session, as: format, timeZone: timeZone)
        let io = try CaptionSessionFileIO(directory: directory, hook: fileIOHook)
        let name = try io.publishExport(Data(text.utf8), preferredName: url.lastPathComponent)
        return try io.url(for: name, preferredDirectory: directory)
    }

    /// New files use full identity only: no timezone, timestamp or short-ID collisions.
    func fileName(for session: CaptionSession) -> String {
        "caption-\(session.id.uuidString).json"
    }
}
