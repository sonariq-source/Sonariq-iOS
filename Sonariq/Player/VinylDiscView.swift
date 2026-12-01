import SwiftUI
import Combine

/// Vinyl player style: the artwork as a disc that spins while playing and
/// eases to a stop when paused, with the track progress as a ring around
/// it and a tonearm-style play indicator.
struct VinylDiscView: View {
    @EnvironmentObject var player: PlayerService
    let song: Song

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0
    @State private var lastTick: Date?

    private var fraction: Double {
        guard song.duration > 0 else { return 0 }
        return min(max(player.progress / song.duration, 0), 1)
    }

    var body: some View {
        ZStack {
            // Progress ring.
            Circle()
                .stroke(Theme.surface2, lineWidth: 5)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Theme.coral, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))

            // The disc itself.
            disc
                .padding(14)
                .rotationEffect(.degrees(angle))
        }
        .aspectRatio(1, contentMode: .fit)
        .onReceive(Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()) { now in
            spin(to: now)
        }
        .onAppear { lastTick = Date() }
    }

    private func spin(to now: Date) {
        defer { lastTick = now }
        guard player.isPlaying, !reduceMotion, let last = lastTick else { return }
        // One revolution every 6 seconds.
        angle += now.timeIntervalSince(last) * 60
        if angle >= 360 { angle.formTruncatingRemainder(dividingBy: 360) }
    }

    private var disc: some View {
        ZStack {
            Circle().fill(Color(red: 0.05, green: 0.05, blue: 0.07))
            // Grooves.
            ForEach(0..<5, id: \.self) { i in
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    .padding(CGFloat(10 + i * 9))
            }
            // Artwork label in the middle.
            artwork
                .clipShape(Circle())
                .padding(52)
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
                .padding(52)
            // Spindle hole.
            Circle()
                .fill(Theme.background)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 1))
        }
        .shadow(radius: 12)
    }

    @ViewBuilder
    private var artwork: some View {
        if let art = song.artwork,
           let img = art.image(at: CGSize(width: 400, height: 400)) {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
        } else if song.remoteArtworkURL != nil {
            RemoteThumb(url: song.remoteArtworkURL, size: 400, cornerRadius: 200)
                .aspectRatio(1, contentMode: .fill)
        } else {
            ZStack {
                Theme.surface2
                Image(systemName: "music.note")
                    .font(.system(size: 40))
                    .foregroundColor(Theme.coral)
            }
            .aspectRatio(1, contentMode: .fill)
        }
    }
}
