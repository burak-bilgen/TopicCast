import SwiftUI

/// Why you are listening. Each mode changes pacing, writing style, colors and animation.
enum ListenMode: String, CaseIterable, Identifiable {
    case sleep, unwind, walk

    var id: String { rawValue }

    /// The mode the UI is currently showing. Read by `Theme` so every view picks up the palette.
    static var current: ListenMode = .sleep

    var title: String {
        switch self {
        case .sleep: return "Sleep"
        case .unwind: return "Unwind"
        case .walk: return "Walk"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .unwind: return "leaf.fill"
        case .walk: return "figure.walk"
        }
    }

    var tagline: String {
        switch self {
        case .sleep: return "Choose anything. I'll tell you about it, slowly, until you drift off."
        case .unwind: return "Choose anything. A calm, unhurried talk to settle your mind."
        case .walk: return "Choose anything. A good story to keep you company on the move."
        }
    }

    var prompt: String {
        switch self {
        case .sleep: return "What should I tell you about tonight?"
        case .unwind: return "What would you like to hear about?"
        case .walk: return "What are you curious about today?"
        }
    }

    var beginLabel: String {
        switch self {
        case .sleep: return "Begin"
        case .unwind: return "Settle in"
        case .walk: return "Start walking"
        }
    }

    // MARK: Length

    var durations: [Int?] {
        switch self {
        case .sleep: return [nil, 20, 30, 45, 60, 90]
        case .unwind: return [nil, 10, 20, 30, 45]
        case .walk: return [nil, 15, 30, 45, 60]
        }
    }

    var minutesRange: ClosedRange<Int> {
        switch self {
        case .sleep: return 20...90
        case .unwind: return 10...45
        case .walk: return 15...60
        }
    }

    // MARK: Audio pacing

    var startRate: Float { self == .walk ? 1.04 : (self == .unwind ? 0.95 : 0.92) }
    var endRate: Float { self == .walk ? 1.04 : (self == .unwind ? 0.86 : 0.72) }
    var fadeSeconds: TimeInterval { self == .walk ? 0 : (self == .unwind ? 25 : 90) }
    var pauseBase: TimeInterval { self == .walk ? 0.3 : (self == .unwind ? 0.7 : 0.8) }
    var pauseGrowth: TimeInterval { self == .walk ? 0 : (self == .unwind ? 0.6 : 1.6) }
    /// The screen darkens as the session goes on (sleep only).
    var darkensOverTime: Bool { self == .sleep }

    // MARK: Writing

    /// Voice and style for the narrator model.
    var narratorStyle: String {
        switch self {
        case .sleep:
            return """
            You are a calm documentary narrator speaking to an adult who is falling asleep.
            Warm, patient, unhurried. Medium-length sentences that are easy to follow by ear.
            """
        case .unwind:
            return """
            You are a gentle, thoughtful narrator speaking to an adult who wants to relax and let their mind settle.
            Warm and steady. Clear, medium-length sentences, calm but awake.
            """
        case .walk:
            return """
            You are a friendly, curious storyteller speaking to an adult who is out walking and listening on headphones.
            Natural, engaging and clear, like a good podcast host. Short to medium sentences, light energy, a little warmth and wonder.
            """
        }
    }

    /// Extra style for improvised (unsourced) writing.
    var writerTone: String {
        switch self {
        case .sleep:
            return "Avoid anything exciting, frightening, urgent or dramatic. Never end with a cliffhanger."
        case .unwind:
            return "Keep it peaceful and reflective. Nothing urgent or frightening."
        case .walk:
            return "It may be lively and curious, with small surprises, but stay friendly and never frightening or graphic."
        }
    }

    var planPurpose: String {
        switch self {
        case .sleep: return "calm bedtime narrations for adults"
        case .unwind: return "calm, relaxing talks for adults"
        case .walk: return "engaging audio stories for adults to listen to while walking"
        }
    }

    func welcome(topic: String) -> [String] {
        switch self {
        case .sleep:
            return ["Let your shoulders soften, and let your breathing slow.",
                    "There is nothing you need to do, and nowhere you need to be.",
                    "Tonight, we will talk about \(topic).",
                    "Listen if you like, or let your mind drift. Either is fine."]
        case .unwind:
            return ["Take a slow breath in, and let it out.",
                    "For a little while, there is nothing to solve.",
                    "Let's spend some time with \(topic)."]
        case .walk:
            return ["Alright, let's go.",
                    "Find your pace, and let the world roll by.",
                    "Today, we are going to explore \(topic)."]
        }
    }

    // MARK: Look

    /// One muted accent per mode: moonlight butter, sage, terracotta.
    var accent: Color {
        switch self {
        case .sleep: return Color(red: 0.91, green: 0.85, blue: 0.66)
        case .unwind: return Color(red: 0.66, green: 0.77, blue: 0.63)
        case .walk: return Color(red: 0.94, green: 0.54, blue: 0.37)
        }
    }

    /// Flat ink background, a different tint per mode.
    var ink: Color {
        switch self {
        case .sleep: return Color(red: 0.045, green: 0.06, blue: 0.08)
        case .unwind: return Color(red: 0.05, green: 0.075, blue: 0.065)
        case .walk: return Color(red: 0.085, green: 0.065, blue: 0.055)
        }
    }

    var backgroundTop: Color { ink }
    var backgroundBottom: Color { ink }

    /// Warm off-white for text on ink.
    var paper: Color { Color(red: 0.93, green: 0.91, blue: 0.85) }

    /// Text on top of the accent color.
    var onAccent: Color { ink }

    /// Short label such as "NIGHT" for small caps metadata.
    var caps: String { title.uppercased() }
}
