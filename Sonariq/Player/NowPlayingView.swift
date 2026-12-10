import SwiftUI

/// Mini player bar pinned above the tab bar.
struct MiniPlayerView: View {
    @EnvironmentObject var player: PlayerService
    let onTap: () -> Void

    var body: some View {
        if let song = player.currentSong {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    ArtworkThumb(song: song)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title)
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        if let err = player.bufferingError, !player.buffering, !player.isPlaying {
                            Text(err)
                                .foregroundColor(Theme.coral)
                                .font(.subheadline)
                                .lineLimit(1)
                            if let diag = player.bufferingDiagnostic {
                                Text(diag)
                                    .foregroundColor(Theme.textDim)
                                    .font(.caption2.monospaced())
                                    .lineLimit(2)
                            }
                        } else {
                            Text(song.artist)
                                .foregroundColor(Theme.textDim)
                                .font(.subheadline)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    if player.buffering {
                        ProgressView()
                            .tint(Theme.coral)
                            .font(.title3)
                    } else if player.bufferingError != nil, !player.isPlaying {
                        Button { player.retryCurrent() } label: {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(Theme.coral)
                                .font(.title3)
                        }
                    } else {
                        Button { player.toggle() } label: {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .foregroundColor(Theme.coral)
                                .font(.title3)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .sonariqGlass()
            }
            .padding(.horizontal)
        }
    }
}

/// Full now-playing screen: artwork, progress, transport, lyrics entry.
/// The layout follows the player style picked in Settings: the vinyl disc
/// (the default when nothing has been picked) or standard artwork.
struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerService
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage("playerStyle") private var playerStyle = PlayerStyle.defaultStyle.rawValue
    @StateObject private var paletteModel = ArtworkPaletteModel()
    /// Landscape vinyl only: false shows the synced lyrics in the side
    /// column (the default), true swaps in the queue.
    @State private var landscapeShowQueue = false
    /// Portrait vinyl only: true replaces the full player with the
    /// lyrics-only view (shrunk record at the top, lyrics filling the
    /// rest, all other player chrome gone).
    @State private var portraitShowLyrics = false
    /// Landscape vinyl only: in-progress scrub fraction on the seek
    /// line in the side column (nil when not scrubbing).
    @State private var landscapeScrubFraction: Double?

    private var isVinyl: Bool { playerStyle == PlayerStyle.vinyl.rawValue }

