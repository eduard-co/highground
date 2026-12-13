#if DEBUG
import HighgroundCore
import OSLog
import SwiftUI
import UniformTypeIdentifiers

/// Debug-only: imports Eduard's Google Sheets tracker history into the match
/// store and backfills OpenDota data for every tracked match (task 003).
/// Release builds compile none of this.
@MainActor
@Observable
final class TrackerImportModel {
    private static let logger = Logger(subsystem: "com.eduardco.Highground", category: "TrackerImport")

    let accountID: Int64
    let repository: MatchRepository

    /// The last files read, kept on disk so the backfill and the parity
    /// check work after a relaunch without picking the files again.
    private(set) var data: TrackerImport?
    private(set) var report: TrackerImporter.Report?
    private(set) var parity: TrackerParity.Report?
    private(set) var pendingCount = 0
    private(set) var summaryCount = 0
    private(set) var progress: TrackerBackfill.Progress?
    private(set) var status: String?
    private(set) var errorMessage: String?
    private(set) var isBusy = false
    private var backfillTask: Task<Void, Never>?

    var isBackfilling: Bool { backfillTask != nil }

    /// The trackers start on 8 Oct 2025 (Turbo).
    static let historyStart = DateComponents(calendar: .init(identifier: .gregorian), year: 2025, month: 10, day: 1).date!

    init(accountID: Int64, repository: MatchRepository) {
        self.accountID = accountID
        self.repository = repository
        data = Self.loadSaved()
        refreshCounts()
    }

    // MARK: Import

