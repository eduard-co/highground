#if DEBUG
import Foundation

// One-time import of Eduard's Google Sheets trackers (task 003,
// docs/match-database-design.md §7). Debug builds only: a Release build
// compiles none of this.
//
// Input: CSV exports of these tabs (File → Download → Comma-separated values),
// file names as Google writes them, e.g. "Dota 2 Turbo Tracker - Review Notes.csv":
//
// - Review Notes (Turbo and Ranked): the tracked match ids, results and
//   seasons (for the parity check), and the manual review fields.
// - MMR (Ranked): MMR checkpoints and the two reference values under them.
// - Conduct Hub (either file; both hold the same table): conduct summaries.
// - Seasons (optional, Turbo and/or Ranked): the sheet's own season totals,
//   compared with the app's numbers after the backfill.
//
// What is imported is only what OpenDota can't give back (design §7): personal
// ratings (not "rating from scoring rule"), written review text (not the text
// the sheet generated from OpenDota data, which the app will generate itself),
// MMR and conduct. Match facts are refetched from OpenDota by the backfill.

/// Which tracker a file came from.
public enum TrackerKind: String, Sendable, Hashable, Codable, CaseIterable {
    case turbo, ranked

    /// From the file name Google gives an export ("Dota 2 Ranked Tracker - MMR.csv").
    public init?(fileName: String) {
        let name = fileName.lowercased()
        switch (name.contains("turbo"), name.contains("ranked")) {
        case (true, false): self = .turbo
        case (false, true): self = .ranked
        default: return nil
        }
    }

    public var title: String { self == .turbo ? "Turbo" : "Ranked" }
}

/// A match listed in a tracker, as the sheet records it. Only used to know
/// which matches to fetch and to check the app's numbers against the sheet;
/// the app's own match data comes from OpenDota.
public struct TrackedMatch: Sendable, Hashable, Codable, Identifiable {
    public var matchID: Int64
    public var tracker: TrackerKind
    /// The sheet's date (Europe/Bucharest local day).
    public var date: Date?
    public var heroName: String?
    public var didWin: Bool?
    /// Dota Plus season label from the sheet ("Autumn 2025"); `nil` when the
    /// tab has no Season column (Ranked).
    public var season: String?

    public var id: Int64 { matchID }

    public init(matchID: Int64, tracker: TrackerKind, date: Date? = nil, heroName: String? = nil, didWin: Bool? = nil, season: String? = nil) {
        self.matchID = matchID
        self.tracker = tracker
        self.date = date
        self.heroName = heroName
        self.didWin = didWin
        self.season = season
    }
}

/// A row of a Seasons tab's summary table.
public struct SheetSeasonTotal: Sendable, Hashable, Codable {
    public var tracker: TrackerKind
    public var season: String
    public var games: Int
    public var wins: Int

    public init(tracker: TrackerKind, season: String, games: Int, wins: Int) {
        self.tracker = tracker
        self.season = season
        self.games = games
        self.wins = wins
    }
}

/// Everything read from one set of exported files.
public struct TrackerImport: Sendable, Hashable, Codable {
    public var trackedMatches: [TrackedMatch] = []
    /// Only matches with something personal to keep (a rating or written text).
    public var annotations: [MatchAnnotation] = []
    public var checkpoints: [MMRCheckpoint] = []
    public var conductSummaries: [ConductSummary] = []
    public var seasonTotals: [SheetSeasonTotal] = []
    /// One line per file read, for the import screen.
    public var fileSummaries: [String] = []
    /// Rows or files that were skipped, and why.
    public var warnings: [String] = []

    public init() {}

    public var trackedMatchIDs: [Int64] { trackedMatches.map(\.matchID) }

    /// The tracked matches of one tracker.
    public func tracked(_ kind: TrackerKind) -> [TrackedMatch] {
        trackedMatches.filter { $0.tracker == kind }
    }
}

public enum TrackerImportError: Error, Equatable, LocalizedError {
    case unrecognisedFile(String)
    case unknownTracker(String)

