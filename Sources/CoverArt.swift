import SwiftUI

/// Generated cover art, one of a kind per topic. Free, offline, and always available.
/// Three compositions (hills, contours, tides) in eight palettes, all picked from the topic's hash.
struct CoverPalette {
    let skyTop: Color, skyBottom: Color, sun: Color
    let layers: [Color]

    private static func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }

    static let all: [CoverPalette] = [
        CoverPalette(skyTop: c(23, 42, 48), skyBottom: c(214, 150, 84), sun: c(247, 214, 150),
                     layers: [c(150, 96, 62), c(88, 70, 56), c(44, 52, 50), c(20, 30, 32)]),   // ochre dusk
        CoverPalette(skyTop: c(30, 34, 58), skyBottom: c(226, 128, 108), sun: c(255, 226, 190),
                     layers: [c(150, 84, 90), c(96, 62, 82), c(52, 42, 66), c(24, 22, 40)]),    // rose dusk
        CoverPalette(skyTop: c(205, 214, 190), skyBottom: c(240, 232, 208), sun: c(250, 244, 226),
                     layers: [c(156, 178, 142), c(104, 138, 112), c(62, 94, 82), c(28, 52, 50)]), // sage morning
        CoverPalette(skyTop: c(14, 24, 44), skyBottom: c(58, 92, 120), sun: c(232, 236, 220),
                     layers: [c(44, 76, 100), c(30, 56, 82), c(18, 36, 60), c(9, 20, 36)]),      // moonlit sea
        CoverPalette(skyTop: c(236, 196, 150), skyBottom: c(248, 226, 190), sun: c(238, 120, 78),
                     layers: [c(210, 140, 96), c(168, 98, 76), c(110, 66, 62), c(58, 38, 48)]),  // sand and rust
        CoverPalette(skyTop: c(18, 20, 24), skyBottom: c(60, 56, 50), sun: c(222, 190, 112),
                     layers: [c(96, 84, 64), c(64, 58, 48), c(38, 36, 34), c(16, 16, 18)]),      // charcoal and gold
        CoverPalette(skyTop: c(52, 36, 62), skyBottom: c(236, 160, 130), sun: c(255, 218, 178),
                     layers: [c(168, 98, 112), c(116, 70, 100), c(72, 46, 80), c(34, 24, 50)]),  // plum and peach
        CoverPalette(skyTop: c(20, 52, 52), skyBottom: c(150, 196, 170), sun: c(236, 240, 206),
                     layers: [c(86, 146, 124), c(52, 108, 98), c(30, 70, 70), c(14, 38, 42)])   // deep green
    ]
}

struct CoverArt: View {
    let seed: String
    var animated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hash: UInt64 { stableHash(seed) }
    private var palette: CoverPalette { CoverPalette.all[Int(hash % UInt64(CoverPalette.all.count))] }
    private var style: Int { Int((hash / 8) % 3) }

    var body: some View {
        GeometryReader { geo in
            if animated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                    canvas(size: geo.size, time: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(size: geo.size, time: 0)
            }
        }
        .overlay(Grain(opacity: 0.10))
        .clipped()
        .accessibilityHidden(true)
    }

