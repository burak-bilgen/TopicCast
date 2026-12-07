import SwiftUI

@main
struct SleepNarratorApp: App {
    @StateObject private var sample = SampleRunner()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(.dark)
                .task {
                    // `simctl launch ... -sampleWAV` runs the debug sample without touching the UI.
                    if ProcessInfo.processInfo.arguments.contains("-sampleText") {
                        let topics = ["the slow decline of the Western Roman Empire",
                                      "a small wooden cabin in a snowy pine forest",
                                      "how a potter shapes, glazes and fires clay, step by step",
                                      "the Nile river and everyday life in ancient Egypt"]
                        for (n, topic) in topics.enumerated() {
                            await sample.dumpText(topic: topic, fileName: "text-\(n).txt")
                        }
                    }
                    if ProcessInfo.processInfo.arguments.contains("-sampleWAV") {
                        await sample.run(topic: "the slow decline of the Western Roman Empire", voice: "af_heart")
                    }
                }
        }
    }
}