    var body: some View {
        NavigationStack {
            ZStack {
                if isVinyl, player.currentSong != nil {
                    // The vinyl style brings its own artwork-tinted backdrop.
                    VinylAmbientBackground(model: paletteModel)
                } else {
                    LiveThemeBackground()
                }
                if let song = player.currentSong {
                    if isVinyl {
                        vinylLayout(song: song)
                    } else {
                        standardLayout(song: song)
                    }
                } else {
                    Text("Nothing playing")
                        .foregroundColor(Theme.textDim)
                }
            }
            .navigationTitle("Now Playing")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let song = player.currentSong { paletteModel.load(for: song) }
            }
            .onChange(of: player.currentSong?.id) { _, _ in
                if let song = player.currentSong { paletteModel.load(for: song) }
            }
        }
    }

    // MARK: - Vinyl layout

    /// Vinyl composition: a big record centred horizontally in the
    /// upper-middle of the screen, occupying most of the width, then a
    /// bottom-centre stack of artist, title, and one horizontal transport
    /// row. Progress lives on the full ring around the record, so there
    /// is no straight slider in this style. In landscape the vinyl style
    /// switches to a dedicated turntable layout (see below); the standard
    /// style's landscape is untouched.
    private func vinylLayout(song: Song) -> some View {
        GeometryReader { geo in
            if geo.size.width > geo.size.height {
                vinylLandscapeLayout(song: song, geo: geo)
            } else if portraitShowLyrics {
                vinylLyricsOnlyLayout(song: song, geo: geo)
            } else {
                let discSize = min(geo.size.width * 0.94, geo.size.height * 0.62)
                VStack(spacing: 0) {
                    VinylDiscView(song: song)
                        .frame(width: discSize, height: discSize)
                        .padding(.top, 10)

                    Spacer(minLength: 8)

                    vinylHeader(song: song)

                    transportRow
                        .padding(.top, 16)

                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            portraitShowLyrics = true
                        }
                    } label: {
                        Label("Synced lyrics", systemImage: "text.quote")
                            .foregroundColor(Theme.cyan)
                            .font(.subheadline)
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    // MARK: - Vinyl lyrics-only layout (portrait)

    /// Lyrics-only view (portrait vinyl): ONLY the record, shrunk toward
    /// the top with its tonearm parked (it keeps spinning and a tap on
    /// its body still toggles play/pause), and the lyrics view filling
    /// the rest of the screen. The header, transport row and lyrics
    /// entry are not rendered at all while this is open. The way back
    /// is a floating close button over the record's top-right corner;
    /// tapping it restores the full player exactly as it was.
    private func vinylLyricsOnlyLayout(song: Song, geo: GeometryProxy) -> some View {
        let discSize = min(geo.size.width * 0.52, geo.size.height * 0.34)
        return VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                VinylDiscView(song: song, forceTonearmParked: true)
                    .frame(width: discSize, height: discSize)
                    .frame(maxWidth: .infinity)

                Button {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        portraitShowLyrics = false
                    }
                } label: {
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.system(size: 30))
                        .foregroundColor(Theme.cyan)
                        .background(Circle().fill(Theme.background.opacity(0.7)))
                }
                .accessibilityLabel("Hide lyrics")
                .padding(.top, 8)
                .padding(.trailing, 12)
            }
            .padding(.top, 6)

            // Reused as-is (word sync untouched); the clip keeps its
            // full-bleed background inside this area, as in landscape.
            LyricsView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .frame(width: geo.size.width, height: geo.size.height)
    }

    // MARK: - Vinyl landscape layout

    /// Dedicated landscape turntable layout (vinyl style only): the
    /// turntable scene takes the left ~55% with the record sized by the
    /// available height so it is never clipped, and the right ~45% is a
    /// column of header, lyrics (or the queue when swapped in), the
    /// transport row and a lyrics/queue actions row. On compact-height
    /// phones the header collapses while the lyrics are showing so they
    /// get the room, and the transport row is always visible without
    /// scrolling because the middle is the only flexible part.
    private func vinylLandscapeLayout(song: Song, geo: GeometryProxy) -> some View {
        let tablet = horizontalSizeClass == .regular
        let compactPhone = verticalSizeClass == .compact
        let hPad: CGFloat = tablet ? 28 : 14
        let vPad: CGFloat = tablet ? 20 : 10
        let leftWidth = geo.size.width * 0.55
        let discSide = max(min(geo.size.height - vPad * 2, leftWidth - hPad), 60)
        let headerCollapsed = compactPhone && !landscapeShowQueue

        return HStack(spacing: 0) {
            // No progress ring in landscape: progress lives on the seek
            // line in the right column's bottom block. The record keeps
            // its metal rim and tonearm, and tapping its body still
            // toggles play/pause.
            VinylDiscView(song: song, showProgressRing: false)
                .frame(width: discSide, height: discSide)
                .frame(width: leftWidth, height: geo.size.height)

            VStack(spacing: tablet ? 14 : 8) {
                if !headerCollapsed {
                    vinylHeader(song: song)
                }

                // The existing lyrics / queue views, reused as-is; the
                // clip keeps their full-bleed backgrounds inside the
                // column. Lyrics show by default, the queue takes their
                // place when open.
                Group {
                    if landscapeShowQueue {
                        QueueView()
                    } else {
                        LyricsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                landscapeSeekLine(song: song)

                transportRow

                HStack(spacing: 28) {
                    Button { landscapeShowQueue = false } label: {
                        Label("Lyrics", systemImage: "text.quote")
                    }
                    .foregroundColor(landscapeShowQueue ? Theme.textDim : Theme.cyan)
                    Button { landscapeShowQueue = true } label: {
                        Label("Queue", systemImage: "list.bullet")
                    }
                    .foregroundColor(landscapeShowQueue ? Theme.cyan : Theme.textDim)
                }
                .font(.subheadline)
            }
            .padding(.trailing, hPad)
            .padding(.vertical, vPad)
            .frame(width: geo.size.width * 0.45, height: geo.size.height)
        }
        .frame(width: geo.size.width, height: geo.size.height)
    }

    /// Landscape progress as a prominent emerald line in the bottom
    /// block of the right column: emerald filled portion and playhead,
    /// elapsed/total times below, fully seekable through the same seek
    /// path as the portrait ring (tap jumps, drag scrubs, release
    /// seeks). This replaces the ring around the landscape record.
    private func landscapeSeekLine(song: Song) -> some View {
        let fraction = song.duration > 0
            ? min(max(player.progress / song.duration, 0), 1) : 0
        let shown = landscapeScrubFraction ?? fraction
        return VStack(spacing: 4) {
            GeometryReader { lineGeo in
                let width = lineGeo.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.15))
                        .frame(height: 5)
                    Capsule()
                        .fill(Theme.emerald)
                        .frame(width: max(width * shown, 0), height: 5)
                    Circle()
                        .fill(Theme.emerald)
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                        .offset(x: min(max(width * shown - 6.5, 0), max(width - 13, 0)))
                }
                .frame(height: 16)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard width > 0 else { return }
                            landscapeScrubFraction = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { value in
                            guard width > 0 else { landscapeScrubFraction = nil; return }
                            let f = min(max(value.location.x / width, 0), 1)
                            player.seek(to: f * song.duration)
                            landscapeScrubFraction = nil
                        }
                )
            }
            .frame(height: 16)

            HStack {
                Text(Theme.formatTime(shown * song.duration))
                    .bold()
                    .foregroundColor(Theme.text)
                Spacer()
                Text(Theme.formatTime(song.duration))
                    .foregroundColor(Theme.textDim)
            }
            .font(.caption)
        }
    }

    /// Artist / title / buffering header shared by the portrait and
    /// landscape vinyl layouts.
    private func vinylHeader(song: Song) -> some View {
        VStack(spacing: 4) {
            Text(song.artist)
                .foregroundColor(Theme.textDim)
                .lineLimit(1)
            Text(song.title)
                .font(.title2).bold()
                .foregroundColor(Theme.text)
                .lineLimit(1)
            bufferingNote
        }
    }

    // MARK: - Standard layout

    private func standardLayout(song: Song) -> some View {
        VStack(spacing: 20) {
            ArtworkLarge(song: song)
                .padding(.top)

            VStack(spacing: 4) {
                Text(song.title)
                    .font(.title2).bold()
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text(song.artist)
                    .foregroundColor(Theme.textDim)
                    .lineLimit(1)
                bufferingNote
            }

            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { player.progress },
                        set: { player.seek(to: $0) }
                    ),
                    in: 0...max(song.duration, 1)
                )
                .tint(Theme.coral)
                HStack {
                    Text(Theme.formatTime(player.progress))
                    Spacer()
                    Text(Theme.formatTime(song.duration))
                }
                .font(.caption)
                .foregroundColor(Theme.textDim)
            }

            transportRow

            NavigationLink {
                LyricsView()
            } label: {
                Label("Synced lyrics", systemImage: "text.quote")
                    .foregroundColor(Theme.cyan)
            }

            Spacer()
        }
        .padding()
    }

    // MARK: - Shared pieces

    @ViewBuilder
    private var bufferingNote: some View {
        if player.buffering {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(Theme.coral)
                    .scaleEffect(0.8)
                Text("Loading stream…")
                    .foregroundColor(Theme.textDim)
                    .font(.caption)
            }
        } else if let err = player.bufferingError {
            VStack(spacing: 6) {
                Text(err)
                    .foregroundColor(Theme.coral)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                if let diag = player.bufferingDiagnostic {
                    Text(diag)
                        .foregroundColor(Theme.textDim)
                        .font(.caption2.monospaced())
                        .multilineTextAlignment(.center)
                }
                Button("Retry") { player.retryCurrent() }
                    .font(.caption.bold())
                    .foregroundColor(Theme.coral)
            }
        }
    }

    private var transportRow: some View {
        HStack(spacing: 44) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.title)
            }
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying
                      ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 64))
            }
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.title)
            }
        }
        .foregroundColor(Theme.text)
        .padding(.horizontal, 28)
        .padding(.vertical, 14)
        .sonariqGlassPill()
    }
}

/// Large artwork with a music-note fallback.
struct ArtworkLarge: View {
    let song: Song

    var body: some View {
        Group {
            if let art = song.artwork,
               let img = art.image(at: CGSize(width: 600, height: 600)) {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(1, contentMode: .fit)
            } else if song.remoteArtworkURL != nil {
                RemoteThumb(url: song.remoteArtworkURL, size: 320, cornerRadius: 16)
                    .aspectRatio(1, contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Theme.surface2)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 64))
                            .foregroundColor(Theme.coral)
                    )
            }
        }
        .cornerRadius(16)
        .shadow(radius: 12)
    }
}
