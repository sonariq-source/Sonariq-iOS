import SwiftUI
import Combine

/// Vinyl player style: a real record, centred in its frame and occupying
/// most of the width. The whole record — near-black grooved disc, light
/// sheen, and centre label — is drawn by the app and rotates as one layer
/// at 18 degrees per second while playing, coasting to a stop on pause.
/// The centre label is the track artwork at a real label proportion
/// (0.36 of the disc diameter); tracks without artwork get a designed
/// Sonariq label, so the record is never blank.
///
/// Progress is a full circular ring around the record, starting at
/// 12 o'clock, with a playhead dot; tapping or dragging along the ring
/// seeks. Elapsed and total times sit centred under the record. Reduce
/// Motion stops the spin (the coast still settles).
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
    /// Centre label diameter as a fraction of the disc diameter.
    private static let labelFraction: CGFloat = 0.36

    private var fraction: Double {
        guard song.duration > 0 else { return 0 }
        return min(max(player.progress / song.duration, 0), 1)
    }

    private var shownFraction: Double { scrubFraction ?? fraction }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            // Leave room under the ring for the time readout.
            let ringD = max(size - 46, 60)
            let discD = ringD - 26
            let center = CGPoint(x: geo.size.width / 2, y: (geo.size.height - 24) / 2)
            let ringR = ringD / 2

            ZStack {
                // The record: grooves, sheen and label rotate as one.
                record(diameter: discD)
                    .frame(width: discD, height: discD)
                    .rotationEffect(.degrees(angle))
                    .position(center)

                // Spindle hole, above the record.
                Circle()
                    .fill(Theme.background)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    .position(center)

                // Full progress ring around the record, from 12 o'clock.
                Circle()
                    .stroke(Color.white.opacity(0.15),
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: ringD, height: ringD)
                    .position(center)
                Circle()
                    .trim(from: 0, to: shownFraction)
                    .stroke(Theme.emerald,
                            style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: ringD, height: ringD)
                    .position(center)

                // Playhead dot on the ring.
                Circle()
                    .fill(Theme.emerald)
                    .frame(width: 11, height: 11)
                    .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                    .position(point(center: center, radius: ringR,
                                    topDegrees: 360 * shownFraction))

                // Elapsed / total under the record.
                HStack(spacing: 6) {
                    Text(Theme.formatTime(shownFraction * song.duration))
                        .bold()
                        .foregroundColor(Theme.text)
                    Text("/")
                        .foregroundColor(Theme.textDim)
                    Text(Theme.formatTime(song.duration))
                        .foregroundColor(Theme.textDim)
                }
                .font(.caption)
                .position(x: center.x, y: center.y + ringR + 18)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(ringSeekGesture(center: center, radius: ringR))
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

    // MARK: - Ring seek

    /// Point on a circle for an angle measured clockwise from 12 o'clock.
    private func point(center: CGPoint, radius: CGFloat, topDegrees: Double) -> CGPoint {
        let rad = topDegrees * .pi / 180
        return CGPoint(x: center.x + radius * CGFloat(sin(rad)),
                       y: center.y - radius * CGFloat(cos(rad)))
    }

    /// Converts a touch point to a ring fraction (0 at 12 o'clock,
    /// clockwise), or nil when the touch is far from the ring band.
    private func ringFraction(at location: CGPoint, center: CGPoint, radius: CGFloat) -> Double? {
        let dx = Double(location.x - center.x)
        let dy = Double(location.y - center.y)
        let dist = hypot(dx, dy)
        guard abs(dist - Double(radius)) <= 36 else { return nil }
        var deg = atan2(dx, -dy) * 180 / .pi
        if deg < 0 { deg += 360 }
        return deg / 360
    }

    private func ringSeekGesture(center: CGPoint, radius: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if let f = ringFraction(at: value.location, center: center, radius: radius) {
                    scrubFraction = f
                }
            }
            .onEnded { value in
                if let f = ringFraction(at: value.location, center: center, radius: radius)
                    ?? scrubFraction {
                    player.seek(to: f * song.duration)
                }
                scrubFraction = nil
            }
    }

    // MARK: - Record pieces

    /// The full record as one rotating layer: near-black disc, concentric
    /// grooves, a subtle sheen band, and the centre label.
    private func record(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(red: 0.04, green: 0.04, blue: 0.05))

            // Grooves: concentric rings across the band between the label
            // edge and the rim.
            ForEach(0..<13, id: \.self) { i in
                Circle()
                    .stroke(Color.white.opacity(i % 3 == 0 ? 0.10 : 0.06), lineWidth: 1)
                    .padding(5 + CGFloat(i) * diameter * 0.024)
            }

            // Sheen: a soft light band across the face, like a reflection
            // on the grooves. Rotates with the record.
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.13), Color.white.opacity(0.0),
                                 Color.white.opacity(0.0), Color.white.opacity(0.07)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )

            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 1.5)

            // Centre label at a real vinyl label proportion.
            label(diameter: diameter * Self.labelFraction)
                .frame(width: diameter * Self.labelFraction,
                       height: diameter * Self.labelFraction)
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
            fallbackLabel(diameter: diameter)
        }
    }

    /// Designed label for tracks with no artwork (or artwork that failed
    /// to load): emerald rings, simple waveform bars, and the Sonariq name
    /// on a deep green-black ground. The record is never blank.
    private func fallbackLabel(diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(red: 0.03, green: 0.10, blue: 0.08))
            Circle()
                .stroke(Theme.emerald, lineWidth: max(diameter * 0.02, 1.5))
                .padding(diameter * 0.03)
            Circle()
                .stroke(Theme.emerald.opacity(0.45), lineWidth: 1)
                .padding(diameter * 0.09)
            VStack(spacing: diameter * 0.05) {
                HStack(alignment: .center, spacing: diameter * 0.035) {
                    ForEach(Array([0.16, 0.30, 0.44, 0.30, 0.16].enumerated()), id: \.offset) { _, h in
                        RoundedRectangle(cornerRadius: diameter * 0.012)
                            .fill(Theme.emerald)
                            .frame(width: diameter * 0.045, height: diameter * h)
                    }
                }
                Text("Sonariq")
                    .font(.system(size: diameter * 0.115, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .aspectRatio(1, contentMode: .fill)
        .clipShape(Circle())
    }
}
