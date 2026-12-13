/// Form over recent matches (default: last 20), split by role and game mode.
/// Placeholder until PLAN.md weeks 4–5.
public struct Trends: Sendable {
    public static let defaultWindow = 20

    public let window: Int

    public init(window: Int = Trends.defaultWindow) {
        self.window = window
    }
}
