import SwiftUI
import HighgroundCore

struct SettingsView: View {
    var body: some View {
        Form {
            Section("Account") {
                LabeledContent("OpenDota account ID", value: "Not set")
            }
            Section {
                LabeledContent("Version", value: Bundle.main.appVersion)
                LabeledContent("Core", value: HighgroundCore.version)
            } footer: {
                Text("Highground is not affiliated with or endorsed by Valve Corporation. Dota 2 is a trademark of Valve Corporation.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.stone.ignoresSafeArea())
        .navigationTitle("Settings")
    }
}

private extension Bundle {
    var appVersion: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