    public var errorDescription: String? {
        switch self {
        case .unrecognisedFile(let name):
            "\(name) isn't a Review Notes, MMR, Conduct Hub or Seasons export."
        case .unknownTracker(let name):
            "Can't tell whether \(name) is from the Turbo or the Ranked tracker. Keep \"Turbo\" or \"Ranked\" in the file name."
        }
    }
}

extension TrackerImport {
    /// Reads exported CSV files. `files` are (file name, contents) pairs in
    /// any order; rows from several files are combined and de-duplicated.
    public static func parse(files: [(name: String, text: String)], accountID: Int64, importedAt: Date) throws -> TrackerImport {
        var result = TrackerImport()
        for file in files {
            let rows = CSV.rows(file.text)
            if let table = CSVTable(rows, required: ["Match", "Rating", "Next match"]) {
                guard let tracker = TrackerKind(fileName: file.name) else { throw TrackerImportError.unknownTracker(file.name) }
                result.readReviewNotes(table, tracker: tracker, accountID: accountID, importedAt: importedAt, fileName: file.name)
            } else if let table = CSVTable(rows, required: ["Checkpoint", "MMR"]) {
                let references = CSVTable(rows, required: ["Reference", "Value"])
                result.readMMR(table, references: references, accountID: accountID, fileName: file.name)
            } else if let table = CSVTable(rows, required: ["Summary Date", "Behaviour Score"]) {
                result.readConduct(table, accountID: accountID, fileName: file.name)
            } else if let table = CSVTable(rows, required: ["Season", "Start date", "Games", "Wins"]) {
                guard let tracker = TrackerKind(fileName: file.name) else { throw TrackerImportError.unknownTracker(file.name) }
                result.readSeasons(table, tracker: tracker, fileName: file.name)
            } else {
                throw TrackerImportError.unrecognisedFile(file.name)
            }
        }
        return result
    }

    // MARK: Review Notes

    private mutating func readReviewNotes(_ table: CSVTable, tracker: TrackerKind, accountID: Int64, importedAt: Date, fileName: String) {
        var tracked = 0
        var annotated = 0
        var known = Set(trackedMatchIDs)
        for row in table.rows {
            guard let matchID = table.value(row, "Match").flatMap(Self.int64) else {
                if row.contains(where: { !$0.isEmpty }) {
                    warnings.append("\(fileName): skipped a row with no match id (\(row.prefix(3).joined(separator: ", "))).")
                }
                continue
            }
            if known.insert(matchID).inserted {
                trackedMatches.append(TrackedMatch(
                    matchID: matchID,
                    tracker: tracker,
                    date: table.value(row, "Date").flatMap(Self.sheetDate),
                    heroName: table.value(row, "Hero"),
                    didWin: table.value(row, "Result").flatMap(Self.result),
                    season: table.value(row, "Season")
                ))
                tracked += 1
            } else {
                warnings.append("\(fileName): match \(matchID) is listed twice; kept the first.")
                continue
            }
            if let annotation = Self.annotation(
                accountID: accountID,
                matchID: matchID,
                rating: table.value(row, "Rating"),
                whatHappened: table.value(row, "What happened"),
                nextMatch: table.value(row, "Next match"),
                data: table.value(row, "Data"),
                importedAt: importedAt
            ) {
                annotations.append(annotation)
                annotated += 1
            }
        }
        fileSummaries.append("\(fileName): \(tracked) \(tracker.title) matches, \(annotated) with a personal rating or written notes.")
    }

    /// The review fields worth keeping for one Review Notes row, or `nil` when
    /// the row holds nothing the app can't regenerate (design §7 rule 2).
    static func annotation(
        accountID: Int64,
        matchID: Int64,
        rating: String?,
        whatHappened: String?,
        nextMatch: String?,
        data: String?,
        importedAt: Date
    ) -> MatchAnnotation? {
        let ruleRated = data?.localizedCaseInsensitiveContains("scoring rule") ?? false
        let personalRating = ruleRated ? nil : rating.flatMap(Double.init).map { min(max($0, 0), 10) }
        let summary = whatHappened.flatMap { isGeneratedSummary($0) ? nil : $0 }
        let next = nextMatch.flatMap { isGeneratedNextMatch($0) ? nil : $0 }
        guard personalRating != nil || summary != nil || next != nil else { return nil }
        return MatchAnnotation(
            accountID: accountID,
            matchID: matchID,
            rating: personalRating,
            summaryNote: summary,
            nextMatchAction: next,
            source: .sheetImport,
            updatedAt: importedAt
        )
    }

