import Foundation

/// Pure rules for the match store (docs/caching-plan.md §6–7).
///
/// Two devices can download the same match before syncing, and the synced
/// store can't enforce unique ids, so duplicates are expected. Every lookup
/// takes the best copy, and a dedup pass deletes the rest.
public enum CachePolicy {
    /// Whether `candidate` is a better copy than `current`: parsed beats
    /// unparsed, then the newer download wins.
    public static func isBetter(_ candidate: StoredMatch, than current: StoredMatch) -> Bool {
        if candidate.isParsed != current.isParsed { return candidate.isParsed }
        return candidate.fetchedAt > current.fetchedAt
    }

    /// The copy to keep among copies of one match.
    public static func bestCopy(of copies: [StoredMatch]) -> StoredMatch? {
        copies.reduce(nil) { best, copy in
            guard let best else { return copy }
            return isBetter(copy, than: best) ? copy : best
        }
    }

    /// The index of the copy to keep, for stores that hold their own records.
    public static func bestIndex(of copies: [StoredMatch]) -> Int? {
        copies.indices.reduce(nil) { best, index in
            guard let best else { return index }
            return isBetter(copies[index], than: copies[best]) ? index : best
        }
    }

    /// Whether a fresh download should replace the stored copy. An unparsed
    /// download never replaces a parsed copy, so a refresh can't lose the
    /// parsed data.
    public static func shouldReplace(_ stored: StoredMatch, with download: StoredMatch) -> Bool {
        if stored.isParsed && !download.isParsed { return false }
        return true
    }

    /// Whether to ask OpenDota again for a match we already have. A parsed
    /// match with a result never changes; anything else may still gain a
    /// result or parsed data.
    public static func needsRefresh(_ stored: StoredMatch?) -> Bool {
        guard let stored else { return true }
        return !stored.isParsed || stored.radiantWin == nil
    }

    /// One row from several copies of the same account × match row: the
    /// copies are merged oldest first, so newer values win and gaps are filled.
    public static func merge(_ copies: [PlayerMatch]) -> PlayerMatch? {
        let ordered = copies.sorted { $0.fetchedAt < $1.fetchedAt }
        guard var merged = ordered.first else { return nil }
        for copy in ordered.dropFirst() { merged = merged.merging(copy) }
        return merged
    }

    /// The annotation to keep: the last edit wins.
    public static func latest(_ copies: [MatchAnnotation]) -> MatchAnnotation? {
        copies.max { $0.updatedAt < $1.updatedAt }
    }
}
