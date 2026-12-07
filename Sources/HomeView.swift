import SwiftUI

struct HomeView: View {
    @AppStorage("listenMode") private var modeRaw = ""
    @AppStorage("voiceCode") private var voiceCode = VoiceOption.all[0].code
    @ObservedObject private var store = SessionStore.shared
    @State private var topic = ""
    /// nil = "Auto": the narrator suggests the length that suits the topic.
    @State private var minutes: Int? = nil
    @State private var selectedPreset: String?
    @State private var playerRequest: PlayerRequest?
    @State private var showCredits = false
    @State private var appeared = false
    @State private var placeholderIndex = 0
    @State private var placeholderShown = ""
    @StateObject private var voiceSetup = VoiceSetup()
    @StateObject private var sample = SampleRunner()
    @FocusState private var topicFocused: Bool
    @Namespace private var zoom
    @Namespace private var tabs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var mode: ListenMode { ListenMode(rawValue: modeRaw) ?? Self.modeForNow() }
    private var voice: VoiceOption { VoiceOption.all.first { $0.code == voiceCode } ?? VoiceOption.all[0] }
    private var trimmedTopic: String { topic.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Night time suggests Sleep, daytime suggests Walk.
    static func modeForNow() -> ListenMode {
        let hour = Calendar.current.component(.hour, from: Date())
        return (hour >= 21 || hour < 5) ? .sleep : (hour < 17 ? .walk : .unwind)
    }

    private var headline: [String] {
        switch mode {
        case .sleep: return ["Tell me something", "to fall asleep to."]
        case .unwind: return ["Let's settle into", "something quiet."]
        case .walk: return ["What are you", "curious about?"]
        }
    }

    private var greeting: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE"
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 5 ? "night" : hour < 12 ? "morning" : hour < 17 ? "afternoon" : hour < 21 ? "evening" : "night"
        return "\(f.string(from: Date())) \(part)"
    }

    private let examples = ["the Silk Road", "how bees make honey", "a night in a lighthouse", "Marie Curie",
                            "the Northern Lights", "the history of tea", "Venice", "how stars are born"]

    var body: some View {
        ZStack {
            InkBackground(mode: mode)
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    topBar.reveal(appeared, delay: 0)
                    titleBlock
                    modeTabs.reveal(appeared, delay: 0.25)
                    composer.reveal(appeared, delay: 0.32)
                    optionsRow.reveal(appeared, delay: 0.38)
                    if !voiceSetup.isInstalled { voiceCard.reveal(appeared, delay: 0.42) }
                    if !store.sessions.isEmpty { recents }
                    ForEach(Array(PresetLibrary.categories(for: mode).enumerated()), id: \.element.id) { index, category in
                        categorySection(category).reveal(appeared, delay: 0.46 + Double(index) * 0.05)
                    }
                    footer
                }
                .padding(.top, 8)
                .padding(.bottom, trimmedTopic.isEmpty ? 30 : 110)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !trimmedTopic.isEmpty { beginBar.transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: trimmedTopic.isEmpty)
        .sheet(isPresented: $showCredits) { CreditsView() }
        .fullScreenCover(item: $playerRequest) { request in
            PlayerView(request: request)
                .navigationTransition(.zoom(sourceID: request.sourceID, in: zoom))
        }
        .task {
            if modeRaw.isEmpty { modeRaw = Self.modeForNow().rawValue }
            ListenMode.current = mode
            withAnimation(.easeOut(duration: 0.9)) { appeared = true }
            await cyclePlaceholders()
        }
    }

    // MARK: Header

    private var topBar: some View {
        HStack {
            Text(greeting).capsStyle().foregroundStyle(mode.paper.opacity(0.55))
            Spacer()
            Button { showCredits = true } label: {
                Image(systemName: "info.circle").font(.system(size: 17, weight: .light))
                    .foregroundStyle(mode.paper.opacity(0.55))
            }
            .accessibilityLabel("Credits and licenses")
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(headline.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(Theme.serif(40, weight: .regular, italic: index == 1))
                    .foregroundStyle(index == 1 ? mode.accent : mode.paper)
                    .tracking(-0.8)
                    .reveal(appeared, delay: 0.08 + Double(index) * 0.1, offset: 18)
            }
        }
        .id(mode)
        .transition(.opacity)
        .padding(.horizontal, 24)
        .animation(.smooth(duration: 0.5), value: mode)
    }

