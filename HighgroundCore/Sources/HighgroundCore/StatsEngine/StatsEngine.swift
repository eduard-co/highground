/// Computes per-match stats and the gaps against hero/role benchmarks.
/// The model never reads raw match JSON: this engine produces the numbers,
/// the `Coach` explains them. Placeholder until PLAN.md weeks 4–5.
public struct StatsEngine: Sendable {
    public init() {}
}

/// One metric compared with its benchmark, e.g. GPM or last hits at 10 minutes.
public struct BenchmarkGap: Sendable, Hashable, Codable {
    public let metric: String
    public let value: Double
    public let benchmark: Double

    public init(metric: String, value: Double, benchmark: Double) {
        self.metric = metric
        self.value = value
        self.benchmark = benchmark
    }

    public var difference: Double { value - benchmark }
}