    /// "What happened" text the Turbo sheet wrote from OpenDota data. It
    /// always opens with the result and the kill score ("Won 42–10 on kills in
    /// 24:47.", "Lost 28–36 in 30:33."); written reviews never do.
    static func isGeneratedSummary(_ text: String) -> Bool {
        text.range(of: #"^(Won|Lost) \d+\s*[–-]\s*\d+"#, options: .regularExpression) != nil
    }

    /// "Next match" text that isn't advice: the backfill placeholder, and the
    /// sheet's generated item review.
    static func isGeneratedNextMatch(_ text: String) -> Bool {
        text.hasPrefix("Backfilled without a written review") || text.hasPrefix("Item review:")
    }

    // MARK: MMR

    private mutating func readMMR(_ table: CSVTable, references: CSVTable?, accountID: Int64, fileName: String) {
        var count = 0
        for row in table.rows {
            guard let mmr = table.value(row, "MMR").flatMap(Self.int) else { continue }
            let evidence = table.value(row, "Evidence")
            let notes = [table.value(row, "Notes"), evidence.map { "Evidence: \($0)" }].compactMap { $0 }
            checkpoints.append(MMRCheckpoint(
                accountID: accountID,
                date: table.value(row, "Date").flatMap(Self.sheetDate),
                mmr: mmr,
                label: table.value(row, "Checkpoint"),
                medalRankTier: table.value(row, "Medal").flatMap(Self.rankTier),
                triggerMatchID: table.value(row, "Trigger match").flatMap(Self.int64),
                confidence: Self.confidence(evidence),
                note: notes.isEmpty ? nil : notes.joined(separator: "\n"),
                source: .sheetImport
            ))
            count += 1
        }
        var referenceCount = 0
        for row in references?.rows ?? [] {
            guard let references, let mmr = references.value(row, "Value").flatMap(Self.int) else { continue }
            checkpoints.append(MMRCheckpoint(
                accountID: accountID,
                date: nil,
                mmr: mmr,
                label: references.value(row, "Reference"),
                confidence: .approximate,
                isReference: true,
                source: .sheetImport
            ))
            referenceCount += 1
        }
        fileSummaries.append("\(fileName): \(count) MMR checkpoints, \(referenceCount) reference values.")
    }

    static func confidence(_ evidence: String?) -> MMRCheckpoint.Confidence {
        guard let evidence = evidence?.lowercased() else { return .reported }
        if evidence.contains("i think") || evidence.contains("approx") || evidence.contains("≈") { return .approximate }
        if evidence.contains("exact") { return .exact }
        return .reported
    }

    /// OpenDota rank tier for a medal name: "Herald V" → 15, "Guardian I" → 21,
    /// "Immortal" → 80.
    static func rankTier(_ medal: String) -> Int? {
        let medals = ["herald", "guardian", "crusader", "archon", "legend", "ancient", "divine", "immortal"]
        let parts = medal.lowercased().split(separator: " ")
        guard let first = parts.first, let index = medals.firstIndex(of: String(first)) else { return nil }
        let tier = (index + 1) * 10
        if index == 7 { return tier }
        let numerals = ["i": 1, "ii": 2, "iii": 3, "iv": 4, "v": 5]
        guard parts.count > 1 else { return nil }
        let star = numerals[String(parts[1])] ?? Int(parts[1])
        return star.map { tier + $0 }
    }

    // MARK: Conduct

    private mutating func readConduct(_ table: CSVTable, accountID: Int64, fileName: String) {
        var added = 0
        var duplicates = 0
        for row in table.rows {
            guard let date = table.value(row, "Summary Date").flatMap(Self.sheetDate) else { continue }
            let summary = ConductSummary(
                accountID: accountID,
                summaryDate: date,
                windowEndMatchID: table.value(row, "Window End Match ID").flatMap(Self.int64),
                isPeriodic: table.value(row, "Periodic").flatMap(Self.yesNo) ?? true,
                excessiveReports: table.value(row, "Excessive Reports").flatMap(Self.yesNo),
                excessiveAbandons: table.value(row, "Excessive Abandons").flatMap(Self.yesNo),
                matchCount: table.value(row, "Match Count").flatMap(Self.int),
                positiveMatches: table.value(row, "Positive Matches").flatMap(Self.int),
                reportedMatches: table.value(row, "Reported Matches").flatMap(Self.int),
                abandonedMatches: table.value(row, "Abandoned Matches").flatMap(Self.int),
                gameplayReports: table.value(row, "Gameplay Reports").flatMap(Self.int),
                gameplayReportingParties: table.value(row, "Reporting Parties").flatMap(Self.int),
                commsReports: table.value(row, "Communication Reports").flatMap(Self.int),
                commsReportingParties: table.value(row, "Communication Reporting Parties").flatMap(Self.int),
                commends: table.value(row, "Commends").flatMap(Self.int),
                behaviourScore: table.value(row, "Behaviour Score").flatMap(Self.int),
                source: .sheetImport
            )
            // Both trackers carry the same account-wide table.
            if conductSummaries.contains(where: { Self.conductKey($0) == Self.conductKey(summary) }) {
                duplicates += 1
            } else {
                conductSummaries.append(summary)
                added += 1
            }
        }
        fileSummaries.append("\(fileName): \(added) conduct summaries" + (duplicates > 0 ? " (\(duplicates) already read from another file)." : "."))
    }

    /// What identifies a conduct summary across files and re-imports.
    static func conductKey(_ summary: ConductSummary) -> String {
        "\(summary.windowEndMatchID.map(String.init) ?? "-")|\(summary.summaryDate?.timeIntervalSince1970 ?? 0)"
    }

    // MARK: Seasons

    private mutating func readSeasons(_ table: CSVTable, tracker: TrackerKind, fileName: String) {
        var count = 0
        for row in table.rows {
            guard let season = table.value(row, "Season"),
                  let games = table.value(row, "Games").flatMap(Self.int),
                  let wins = table.value(row, "Wins").flatMap(Self.int) else { continue }
            seasonTotals.append(SheetSeasonTotal(tracker: tracker, season: season, games: games, wins: wins))
            count += 1
        }
        fileSummaries.append("\(fileName): \(count) \(tracker.title) seasons.")
    }

    // MARK: Cell formats

    /// The sheets use Europe/Bucharest local dates.
    static let sheetTimeZone = TimeZone(identifier: "Europe/Bucharest")!

    /// "8 Oct 2025" (Review Notes, MMR) or "22/04/2023" (Conduct Hub), as the
    /// start of that day in Bucharest.
    static func sheetDate(_ text: String) -> Date? {
        for format in ["d MMM yyyy", "dd/MM/yyyy", "d/M/yyyy", "yyyy-MM-dd"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = sheetTimeZone
            formatter.dateFormat = format
            formatter.isLenient = false
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func result(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "win", "won", "w": true
        case "loss", "lost", "l": false
        default: nil
        }
    }

    static func yesNo(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "yes", "true", "y": true
        case "no", "false", "n": false
        default: nil
        }
    }

    /// Digits with optional sign; ignores thousands separators and "≈".
    static func int(_ text: String) -> Int? {
        let cleaned = text.filter { $0.isNumber || $0 == "-" }
        return Int(cleaned)
    }

    static func int64(_ text: String) -> Int64? {
        let cleaned = text.filter(\.isNumber)
        return cleaned.isEmpty ? nil : Int64(cleaned)
    }
}
#endif
