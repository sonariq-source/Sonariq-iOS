import SwiftUI

/// Player presentation choices, persisted with AppStorage.
enum PlayerStyle: String, CaseIterable, Identifiable {
    case standard, vinyl

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "Standard"
        case .vinyl: return "Vinyl"
        }
    }
}

/// Settings: live theme, player style, and app info.
struct SettingsView: View {
    @AppStorage("liveTheme") private var liveTheme = LiveTheme.off.rawValue
    @AppStorage("playerStyle") private var playerStyle = PlayerStyle.standard.rawValue

    var body: some View {
        NavigationStack {
            ZStack {
                LiveThemeBackground()
                List {
                    Section {
                        Picker("Live theme", selection: $liveTheme) {
                            ForEach(LiveTheme.allCases) { theme in
                                Text(theme.label).tag(theme.rawValue)
                            }
                        }
                        Picker("Player style", selection: $playerStyle) {
                            ForEach(PlayerStyle.allCases) { style in
                                Text(style.label).tag(style.rawValue)
                            }
                        }
                    } header: {
                        Text("Appearance").foregroundColor(Theme.textDim)
                    } footer: {
                        Text("Live themes animate behind Home and the player. "
                             + "The vinyl style shows the artwork as a spinning disc.")
                            .foregroundColor(Theme.textDim)
                    }

                    Section {
                        HStack {
                            Text("Version").foregroundColor(Theme.text)
                            Spacer()
                            Text(appVersion).foregroundColor(Theme.textDim)
                        }
                    } header: {
                        Text("About").foregroundColor(Theme.textDim)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Settings")
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(v) (\(b))"
    }
}
