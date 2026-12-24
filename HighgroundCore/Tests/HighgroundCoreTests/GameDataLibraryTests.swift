import Foundation
import Testing
@testable import HighgroundCore

/// Which bundled patch a match gets, on a made-up library.
@Suite struct GameDataLibraryTests {
    /// Counts how often each patch is read.
    private final class Loads: @unchecked Sendable {
        private let lock = NSLock()
        private var folders: [String] = []
        func add(_ folder: String) { lock.withLock { folders.append(folder) } }
        var all: [String] { lock.withLock { folders } }
    }

    private static func date(_ month: Int) -> Date {
        Date(timeIntervalSince1970: 1_767_225_600 + Double(month - 1) * 30 * 86_400) // from 2026-01-01
    }

    private let loads = Loads()

    /// Bundled: 7.40, 7.42, 7.42a, 7.42b. Known but not bundled: 7.39, 7.41, 7.43.
    private func library() throws -> GameDataLibrary {
        let loads = loads
        func bundled(_ version: String, _ id: Int, _ month: Int) throws -> BundledPatch {
            BundledPatch(folder: version, version: try #require(PatchVersion(version)), patchID: id, mainPatchReleasedAt: Self.date(month))
        }
        return try GameDataLibrary(
            // Out of order on purpose.
            patches: [bundled("7.42a", 61, 6), bundled("7.42b", 61, 6), bundled("7.40", 59, 2), bundled("7.42", 61, 6)],
            knownPatches: [
                Patch(id: 62, name: "7.43", releasedAt: Self.date(8)),
                Patch(id: 58, name: "7.39", releasedAt: Self.date(1)),
                Patch(id: 59, name: "7.40", releasedAt: Self.date(2)),
                Patch(id: 60, name: "7.41", releasedAt: Self.date(4)),
                Patch(id: 61, name: "7.42", releasedAt: Self.date(6)),
            ],
            load: { patch in
                loads.add(patch.folder)
                return GameData(
                    manifest: .init(
                        version: patch.version, patch: "", patchID: patch.patchID, constantsVersion: "",
                        updatedAt: .distantPast, formatVersion: 3, imageCount: nil, files: []
                    ),
                    items: [], gameModes: [], lobbyTypes: [], patches: []
                )
            }
        )
    }

    private func expect(
        _ snapshot: GameDataSnapshot, _ version: String, _ fit: GameDataSnapshot.Fit,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(snapshot.patch.version.description == version, sourceLocation: sourceLocation)
        #expect(snapshot.data.manifest.version == snapshot.patch.version, sourceLocation: sourceLocation)
        #expect(snapshot.fit == fit, sourceLocation: sourceLocation)
        #expect(snapshot.isExactPatch == (fit == .exact), sourceLocation: sourceLocation)
    }

    @Test func exactPatchUsesItsNewestLetter() throws {
        try expect(library().snapshot(forPatchID: 61), "7.42b", .exact)
        try expect(library().snapshot(forPatchID: 59), "7.40", .exact)
    }

    @Test func missingPatchUsesTheNearestOlder() throws {
        try expect(library().snapshot(forPatchID: 60), "7.40", .nearestOlder)
        try expect(library().snapshot(forPatchID: 62), "7.42b", .nearestOlder) // newer than everything
    }

    @Test func olderThanEverythingUsesTheOldest() throws {
        try expect(library().snapshot(forPatchID: 58), "7.40", .oldestBundled)
    }

    @Test func byDate() throws {
        let library = try library()
        expect(library.snapshot(at: Self.date(7)), "7.42b", .exact)
        expect(library.snapshot(at: Self.date(6)), "7.42b", .exact) // the moment it came out
        expect(library.snapshot(at: Self.date(5)), "7.40", .nearestOlder)
        expect(library.snapshot(at: Self.date(9)), "7.42b", .nearestOlder)
        expect(library.snapshot(at: Self.date(1)), "7.40", .oldestBundled)
        expect(library.snapshot(at: .distantPast), "7.40", .oldestBundled) // before any known patch
    }

    @Test func currentIsTheNewestAndPatchesLoadOnceWhenNeeded() async throws {
        let library = try library()
        #expect(loads.all.isEmpty)
        #expect(library.current.manifest.version == PatchVersion("7.42b"))
        #expect(loads.all == ["7.42b"])
        await withTaskGroup { group in
            for _ in 0..<20 {
                group.addTask { _ = library.snapshot(forPatchID: 59); _ = library.current }
            }
        }
        #expect(loads.all == ["7.42b", "7.40"])
    }

    @Test func emptyLibraryIsAnError() {
        #expect(throws: GameDataError.noPatches) {
            try GameDataLibrary(patches: [], knownPatches: [], load: { _ in throw GameDataError.noPatches })
        }
    }

    /// The real bundle: a match resolves by patch id, else by start time.
    @Test func bundledSnapshotForAMatch() throws {
        let oldest = try #require(GameDataLibrary.bundled.patches.first)
        func match(patchID: Int?, _ date: Date) -> MatchDetail {
            MatchDetail(id: 1, radiantWin: nil, startTime: date, patchID: patchID)
        }
        let released = oldest.mainPatchReleasedAt
        #expect(GameData.snapshot(for: match(patchID: oldest.patchID, .distantPast)).fit == .exact)
        #expect(GameData.snapshot(for: match(patchID: nil, released.addingTimeInterval(60))).fit == .exact)
        #expect(GameData.snapshot(for: match(patchID: nil, released.addingTimeInterval(-60))).fit == .oldestBundled)
        #expect(GameData.snapshot(for: match(patchID: oldest.patchID - 1, released)).fit == .oldestBundled)
    }
}
