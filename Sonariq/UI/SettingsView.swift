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

/// Settings: appearance, the playback engines (AutoMix, autoplay,
/// crossfade), the sleep timer, listening statistics, and app info.
struct SettingsView: View {
    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var stats = ListeningStats.shared
    @AppStorage("liveTheme") private var liveTheme = LiveTheme.off.rawValue
    @AppStorage("playerStyle") private var playerStyle = PlayerStyle.defaultStyle.rawValue
    @AppStorage("automixEnabled") private var automixEnabled = true
    @AppStorage("autoplayEnabled") private var autoplayEnabled = true
    @AppStorage("crossfadeSeconds") private var crossfadeSeconds = 6.0
    /// -1 = off, -2 = end of track, otherwise minutes.
    @State private var sleepChoice = -1

    var body: some View {
        NavigationStack {
            ZStack {
                LiveThemeBackground()
                List {
                    Section {
                        Toggle("AutoMix", isOn: $automixEnabled)
                            .foregroundColor(Theme.text)
                        Toggle("Autoplay", isOn: $autoplayEnabled)
                            .foregroundColor(Theme.text)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Crossfade").foregroundColor(Theme.text)
                                Spacer()
                                Text(crossfadeSeconds < 0.5 ? "Off" : "\(Int(crossfadeSeconds))s")
                                    .foregroundColor(Theme.textDim)
                            }
                            Slider(value: $crossfadeSeconds, in: 0...12, step: 1)
                        }
                        if let style = player.lastTransitionStyle {
                            HStack {
                                Text("Last transition").foregroundColor(Theme.text)
                                Spacer()
                                Text(style).foregroundColor(Theme.textDim)
                            }
                        }
                    } header: {
                        Text("Playback").foregroundColor(Theme.textDim)
                    } footer: {
                        Text("AutoMix analyses each track and blends into the next "
                             + "like a DJ — beatmatched where the evidence supports it. "
                             + "Autoplay finds more music when the queue runs out. "
                             + "Crossfade is the plain blend used when AutoMix is off; "
                             + "at zero the next track starts right at the boundary.")
                            .foregroundColor(Theme.textDim)
                    }

                    Section {
                        Picker("Sleep timer", selection: $sleepChoice) {
                            Text("Off").tag(-1)
                            Text("End of track").tag(-2)
                            ForEach([15, 30, 45, 60], id: \.self) { minutes in
                                Text("\(minutes) minutes").tag(minutes)
                            }
                        }
                        .foregroundColor(Theme.text)
                        .onChange(of: sleepChoice) { _, value in
                            switch value {
                            case -2: player.setSleepTimerAfterTrack()
                            case -1: player.cancelSleepTimer()
                            default: player.setSleepTimer(minutes: value)
                            }
                        }
                        if let ends = player.sleepTimerEndsAt {
                            HStack {
                                Text("Stops at").foregroundColor(Theme.text)
                                Spacer()
                                Text(ends, style: .time).foregroundColor(Theme.textDim)
                            }
                        } else if player.sleepAfterTrack {
                            Text("Stops at the end of this track")
                                .foregroundColor(Theme.textDim)
                        }
                    } header: {
                        Text("Sleep").foregroundColor(Theme.textDim)
                    }

                    Section {
                        NavigationLink {
                            StatsView()
                        } label: {
                            Text("Your listening").foregroundColor(Theme.text)
                        }
                        HStack {
                            Text("Listened").foregroundColor(Theme.text)
                            Spacer()
                            Text(StatsView.formatDuration(stats.data.totalSeconds))
                                .foregroundColor(Theme.textDim)
                        }
                        HStack {
                            Text("Tracks played").foregroundColor(Theme.text)
                            Spacer()
                            Text("\(stats.data.totalPlays)").foregroundColor(Theme.textDim)
                        }
                    } header: {
                        Text("Listening").foregroundColor(Theme.textDim)
                    }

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
