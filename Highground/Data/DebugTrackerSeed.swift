#if DEBUG
import Foundation
import HighgroundCore
import OSLog

/// Debug builds only: fills the match store with Eduard's tracker history
/// bundled in DebugData/TrackerHistory (task 003), with no steps in the app.
///
/// On launch it applies the bundled ratings, reviews, MMR, conduct and match
/// list, but only when the bundle changed since the last launch (re-running
/// would change nothing anyway: records are matched, not duplicated, and
/// anything edited in the app is kept). Then it downloads the full OpenDota
/// details of tracked matches the store doesn't have yet, slowly, in the
/// background; it picks up where it stopped on the next launch.
///
/// Release builds compile none of this, and the DebugData folder is
/// excluded from them (EXCLUDED_SOURCE_FILE_NAMES for Release).
@MainActor
enum DebugTrackerSeed {
    private static let logger = Logger(subsystem: "com.eduardco.Highground", category: "TrackerSeed")
    private static let seededKey = "debugTrackerSeed.generatedAt"
    private static var isRunning = false

    static func run(repository: MatchRepository) async {
        guard !isRunning, let account = AppConfig.pinnedAccountID else { return }
        isRunning = true
        defer { isRunning = false }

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

        if UserDefaults.standard.string(forKey: seededKey) != history.manifest.generatedAt {
            do {
                let report = try TrackerImporter.apply(history.data, to: repository.store, accountID: account, now: .now)
                try repository.store.save(history.summaryRows)
                UserDefaults.standard.set(history.manifest.generatedAt, forKey: seededKey)
                logger.info("Seeded tracker history: reviews \(report.annotations.description); MMR \(report.checkpoints.description); conduct \(report.conduct.description); \(history.summaryRows.count) matches.")
            } catch {
                logger.error("Seeding tracker history failed: \(error)")
                return
            }
        }

        let backfill = TrackerBackfill(repository: repository, accountID: account, trackedIDs: history.data.trackedMatchIDs)
        let pending = backfill.pendingIDs().count
        guard pending > 0 else { return }
        logger.info("Fetching details for \(pending) tracked matches in the background.")
        let outcome = await backfill.run { _ in }
        logger.info("Tracker detail backfill ended: \(String(describing: outcome)).")
    }

    /// A bundled file by name, whether the folder was copied as a folder or
    /// flattened into the bundle's resources.
    private static func bundledFile(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "json")
            ?? Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "TrackerHistory")
            ?? Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "DebugData/TrackerHistory")
    }
}
#endif
