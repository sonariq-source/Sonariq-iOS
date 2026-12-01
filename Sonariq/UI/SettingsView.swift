import SwiftUI

/// Player presentation choices, persisted with AppStorage under
/// "playerStyle". Vinyl is the default: the AppStorage default below only
/// applies when nothing has been stored, so anyone who has never picked a
/// style gets vinyl, and an explicitly stored choice is always respected.
enum PlayerStyle: String, CaseIterable, Identifiable {
    case standard, vinyl

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "Standard"
        case .vinyl: return "Vinyl"
        }
    }

    /// The style to use when the user has not explicitly picked one.
    static let defaultStyle: PlayerStyle = .vinyl

    /// Resolves the effective style from UserDefaults: a stored explicit
    /// choice wins; no stored value (or an unrecognised one) means the
    /// default style.
    static func resolved(from defaults: UserDefaults = .standard) -> PlayerStyle {
        guard let raw = defaults.string(forKey: "playerStyle"),
              let style = PlayerStyle(rawValue: raw) else { return .defaultStyle }
        return style
    }

    static var current: PlayerStyle { resolved() }
}

/// Settings: live theme, player style, and app info.
struct SettingsView: View {
    @AppStorage("liveTheme") private var liveTheme = LiveTheme.off.rawValue
    @AppStorage("playerStyle") private var playerStyle = PlayerStyle.defaultStyle.rawValue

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
                             + "Vinyl is the default player style; picking Standard here "
                             + "keeps the classic artwork player.")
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