    private func canvas(size: CGSize, time: Double) -> some View {
        Canvas { ctx, size in
            var rng = SeededGenerator(seed: hash)
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .linearGradient(Gradient(colors: [palette.skyTop, palette.skyBottom]),
                                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.75)))
            switch style {
            case 0: hills(&ctx, size, time, &rng)
            case 1: contours(&ctx, size, time, &rng)
            default: tides(&ctx, size, time, &rng)
            }
        }
    }

    // MARK: Compositions

    private func sun(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        let glow = CGRect(x: center.x - radius * 2.6, y: center.y - radius * 2.6, width: radius * 5.2, height: radius * 5.2)
        ctx.fill(Path(ellipseIn: glow), with: .radialGradient(Gradient(colors: [palette.sun.opacity(0.35), .clear]),
                                                              center: center, startRadius: 0, endRadius: radius * 2.6))
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                 with: .color(palette.sun))
    }

    /// Layered hills with a sun or moon; the layers drift by tiny, different amounts.
    private func hills(_ ctx: inout GraphicsContext, _ size: CGSize, _ time: Double, _ rng: inout SeededGenerator) {
        let sunCenter = CGPoint(x: size.width * .random(in: 0.25...0.75, using: &rng), y: size.height * .random(in: 0.22...0.42, using: &rng))
        sun(&ctx, center: sunCenter, radius: size.width * .random(in: 0.09...0.15, using: &rng))
        for (i, color) in palette.layers.enumerated() {
            let k = CGFloat(i)
            let base = size.height * (0.46 + 0.14 * k)
            let amp = size.height * (0.07 - 0.008 * k)
            let f1 = Double.random(in: 1.2...2.4, using: &rng), f2 = Double.random(in: 2.6...4.6, using: &rng)
            let p1 = Double.random(in: 0...6.28, using: &rng), p2 = Double.random(in: 0...6.28, using: &rng)
            let drift = time * 0.03 * Double(i + 1)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            var x: CGFloat = 0
            while x <= size.width + 4 {
                let u = Double(x / size.width) * .pi
                let y = base + amp * CGFloat(sin(u * f1 + p1 + drift) * 0.7 + sin(u * f2 + p2 - drift * 1.3) * 0.3)
                path.addLine(to: CGPoint(x: x, y: y))
                x += 4
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            ctx.fill(path, with: .color(color))
        }
    }

    /// Concentric wavering rings, like a topographic map or a growth-ring cross section.
    private func contours(_ ctx: inout GraphicsContext, _ size: CGSize, _ time: Double, _ rng: inout SeededGenerator) {
        let center = CGPoint(x: size.width * .random(in: 0.35...0.65, using: &rng), y: size.height * .random(in: 0.38...0.58, using: &rng))
        let rings = 15
        let lobes = Int.random(in: 3...6, using: &rng)
        let phase = Double.random(in: 0...6.28, using: &rng)
        let maxR = max(size.width, size.height) * 0.78
        for i in (0..<rings).reversed() {
            let t = CGFloat(i) / CGFloat(rings)
            var path = Path()
            let steps = 90
            for s in 0...steps {
                let a = Double(s) / Double(steps) * 2 * .pi
                let wobble = 1 + 0.10 * (1 - Double(t)) * sin(Double(lobes) * a + phase + time * 0.05 * (1 + Double(t)))
                let r = maxR * t * CGFloat(wobble)
                let point = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r * 0.82)
                s == 0 ? path.move(to: point) : path.addLine(to: point)
            }
            path.closeSubpath()
            let tone = palette.layers[min(palette.layers.count - 1, Int(t * Double(palette.layers.count)))]
            ctx.fill(path, with: .color(tone.opacity(0.55)))
            ctx.stroke(path, with: .color(palette.sun.opacity(0.18 + 0.2 * (1 - Double(t)))), lineWidth: 1)
        }
        sun(&ctx, center: center, radius: size.width * 0.07)
    }

    /// Horizontal bands of water under a low moon, with its broken reflection.
    private func tides(_ ctx: inout GraphicsContext, _ size: CGSize, _ time: Double, _ rng: inout SeededGenerator) {
        let horizon = size.height * .random(in: 0.48...0.6, using: &rng)
        let moonX = size.width * .random(in: 0.3...0.7, using: &rng)
        let radius = size.width * .random(in: 0.1...0.16, using: &rng)
        sun(&ctx, center: CGPoint(x: moonX, y: horizon - radius * 1.6), radius: radius)
        let bands = 18
        for i in 0..<bands {
            let t = CGFloat(i) / CGFloat(bands)
            let y = horizon + (size.height - horizon) * pow(t, 1.5)
            let height = max(2, (size.height - horizon) * (0.02 + 0.07 * t))
            let color = palette.layers[min(palette.layers.count - 1, Int(t * 4))]
            ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: height + 1)), with: .color(color))
            let wave = CGFloat(sin(time * 0.4 + Double(i) * 1.7)) * 3 * t
            let reflectionWidth = radius * 2 * (1 - t * 0.6) * (0.6 + 0.4 * CGFloat(abs(sin(Double(i) * 2.3))))
            ctx.fill(Path(CGRect(x: moonX - reflectionWidth / 2 + wave, y: y + height * 0.2, width: reflectionWidth, height: max(1.5, height * 0.4))),
                     with: .color(palette.sun.opacity(0.55 * Double(1 - t))))
        }
        // The far land line.
        ctx.fill(Path(CGRect(x: 0, y: horizon - 1, width: size.width, height: 2)), with: .color(palette.layers[0].opacity(0.8)))
    }
}
