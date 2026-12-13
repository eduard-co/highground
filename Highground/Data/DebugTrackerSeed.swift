#if DEBUG
import Foundation
import HighgroundCore
import OSLog

/// Debug builds only: fills the match store with Eduard's tracker history
/// bundled in DebugData/TrackerHistory (task 003), with no steps in the app.
///
/// Everything comes from the two Google Sheets trackers alone: every tab as
/// displayed, every Match Log game as a match-list row, personal ratings and
/// written reviews, MMR, conduct and seasons. Seeding never contacts OpenDota
/// or downloads anything. When the bundle changed since the last launch, the
/// records are written to the store (matched, never duplicated; anything
/// edited in the app, and any match row already stored, is kept).
///
/// Release builds compile none of this, and the DebugData folder is excluded
/// from them (EXCLUDED_SOURCE_FILE_NAMES for Release).
@MainActor
enum DebugTrackerSeed {
    private static let logger = Logger(subsystem: "com.eduardco.Highground", category: "TrackerSeed")
    private static let seededKey = "debugTrackerSeed.version"

    static func run(repository: MatchRepository) {
        guard let account = AppConfig.pinnedAccountID else { return }
        let history: TrackerHistory
        do {
            history = try TrackerHistory(url: bundledFile, importedAt: .now)
        } catch {
            logger.error("No usable tracker history in the bundle: \(error)")
            return
        }
        guard history.manifest.accountID == account else {
            logger.error("Tracker history is for account \(history.manifest.accountID), not \(account); skipped.")
            return
        }
        let version = history.manifest.generatedAt
        guard UserDefaults.standard.string(forKey: seededKey) != version else { return }
        do {
            let report = try TrackerImporter.apply(history.data, to: repository.store, accountID: account, now: .now)
            logger.info("Tracker history: matches \(report.matches.description); reviews \(report.annotations.description); MMR \(report.checkpoints.description); conduct \(report.conduct.description).")
            UserDefaults.standard.set(version, forKey: seededKey)
        } catch {
            logger.error("Seeding the tracker history failed: \(error)")
        }
    }

    /// A bundled file by name, whether the folder was copied as a folder or
    /// flattened into the bundle's resources.
    nonisolated private static func bundledFile(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "json")
            ?? Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "TrackerHistory")
            ?? Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "DebugData/TrackerHistory")
    }
}
#endif
