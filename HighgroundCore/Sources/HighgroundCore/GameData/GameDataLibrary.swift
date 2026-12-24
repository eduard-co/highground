import Foundation

/// A patch whose data ships with the app (an entry in `patches.json`).
public struct BundledPatch: Sendable, Hashable, Codable {
    /// Folder under `GameData/patches/`.
    public let folder: String
    /// With the letter, e.g. "7.42a".
    public let version: PatchVersion
    /// OpenDota's id of the main patch. 7.42 and 7.42a share one.
    public let patchID: Int
    /// When the main patch came out. OpenDota has no dates for letter patches.
    public let mainPatchReleasedAt: Date

    public init(folder: String, version: PatchVersion, patchID: Int, mainPatchReleasedAt: Date) {
        self.folder = folder
        self.version = version
        self.patchID = patchID
        self.mainPatchReleasedAt = mainPatchReleasedAt
    }
}

/// The game data to use for a match, and how well it fits.
public struct GameDataSnapshot: Sendable {
    public let data: GameData
    /// The bundled patch `data` belongs to.
    public let patch: BundledPatch
    public let fit: Fit

    public enum Fit: Sendable, Hashable {
        /// The match's own main patch. OpenDota doesn't say which letter patch
        /// a match was played on, so small letter changes can still differ.
        case exact
        /// The match's patch isn't bundled; this is the nearest older one.
        case nearestOlder
        /// The match is older than everything bundled; this is the oldest.
        case oldestBundled
    }

    /// `false` when names, costs and texts may differ from what the match had.
    public var isExactPatch: Bool { fit == .exact }
}

/// Every bundled patch. Each one is decoded the first time it's needed, once.
public final class GameDataLibrary: @unchecked Sendable {
    /// Oldest first, never empty.
    public let patches: [BundledPatch]
    /// Every patch OpenDota lists, bundled or not, for finding a date's patch.
    private let knownPatches: [Patch]
    private let load: @Sendable (BundledPatch) throws -> GameData

    private let lock = NSLock()
    /// Guarded by `lock`.
    private var loaded: [String: GameData] = [:]

    public init(
        patches: [BundledPatch],
        knownPatches: [Patch],
        load: @escaping @Sendable (BundledPatch) throws -> GameData
    ) throws {
        guard !patches.isEmpty else { throw GameDataError.noPatches }
        self.patches = patches.sorted { $0.version < $1.version }
        self.knownPatches = knownPatches.sorted { $0.releasedAt < $1.releasedAt }
        self.load = load
    }

    /// The newest bundled patch, for screens that aren't about one match.
    public var current: GameData { data(for: patches[patches.count - 1]) }

    /// The data for a match played on OpenDota patch `id`: that patch (its
    /// newest letter), else the nearest older bundled one, else the oldest.
    public func snapshot(forPatchID id: Int) -> GameDataSnapshot {
        // Sorted oldest first, so `last` is the newest letter of a patch.
        if let patch = patches.last(where: { $0.patchID <= id }) {
            return GameDataSnapshot(data: data(for: patch), patch: patch, fit: patch.patchID == id ? .exact : .nearestOlder)
        }
        return GameDataSnapshot(data: data(for: patches[0]), patch: patches[0], fit: .oldestBundled)
    }

    /// The same for the patch live at `date`, for matches without a patch id.
    /// A patch released after the data was last updated isn't known here, so
    /// a later date counts as the newest known patch.
    public func snapshot(at date: Date) -> GameDataSnapshot {
        if let patch = knownPatches.last(where: { $0.releasedAt <= date }) {
            return snapshot(forPatchID: patch.id)
        }
        return GameDataSnapshot(data: data(for: patches[0]), patch: patches[0], fit: .oldestBundled)
    }

    private func data(for patch: BundledPatch) -> GameData {
        lock.withLock {
            if let data = loaded[patch.folder] { return data }
            do {
                let data = try load(patch)
                loaded[patch.folder] = data
                return data
            } catch {
                // The files ship with the package and are covered by tests, so
                // a failure here is a packaging bug, not a runtime condition.
                fatalError("Bundled game data for \(patch.version) could not be loaded: \(error)")
            }
        }
    }
}

// MARK: - The bundled library

extension GameDataLibrary {
    /// The patches bundled with this package.
    public static let bundled: GameDataLibrary = {
        do {
            return try GameDataLibrary(bundle: .module, subdirectory: "GameData")
        } catch {
            fatalError("Bundled game data could not be loaded: \(error)")
        }
    }()

    /// Reads `patches.json` from a bundle folder laid out like
    /// `Resources/GameData`; the patches themselves are read when needed.
    public convenience init(bundle: Bundle, subdirectory: String) throws {
        let files = GameDataFiles(bundle: bundle, directory: subdirectory)
        let decoder = GameData.decoder()
        try self.init(
            patches: decoder.decode([BundledPatch].self, from: files.data("patches.json")),
            knownPatches: GameData.decodePatches(files.data("patch.json"), with: decoder),
            load: { patch in try GameData(shared: files, patch: files.folder("patches/\(patch.folder)")) }
        )
    }
}

extension GameData {
    /// The newest bundled patch.
    public static var current: GameData { GameDataLibrary.bundled.current }

    public static func snapshot(forPatchID id: Int) -> GameDataSnapshot {
        GameDataLibrary.bundled.snapshot(forPatchID: id)
    }

    public static func snapshot(at date: Date) -> GameDataSnapshot {
        GameDataLibrary.bundled.snapshot(at: date)
    }

    /// By the match's patch id, or its start time when it has none.
    public static func snapshot(for match: MatchDetail) -> GameDataSnapshot {
        match.patchID.map(snapshot(forPatchID:)) ?? snapshot(at: match.startTime)
    }
}

/// A folder of JSON files in a bundle.
struct GameDataFiles: @unchecked Sendable { // Bundle is thread-safe for reading
    let bundle: Bundle
    let directory: String

    func folder(_ name: String) -> GameDataFiles {
        GameDataFiles(bundle: bundle, directory: "\(directory)/\(name)")
    }

    func data(_ name: String) throws -> Data {
        let base = (name as NSString).deletingPathExtension
        guard let url = bundle.url(forResource: base, withExtension: "json", subdirectory: directory) else {
            throw GameDataError.missingFile("\(directory)/\(name)")
        }
        return try Data(contentsOf: url)
    }
}
