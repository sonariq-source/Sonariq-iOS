import SwiftUI
import Combine

/// Vinyl player style: a large grooved disc whose cover-art label spins
/// slowly while playing and coasts to a stop when paused. The grooves are
/// static; only the label rotates. Track progress runs as a curved arc
/// around the disc's rim, with the elapsed and total times at the arc's
/// ends, and dragging along the arc seeks.
///
/// Layout: the disc is sized by its container; Now Playing frames it
/// oversized and shifted toward the top-left so it reads as anchored to
/// that corner. Reduce Motion stops both the spin and the coast.
struct VinylDiscView: View {
    @EnvironmentObject var player: PlayerService
    let song: Song

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0
    @State private var speed: Double = 0 // degrees per second
    @State private var lastTick: Date?
    @State private var scrubFraction: Double?

    /// 3 revolutions per minute.
    private static let spinRate: Double = 18
    /// The arc starts at the bottom-left of the rim and sweeps 270 degrees
    /// over the top to the bottom-right.
    private static let arcStart: Double = 135
    private static let arcSweep: Double = 270

    private var fraction: Double {
        guard song.duration > 0 else { return 0 }
        return min(max(player.progress / song.duration, 0), 1)
    }

    private var shownFraction: Double { scrubFraction ?? fraction }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let discD = max(size - 44, 40)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let arcR = discD / 2 + 10

            ZStack {
                // Static grooved disc.
                disc(diameter: discD)
                    .frame(width: discD, height: discD)
                    .position(center)

                // Rotating cover-art label, 84% of the disc diameter.
                label(diameter: discD * 0.84)
                    .frame(width: discD * 0.84, height: discD * 0.84)
                    .rotationEffect(.degrees(angle))
                    .position(center)

                // Spindle hole, above the label.
                Circle()
                    .fill(Theme.background)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 1))
                    .position(center)

                // Progress arc around the rim.
                Circle()
                    .trim(from: 0, to: Self.arcSweep / 360)
                    .stroke(Theme.surface2.opacity(0.8),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(Self.arcStart))
                    .frame(width: arcR * 2, height: arcR * 2)
                    .position(center)
                Circle()
                    .trim(from: 0, to: (Self.arcSweep / 360) * shownFraction)
                    .stroke(Theme.coral,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(Self.arcStart))
                    .frame(width: arcR * 2, height: arcR * 2)
                    .position(center)

                // Elapsed / total at the arc's ends.
                Text(Theme.formatTime(shownFraction * song.duration))
                    .font(.caption).bold()
                    .foregroundColor(Theme.text)
                    .position(point(center: center, radius: arcR + 20, degrees: Self.arcStart))
                Text(Theme.formatTime(song.duration))
                    .font(.caption)
                    .foregroundColor(Theme.textDim)
                    .position(point(center: center, radius: arcR + 20,
                                       degrees: Self.arcStart + Self.arcSweep))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(arcSeekGesture(center: center, radius: arcR))
        }
        .aspectRatio(1, contentMode: .fit)
        .onReceive(Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()) { now in
            tick(to: now)
        }
        .onAppear { lastTick = Date() }
    }

    // MARK: - Spin with coast

    private func tick(to now: Date) {
        defer { lastTick = now }
        guard let last = lastTick else { return }
        let dt = min(now.timeIntervalSince(last), 0.1)
        let target = (player.isPlaying && !reduceMotion) ? Self.spinRate : 0
        if speed < target {
            speed = min(target, speed + 14 * dt)
        } else if speed > target {
            // Gentle deceleration: a playing disc coasts to a stop on pause
            // instead of freezing mid-turn.
            speed = max(target, speed - 8 * dt)
        }
        if speed > 0 {
            angle += speed * dt
            if angle >= 360 { angle.formTruncatingRemainder(dividingBy: 360) }
        }
    }

    // MARK: - Arc seek

    private func point(center: CGPoint, radius: CGFloat, degrees: Double) -> CGPoint {
        let rad = degrees * .pi / 180
        return CGPoint(x: center.x + radius * CGFloat(cos(rad)),
                       y: center.y + radius * CGFloat(sin(rad)))
    }

    /// Converts a touch point to an arc fraction, or nil when the touch is
    /// not near the rim band.
    private func arcFraction(at location: CGPoint, center: CGPoint, radius: CGFloat) -> Double? {
        let dx = Double(location.x - center.x)
        let dy = Double(location.y - center.y)
        let dist = hypot(dx, dy)
        guard abs(dist - Double(radius)) <= 30 else { return nil }
        var deg = atan2(dy, dx) * 180 / .pi
        if deg < 0 { deg += 360 }
        // Move into the arc's 135...405 range; touches in the bottom gap
        // clamp to the nearer end.
        if deg < Self.arcStart {
            deg = deg < 90 ? deg + 360 : Self.arcStart
        }
        return min(max((deg - Self.arcStart) / Self.arcSweep, 0), 1)
    }

    private func arcSeekGesture(center: CGPoint, radius: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if let f = arcFraction(at: value.location, center: center, radius: radius) {
                    scrubFraction = f
                }
            }
            .onEnded { value in
                if let f = arcFraction(at: value.location, center: center, radius: radius)
                    ?? scrubFraction {
                    player.seek(to: f * song.duration)
                }
                scrubFraction = nil
            }
    }

    // MARK: - Disc pieces

    private func disc(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(red: 0.05, green: 0.05, blue: 0.07))
            // Grooves: static concentric rings across the face; the label
            // covers the middle, so they read in the rim band.
            ForEach(0..<9, id: \.self) { i in
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    .padding(CGFloat(6 + i * 6))
            }
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.55), radius: 24, x: 0, y: 14)
    }

    @ViewBuilder
    private func label(diameter: CGFloat) -> some View {
        if let art = song.artwork,
           let img = art.image(at: CGSize(width: 500, height: 500)) {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
        } else if song.remoteArtworkURL != nil {
            RemoteThumb(url: song.remoteArtworkURL, size: diameter, cornerRadius: diameter / 2)
                .aspectRatio(1, contentMode: .fill)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
        } else {
            ZStack {
                Theme.surface2
                Image(systemName: "music.note")
                    .font(.system(size: 40))
                    .foregroundColor(Theme.coral)
            }
            .aspectRatio(1, contentMode: .fill)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
        }
    }
}