    func importFiles(_ urls: [URL]) {
        errorMessage = nil
        do {
            let files = try urls.map { url in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return (name: url.lastPathComponent, text: try String(contentsOf: url, encoding: .utf8))
            }
            let parsed = try TrackerImport.parse(files: files, accountID: accountID, importedAt: .now)
            report = try TrackerImporter.apply(parsed, to: repository.store, accountID: accountID, now: .now)
            data = parsed
            try Self.save(parsed)
            status = "Imported \(urls.count) file(s)."
            refreshCounts()
        } catch {
            Self.logger.error("Tracker import failed: \(error)")
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Backfill

    func fetchSummaries() {
        guard let data, !isBusy else { return }
        isBusy = true
        errorMessage = nil
        Task {
            defer { isBusy = false }
            do {
                let backfill = makeBackfill(data)
                let found = try await backfill.fetchSummaries(since: Self.historyStart)
                status = "OpenDota listed \(found) of \(data.trackedMatches.count) tracked matches."
            } catch {
                errorMessage = "Couldn't fetch the match list: \(error.localizedDescription)"
            }
            refreshCounts()
        }
    }

    func startBackfill() {
        guard let data, backfillTask == nil else { return }
        errorMessage = nil
        let backfill = makeBackfill(data)
        backfillTask = Task {
            let outcome = await backfill.run { [weak self] progress in
                self?.progress = progress
            }
            switch outcome {
            case .finished: status = "Backfill finished."
            case .cancelled: status = "Backfill paused. Start again to continue where it stopped."
            case .rateLimited: errorMessage = "OpenDota keeps refusing requests (rate limit, likely the daily cap). Try again later; finished matches are kept."
            }
            backfillTask = nil
            refreshCounts()
        }
    }

    func stopBackfill() {
        backfillTask?.cancel()
    }

    private func makeBackfill(_ data: TrackerImport) -> TrackerBackfill {
        TrackerBackfill(repository: repository, accountID: accountID, trackedIDs: data.trackedMatchIDs)
    }

    // MARK: Parity

    func refreshCounts() {
        guard let data else { return }
        let backfill = makeBackfill(data)
        pendingCount = backfill.pendingIDs().count
        summaryCount = backfill.summaryCount()
        parity = TrackerParity.compare(
            tracked: data.trackedMatches,
            rows: repository.storedMatches(accountID: accountID),
            seasonTotals: data.seasonTotals,
            heroName: { GameData.bundled.hero(id: $0)?.localizedName }
        )
    }

    // MARK: Saved copy

    private static var saveURL: URL {
        URL.applicationSupportDirectory.appending(path: "TrackerImport/last-import.json")
    }

    private static func save(_ data: TrackerImport) throws {
        try FileManager.default.createDirectory(at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(data).write(to: saveURL, options: .atomic)
    }

    private static func loadSaved() -> TrackerImport? {
        guard let bytes = try? Data(contentsOf: saveURL) else { return nil }
        return try? JSONDecoder().decode(TrackerImport.self, from: bytes)
    }
}

struct TrackerImportView: View {
    @Environment(\.matchRepository) private var repository
    @State private var model: TrackerImportModel?
    @State private var isPicking = false

    var body: some View {
        Form {
            if let model {
                content(model)
            } else {
                Text("No account or match store.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.stone.ignoresSafeArea())
        .navigationTitle("Tracker import")
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.commaSeparatedText, .plainText], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { model?.importFiles(urls) }
        }
        .onAppear {
            if model == nil, let repository, let account = AppConfig.pinnedAccountID {
                model = TrackerImportModel(accountID: account, repository: repository)
            }
        }
        .onDisappear { model?.stopBackfill() }
    }

    @ViewBuilder
    private func content(_ model: TrackerImportModel) -> some View {
        Section {
            Button("Choose CSV files…") { isPicking = true }
            if let data = model.data {
                ForEach(data.fileSummaries, id: \.self) { Text($0).font(.footnote) }
                ForEach(data.warnings, id: \.self) { Text($0).font(.footnote).foregroundStyle(.orange) }
            }
            if let report = model.report {
                LabeledContent("Reviews", value: report.annotations.description)
                LabeledContent("MMR", value: report.checkpoints.description)
                LabeledContent("Conduct", value: report.conduct.description)
            }
        } header: {
            Text("1. Import")
        } footer: {
            Text("From each tracker, export Review Notes, MMR (Ranked), Conduct Hub and Seasons with File → Download → Comma-separated values, then pick them all at once. Importing again updates instead of duplicating, and never overwrites anything edited in the app.")
        }

        if let data = model.data {
            Section {
                LabeledContent("Tracked matches", value: "\(data.trackedMatches.count)")
                LabeledContent("In the match list", value: "\(model.summaryCount)")
                LabeledContent("Details still to fetch", value: "\(model.pendingCount)")
                Button("Fetch match list (1 request)") { model.fetchSummaries() }
                    .disabled(model.isBusy || model.isBackfilling)
                if model.isBackfilling {
                    if let progress = model.progress {
                        ProgressView(value: Double(progress.done + progress.failed.count), total: Double(max(progress.total, 1))) {
                            Text("\(progress.done) of \(progress.total) fetched, \(progress.failed.count) failed")
                        }
                        if let until = progress.waitingUntil {
                            Text("OpenDota asked to slow down; waiting until \(until.formatted(date: .omitted, time: .standard)).")
                                .font(.footnote)
                        }
                    }
                    Button("Pause", role: .cancel) { model.stopBackfill() }
                } else {
                    Button("Fetch match details") { model.startBackfill() }
                        .disabled(model.pendingCount == 0 || model.isBusy)
                }
            } header: {
                Text("2. OpenDota backfill")
            } footer: {
                Text("Details are fetched one match every 1.5 s (about 20 minutes for 825 matches), within OpenDota's free limits. Pausing or quitting loses nothing; it continues with the matches still missing.")
            }

            if let parity = model.parity {
                Section {
                    ForEach(parity.lines) { line in
                        HStack {
                            Image(systemName: line.matches ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(line.matches ? .green : .orange)
                            VStack(alignment: .leading) {
                                Text("\(line.tracker.title) · \(line.season)")
                                Text("Sheet \(line.sheetWins)/\(line.sheetGames) (\(TrackerParity.Line.winRate(line.sheetWins, line.sheetGames)))"
                                    + (line.seasonsTabGames.map { " · Seasons tab \(line.seasonsTabWins ?? 0)/\($0)" } ?? "")
                                    + " · App \(line.appWins)/\(line.appGames)")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    let differences = parity.mismatches.filter { $0.difference != .missing }
                    ForEach(differences.prefix(50)) { mismatch in
                        Text("\(String(mismatch.matchID)): \(Self.describe(mismatch.difference))").font(.footnote)
                    }
                } header: {
                    Text("3. Parity with the sheets")
                } footer: {
                    Text("Wins/games per season. Every line turns green once the backfill has stored every tracked match and the results agree.")
                }
            }
        }

        if let status = model.status {
            Section { Text(status) }
        }
        if let error = model.errorMessage {
            Section { Text(error).foregroundStyle(.red) }
        }
    }

    private static func describe(_ difference: TrackerParity.Difference) -> String {
        switch difference {
        case .missing: "not stored"
        case .result(let sheet, let app): "sheet says \(sheet ? "win" : "loss"), OpenDota says \(app.map { $0 ? "win" : "loss" } ?? "unknown")"
        case .hero(let sheet, let app): "sheet says \(sheet), OpenDota says \(app)"
        }
    }
}
#endif
