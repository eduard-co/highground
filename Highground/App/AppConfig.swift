import Foundation

/// Build-specific configuration.
enum AppConfig {
    /// The OpenDota account the app shows without asking.
    /// Debug builds are pinned to the developer's own account (from PLAN.md),
    /// so there is always real data to work with. Release builds start with no
    /// account; the user will pick theirs once account entry exists.
    #if DEBUG
    static let pinnedAccountID: Int64? = 47868590
    #else
    static let pinnedAccountID: Int64? = nil
    #endif
}
