import Foundation

/// Client for the OpenDota API (https://docs.opendota.com).
/// Placeholder: endpoints are added in the data phase (PLAN.md weeks 2–3).
public struct OpenDotaClient: Sendable {
    public static let defaultBaseURL = URL(string: "https://api.opendota.com/api")!

    public let baseURL: URL

    public init(baseURL: URL = OpenDotaClient.defaultBaseURL) {
        self.baseURL = baseURL
    }
}
