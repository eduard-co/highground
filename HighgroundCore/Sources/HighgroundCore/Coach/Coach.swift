/// The one interface the AI sits behind. The iOS app implements it with
/// Foundation Models; an Android port plugs in another model.
/// The review shape is specified in docs/coach-spec.md.
public protocol Coach: Sendable {
    func analyse(_ match: Match, gaps: [BenchmarkGap]) async throws -> Review
}

/// A coaching review. Every review has the same shape: strengths, mistakes,
/// and three action items.
public struct Review: Sendable, Hashable, Codable {
    public var summary: String
    public var strengths: [String]
    public var mistakes: [String]
    public var actionItems: [String]

    public init(summary: String, strengths: [String], mistakes: [String], actionItems: [String]) {
        self.summary = summary
        self.strengths = strengths
        self.mistakes = mistakes
        self.actionItems = actionItems
    }
}
