/// HighgroundCore: the platform-neutral core of Highground.
///
/// Layout (see PLAN.md, section 3):
/// - `Models`: plain value types for matches, players, heroes and items.
/// - `OpenDotaClient`: fetching data from the OpenDota API.
/// - `StatsEngine`: per-match stats and gaps against benchmarks.
/// - `Trends`: form over recent matches, split by role and game mode.
/// - `Coach`: the `Coach` protocol that turns computed stats into a `Review`.
///
/// Nothing in this package may import SwiftUI, SwiftData, FoundationModels or
/// any other Apple-only framework, so it can be translated to Kotlin later.
public enum HighgroundCore {
    public static let version = "0.1.0"
}
