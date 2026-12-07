import SwiftUI
import UIKit

/// A stable (launch-independent) hash, so a topic always gets the same cover and cached photo.
func stableHash(_ text: String) -> UInt64 {
    var hash: UInt64 = 14695981039346656037
    for byte in text.lowercased().utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 1099511628211
    }
    return hash
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Colors and type. The look is editorial: flat ink, warm paper text, serif for voice, mono caps for metadata.
enum Theme {
    static var mode: ListenMode { ListenMode.current }
    static var accent: Color { mode.accent }
    static var ink: Color { mode.ink }
    static var paper: Color { mode.paper }
    static var backgroundBottom: Color { mode.ink }

    static func serif(_ size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let font = Font.system(size: size, weight: weight, design: .serif)
        return italic ? font.italic() : font
    }

    /// Small monospaced caps label, used for metadata.
    static func caps(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

extension View {
    /// Letter-spaced uppercase metadata style.
    func capsStyle(_ size: CGFloat = 11) -> some View {
        self.font(Theme.caps(size)).textCase(.uppercase).tracking(1.4)
    }
}

/// Static film grain over a screen, so flat colors feel printed instead of rendered.
struct Grain: View {
    private static let image: UIImage = {
        let size = 96
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            var generator = SeededGenerator(seed: 99)
            for x in 0..<size {
                for y in 0..<size {
                    let v = CGFloat.random(in: 0...1, using: &generator)
                    UIColor(white: v, alpha: 1).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()

    var opacity: Double = 0.07

    var body: some View {
        Image(uiImage: Self.image)
            .resizable(resizingMode: .tile)
            .blendMode(.overlay)
            .opacity(opacity)
            .allowsHitTesting(false)
            .ignoresSafeArea()
    }
}

/// Flat ink background for the whole app, tinted by mode, with grain.
struct InkBackground: View {
    var mode: ListenMode = ListenMode.current

    var body: some View {
        ZStack {
            mode.ink
            Grain()
        }
        .animation(.easeInOut(duration: 0.6), value: mode)
        .ignoresSafeArea()
    }
}
