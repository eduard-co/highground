#if DEBUG
import Foundation

/// Checks the app's match data against the trackers (task 003 step 5,
/// design §7 rule 5): games, wins and win rate per tracker and season, plus
/// the matches where the two disagree.
///
/// Seasons come from the sheet's own Season column, because the bundled
/// season list (`seasons.json`, design §3) doesn't exist yet. The app side
/// uses only OpenDota data: a tracked match counts once its row is stored.
public enum TrackerParity {
    public struct Line: Sendable, Hashable, Identifiable {
        public var tracker: TrackerKind
        /// "All seasons" when the tab has no Season column.
        public var season: String
        /// From the sheet's Review Notes rows.
        public var sheetGames: Int
        public var sheetWins: Int
        /// From the sheet's Seasons tab, when it was imported.
        public var seasonsTabGames: Int?
        public var seasonsTabWins: Int?
        /// From the app's stored rows for the same matches.
        public var appGames: Int
        public var appWins: Int

        public var id: String { "\(tracker.rawValue)|\(season)" }

        public var matches: Bool {
            appGames == sheetGames && appWins == sheetWins
                && (seasonsTabGames ?? sheetGames) == sheetGames
                && (seasonsTabWins ?? sheetWins) == sheetWins
        }

        public static func winRate(_ wins: Int, _ games: Int) -> String {
            games == 0 ? "–" : String(format: "%.1f%%", Double(wins) / Double(games) * 100)
        }
    }

    public enum Difference: Sendable, Hashable {
        /// No stored row yet (backfill not run, or OpenDota doesn't have it).
        case missing
        case result(sheet: Bool, app: Bool?)
        case hero(sheet: String, app: String)
    }

    public struct Mismatch: Sendable, Hashable, Identifiable {
        public var matchID: Int64
        public var tracker: TrackerKind
        public var difference: Difference
        public var id: String { "\(matchID)|\(difference)" }
    }

    public struct Report: Sendable, Hashable {
        public var lines: [Line]
        public var mismatches: [Mismatch]

        public var allMatch: Bool { mismatches.isEmpty && lines.allSatisfy(\.matches) }
    }

    public static let allSeasons = "All seasons"

    /// - Parameter heroName: Display name for a hero id, to compare with the
    ///   sheet's Hero column; return `nil` to skip the hero check.
    public static func compare(
        tracked: [TrackedMatch],
        rows: [PlayerMatch],
        seasonTotals: [SheetSeasonTotal] = [],
        heroName: (Int) -> String? = { _ in nil }
    ) -> Report {
        let rowsByID = Dictionary(rows.map { ($0.matchID, $0) }, uniquingKeysWith: { first, _ in first })
        var lines: [String: Line] = [:]
        var order: [String] = []
        var mismatches: [Mismatch] = []

        for match in tracked {
            let season = match.season ?? allSeasons
            let key = "\(match.tracker.rawValue)|\(season)"
            if lines[key] == nil {
                order.append(key)
                let total = seasonTotals.first { $0.tracker == match.tracker && $0.season == season }
                lines[key] = Line(
                    tracker: match.tracker, season: season,
                    sheetGames: 0, sheetWins: 0,
                    seasonsTabGames: total?.games, seasonsTabWins: total?.wins,
                    appGames: 0, appWins: 0
                )
            }
            lines[key]!.sheetGames += 1
            if match.didWin == true { lines[key]!.sheetWins += 1 }

            guard let row = rowsByID[match.matchID] else {
                mismatches.append(Mismatch(matchID: match.matchID, tracker: match.tracker, difference: .missing))
                continue
            }
            lines[key]!.appGames += 1
            if row.didWin == true { lines[key]!.appWins += 1 }
            if let sheet = match.didWin, row.didWin != sheet {
                mismatches.append(Mismatch(matchID: match.matchID, tracker: match.tracker, difference: .result(sheet: sheet, app: row.didWin)))
            }
            if let sheetHero = match.heroName, let appHero = heroName(row.heroID),
               sheetHero.compare(appHero, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame {
                mismatches.append(Mismatch(matchID: match.matchID, tracker: match.tracker, difference: .hero(sheet: sheetHero, app: appHero)))
            }
        }
        return Report(lines: order.compactMap { lines[$0] }, mismatches: mismatches)
    }
}
#endif
