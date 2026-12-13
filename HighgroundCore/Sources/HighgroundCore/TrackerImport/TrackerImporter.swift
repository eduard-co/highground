#if DEBUG
import Foundation

/// Writes a `TrackerImport` into the match store. Safe to run again: records
/// are found by account × match (annotations), by date and label (MMR), or by
/// window end and date (conduct), and updated instead of duplicated. Anything
/// the user entered in the app (`source == .manual`) is never overwritten.
@MainActor
public enum TrackerImporter {
    public struct Counts: Sendable, Hashable {
        public var inserted = 0
        public var updated = 0
        public var unchanged = 0
        /// Left alone because the app's copy was entered by hand.
        public var keptManual = 0

        public var description: String {
            var parts = ["\(inserted) new", "\(updated) updated", "\(unchanged) unchanged"]
            if keptManual > 0 { parts.append("\(keptManual) kept (edited in the app)") }
            return parts.joined(separator: ", ")
        }
    }

    public struct Report: Sendable, Hashable {
        public var annotations = Counts()
        public var checkpoints = Counts()
        public var conduct = Counts()
    }

    @discardableResult
    public static func apply(_ data: TrackerImport, to store: any MatchStore, accountID: Int64, now: Date) throws -> Report {
        var report = Report()

        for incoming in data.annotations {
            let existing = try store.annotation(accountID: accountID, matchID: incoming.matchID)
            guard let existing else {
                var new = incoming
                new.updatedAt = now
                try store.save(new)
                report.annotations.inserted += 1
                continue
            }
            if existing.source != .sheetImport {
                report.annotations.keptManual += 1
            } else if sameContent(existing, incoming) {
                report.annotations.unchanged += 1
            } else {
                var updated = incoming
                // Pins made in the app survive a re-import.
                updated.isHighlight = existing.isHighlight
                updated.highlightReason = existing.highlightReason
                updated.positionOverride = existing.positionOverride
                updated.updatedAt = now
                try store.save(updated)
                report.annotations.updated += 1
            }
        }

        let storedCheckpoints = try store.mmrCheckpoints(accountID: accountID)
        for incoming in data.checkpoints {
            let key = checkpointKey(incoming)
            guard let existing = storedCheckpoints.first(where: { checkpointKey($0) == key }) else {
                try store.save(incoming)
                report.checkpoints.inserted += 1
                continue
            }
            if existing.source != .sheetImport {
                report.checkpoints.keptManual += 1
                continue
            }
            var updated = incoming
            updated.id = existing.id
            if updated == existing {
                report.checkpoints.unchanged += 1
            } else {
                try store.save(updated)
                report.checkpoints.updated += 1
            }
        }

        let storedConduct = try store.conductSummaries(accountID: accountID)
        for incoming in data.conductSummaries {
            let key = TrackerImport.conductKey(incoming)
            guard let existing = storedConduct.first(where: { TrackerImport.conductKey($0) == key }) else {
                try store.save(incoming)
                report.conduct.inserted += 1
                continue
            }
            if existing.source != .sheetImport {
                report.conduct.keptManual += 1
                continue
            }
            var updated = incoming
            updated.id = existing.id
            if updated == existing {
                report.conduct.unchanged += 1
            } else {
                try store.save(updated)
                report.conduct.updated += 1
            }
        }
        return report
    }

    private static func sameContent(_ lhs: MatchAnnotation, _ rhs: MatchAnnotation) -> Bool {
        lhs.rating == rhs.rating && lhs.summaryNote == rhs.summaryNote && lhs.nextMatchAction == rhs.nextMatchAction
    }

    /// What identifies an MMR checkpoint across re-imports: the sheet has no
    /// row ids, so date, label and kind (reference values have no date).
    private static func checkpointKey(_ checkpoint: MMRCheckpoint) -> String {
        "\(checkpoint.date?.timeIntervalSince1970 ?? -1)|\(checkpoint.label ?? "")|\(checkpoint.isReference)"
    }
}
#endif