    private var modeTabs: some View {
        HStack(spacing: 22) {
            ForEach(ListenMode.allCases) { item in
                let selected = item == mode
                Button {
                    guard !selected else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    ListenMode.current = item
                    withAnimation(.smooth(duration: 0.55)) {
                        modeRaw = item.rawValue
                        minutes = nil
                        selectedPreset = nil
                    }
                } label: {
                    VStack(spacing: 7) {
                        Text(item.title)
                            .font(Theme.serif(19, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? mode.paper : mode.paper.opacity(0.4))
                        ZStack {
                            Capsule().fill(.clear).frame(height: 2)
                            if selected {
                                Capsule().fill(mode.accent).frame(height: 2)
                                    .matchedGeometryEffect(id: "tab", in: tabs)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topLeading) {
                if topic.isEmpty {
                    Text(placeholderShown.isEmpty ? " " : placeholderShown)
                        .font(Theme.serif(26, italic: true))
                        .foregroundStyle(mode.paper.opacity(0.28))
                        .allowsHitTesting(false)
                }
                TextField("", text: $topic, axis: .vertical)
                    .font(Theme.serif(26))
                    .foregroundStyle(mode.paper)
                    .tint(mode.accent)
                    .lineLimit(1...4)
                    .focused($topicFocused)
                    .submitLabel(.done)
                    .onChange(of: topic) { _, new in
                        if let selected = selectedPreset,
                           PresetLibrary.allPresets.first(where: { $0.title == selected })?.topic != new {
                            selectedPreset = nil
                        }
                    }
            }
            Rectangle()
                .fill(topicFocused ? mode.accent : mode.paper.opacity(0.18))
                .frame(height: topicFocused ? 2 : 1)
                .animation(.easeOut(duration: 0.25), value: topicFocused)
            HStack {
                Button { surprise() } label: {
                    Label("Surprise me", systemImage: "dice").capsStyle(11)
                        .foregroundStyle(mode.accent)
                }
                .buttonStyle(.plain)
                Spacer()
                if !topic.isEmpty {
                    Button { withAnimation(.snappy) { topic = ""; selectedPreset = nil } } label: {
                        Text("Clear").capsStyle(11).foregroundStyle(mode.paper.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private var optionsRow: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(mode.durations, id: \.self) { value in
                    Button { withAnimation(.snappy) { minutes = value } } label: {
                        Label(value.map { "\($0) minutes" } ?? "Auto: narrator decides",
                              systemImage: minutes == value ? "checkmark" : "")
                    }
                }
            } label: { optionPill(title: "Length", value: minutes.map { "\($0) min" } ?? "Auto") }

            Menu {
                ForEach(VoiceOption.all) { option in
                    Button { voiceCode = option.code } label: {
                        Label("\(option.label) · \(option.detail)", systemImage: voice == option ? "checkmark" : "")
                    }
                }
            } label: { optionPill(title: "Voice", value: voice.label) }
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private func optionPill(title: String, value: String) -> some View {
        HStack(spacing: 8) {
            Text(title).capsStyle(10).foregroundStyle(mode.paper.opacity(0.45))
            Text(value).font(Theme.serif(16, weight: .medium)).foregroundStyle(mode.paper)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                .foregroundStyle(mode.paper.opacity(0.4))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(Capsule().strokeBorder(mode.paper.opacity(0.2), lineWidth: 1))
    }

    // MARK: Voice setup

    private var voiceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("One-time setup").capsStyle(10).foregroundStyle(mode.accent)
            Text("The voice lives on your phone.")
                .font(Theme.serif(20, weight: .medium)).foregroundStyle(mode.paper)
            Text("It is a 320 MB download, once. After that, narration needs no internet for your voice. Best on Wi-Fi.")
                .font(.footnote).foregroundStyle(mode.paper.opacity(0.6))
            if voiceSetup.isDownloading {
                ProgressView(value: voiceSetup.fraction).tint(mode.accent)
                    .animation(.easeOut, value: voiceSetup.fraction)
            } else {
                Button { voiceSetup.download() } label: {
                    Text(voiceSetup.failed ? "Try again" : "Download voice")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(mode.onAccent)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(mode.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(mode.paper.opacity(0.16), lineWidth: 1))
        .padding(.horizontal, 24)
    }

    // MARK: Shelves

    private var recents: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Listen again", count: store.sessions.count)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(store.sessions) { session in
                        CoverTile(seed: session.topic, title: session.title,
                                  subtitle: "\(session.mode.title) · \(session.minutes) min", mode: mode, selected: false) {
                            open(PlayerRequest(topic: session.topic, minutes: session.minutes, voice: voice.code,
                                               mode: session.mode, replay: session, sourceID: session.id.uuidString))
                        }
                        .matchedTransitionSource(id: session.id.uuidString, in: zoom)
                        .contextMenu {
                            Button(role: .destructive) { withAnimation { store.remove(session) } } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }

    private func categorySection(_ category: PresetCategory) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(category.name, count: category.presets.count)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(category.presets) { preset in
                        CoverTile(seed: preset.topic, title: preset.title, subtitle: preset.subtitle, mode: mode,
                                  selected: selectedPreset == preset.title) { select(preset) }
                            .matchedTransitionSource(id: preset.id, in: zoom)
                    }
                }
                .padding(.horizontal, 24)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private func sectionTitle(_ text: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(Theme.serif(24, weight: .medium)).foregroundStyle(mode.paper)
            Spacer()
            Text("\(count)").capsStyle(10).foregroundStyle(mode.paper.opacity(0.35))
        }
        .padding(.horizontal, 24)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text("Narration is written on your device by AI and can contain mistakes.")
                .font(.caption2).foregroundStyle(mode.paper.opacity(0.35))
                .multilineTextAlignment(.center)
            #if DEBUG
            Button("Debug: write 60 s sample (WAV)") {
                Task { await sample.run(topic: trimmedTopic.isEmpty ? "the history of lighthouses" : trimmedTopic, voice: voice.code) }
            }
            .font(.caption2).disabled(sample.running)
            #endif
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, 10)
    }

    // MARK: Begin

    private var beginBar: some View {
        Button {
            topicFocused = false
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            let id = selectedPreset.flatMap { name in PresetLibrary.allPresets.first { $0.title == name }?.id } ?? "begin"
            open(PlayerRequest(topic: trimmedTopic, minutes: minutes, voice: voice.code, mode: mode, replay: nil, sourceID: id))
        } label: {
            HStack {
                Text(mode.beginLabel).font(Theme.serif(20, weight: .semibold))
                Spacer()
                Text(minutes.map { "\($0) min" } ?? "Auto length").capsStyle(10).opacity(0.7)
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(mode.onAccent)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .background(mode.accent, in: RoundedRectangle(cornerRadius: 6))
            .matchedTransitionSource(id: "begin", in: zoom)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .padding(.top, 10)
        .background(mode.ink.opacity(0.92).blur(radius: 8).ignoresSafeArea())
    }

    // MARK: Actions

    private func open(_ request: PlayerRequest) {
        ListenMode.current = request.mode
        playerRequest = request
    }

    private func select(_ preset: Preset) {
        UISelectionFeedbackGenerator().selectionChanged()
        topicFocused = false
        withAnimation(.snappy) {
            topic = preset.topic
            selectedPreset = preset.title
        }
    }

    private func surprise() {
        guard let preset = PresetLibrary.allPresets(for: mode).randomElement() else { return }
        select(preset)
    }

    /// Types example topics into the empty field, one after another.
    private func cyclePlaceholders() async {
        guard !reduceMotion else { placeholderShown = examples[0]; return }
        while !Task.isCancelled {
            let text = examples[placeholderIndex % examples.count]
            for count in 0...text.count {
                guard topic.isEmpty else { break }
                placeholderShown = String(text.prefix(count))
                try? await Task.sleep(for: .milliseconds(55))
            }
            try? await Task.sleep(for: .seconds(1.8))
            for count in stride(from: text.count, through: 0, by: -1) {
                guard topic.isEmpty else { break }
                placeholderShown = String(text.prefix(count))
                try? await Task.sleep(for: .milliseconds(22))
            }
            placeholderIndex += 1
        }
    }
}

// MARK: - Pieces

struct PlayerRequest: Identifiable {
    let id = UUID()
    let topic: String
    let minutes: Int?
    let voice: String
    let mode: ListenMode
    let replay: SavedSession?
    let sourceID: String
}

/// A cover: generated art, title under it. Tilts and shrinks as it scrolls toward the edge.
struct CoverTile: View {
    let seed: String
    let title: String
    let subtitle: String
    let mode: ListenMode
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                CoverArt(seed: seed, animated: false)
                    .frame(width: 148, height: 186)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(mode.accent, lineWidth: selected ? 2.5 : 0))
                    .shadow(color: .black.opacity(0.4), radius: selected ? 14 : 6, y: selected ? 8 : 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Theme.serif(16, weight: .medium)).foregroundStyle(mode.paper)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(subtitle).capsStyle(9).foregroundStyle(mode.paper.opacity(0.45)).lineLimit(1)
                }
                .frame(width: 148, alignment: .leading)
            }
            .offset(y: selected ? -6 : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: selected)
        }
        .buttonStyle(PressableStyle())
        .scrollTransition(axis: .horizontal) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.55)
                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                .rotation3DEffect(.degrees(phase.value * -10), axis: (x: 0, y: 1, z: 0))
        }
        .accessibilityLabel("\(title). \(subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    /// Fades and slides a block in once, with a delay (used for the staggered entrance).
    func reveal(_ shown: Bool, delay: Double, offset: CGFloat = 14) -> some View {
        self.opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : offset)
            .animation(.easeOut(duration: 0.7).delay(delay), value: shown)
    }
}

/// Downloads the voice on purpose (from the Home screen) so the first session does not start with a 320 MB wait.
@MainActor
final class VoiceSetup: ObservableObject {
    @Published var isInstalled = TTSEngine.isInstalled
    @Published var isDownloading = false
    @Published var failed = false
    @Published var fraction = 0.0

    func download() {
        guard !isDownloading else { return }
        isDownloading = true
        failed = false
        Task {
            do {
                try await TTSEngine.shared.load { [weak self] value, _ in
                    Task { @MainActor in self?.fraction = max(0, min(1, value)) }
                }
                isInstalled = TTSEngine.isInstalled
            } catch {
                failed = true
            }
            isDownloading = false
        }
    }
}
