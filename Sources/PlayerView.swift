import SwiftUI

/// Wrapper so "Try again" can rebuild the whole screen (fresh controller).
struct PlayerView: View {
    let request: PlayerRequest
    @State private var attempt = 0

    var body: some View {
        PlayerScreen(request: request, retry: { attempt += 1 })
            .id(attempt)
    }
}

private struct PlayerScreen: View {
    let request: PlayerRequest
    let retry: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var controller = SessionController()
    @State private var controlsVisible = true
    @State private var interaction = 0
    @State private var showText = true

    private var mode: ListenMode { request.mode }
    private var topic: String { request.topic }

    private var progress: Double {
        controller.targetSeconds > 0 ? min(1, controller.elapsed / controller.targetSeconds) : 0
    }
    private var isPlaying: Bool { controller.phase == .playing }
    private var hideChrome: Bool { isPlaying && !controlsVisible }

    var body: some View {
        ZStack {
            backdrop
            VStack(spacing: 0) {
                header
                content
                footer
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { revealControls() }
        .task {
            ListenMode.current = mode
            controller.start(topic: topic, minutesOverride: request.minutes, voice: request.voice,
                             mode: mode, replay: request.replay)
        }
        .task(id: interaction) {
            guard isPlaying else { return }
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 1.6)) { controlsVisible = false }
        }
        .onChange(of: controller.phase) { _, _ in revealControls() }
        .onDisappear { controller.stop() }
        .statusBarHidden(hideChrome)
        .preferredColorScheme(.dark)
    }

    private func revealControls() {
        withAnimation(.easeOut(duration: 0.4)) { controlsVisible = true }
        interaction += 1
    }

    // MARK: Backdrop

    private var preparedCount: Int {
        [controller.prep.plan, controller.prep.sources, controller.prep.voice, controller.prep.words].filter { $0 }.count
    }

    private var backdrop: some View {
        let darkness: Double = {
            switch controller.phase {
            case .playing: return mode.darkensOverTime ? 0.5 + 0.4 * progress : 0.56
            case .finished: return 0.85
            default: return 0.5
            }
        }()
        return ZStack {
            mode.ink
            CoverArt(seed: topic, animated: true)
                .blur(radius: controller.phase == .preparing ? CGFloat(4 - preparedCount) * 7 : 0)
                .animation(.easeOut(duration: 1.2), value: preparedCount)
            if let photo = controller.photo {
                KenBurnsImage(image: photo, moves: !reduceMotion)
                    .transition(.opacity)
            }
            Color.black.opacity(darkness).animation(.linear(duration: 1), value: darkness)
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.25), .black.opacity(0.45), .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
            Grain(opacity: 0.08)
        }
        .ignoresSafeArea()
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(mode.title)\(controller.sectionTitle.isEmpty || !isPlaying ? "" : " · \(controller.sectionTitle)")")
                    .capsStyle(10)
                    .foregroundStyle(mode.paper.opacity(0.6))
                    .lineLimit(1)
                    .id(controller.sectionTitle)
                    .transition(.opacity)
                Spacer()
                Button {
                    controller.stop()
                    dismiss()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(mode.paper.opacity(0.8))
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel(isDone ? "Close" : "End session")
            }
            if let plan = controller.plan {
                Text(plan.title)
                    .font(Theme.serif(26, weight: .medium))
                    .foregroundStyle(mode.paper)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .frame(minHeight: 70, alignment: .top)
        .opacity(hideChrome ? 0.25 : 1)
        .animation(.easeInOut(duration: 0.8), value: controller.sectionTitle)
        .animation(.easeOut(duration: 0.6), value: controller.plan?.title)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch controller.phase {
        case .idle, .preparing:
            preparingView.transition(.opacity)
        case .playing:
            if showText {
                LyricsView(lines: controller.lines, current: controller.currentLine, mode: mode)
                    .transition(.opacity)
            } else {
                Spacer().overlay(
                    Text("Listening")
                        .font(Theme.serif(22, italic: true))
                        .foregroundStyle(mode.paper.opacity(0.5))
                )
            }
        case .finished:
            finishedView.transition(.opacity)
        case .failed(let message):
            failedView(message).transition(.opacity)
        }
    }

    private var preparingView: some View {
        VStack(alignment: .leading, spacing: 26) {
            Spacer()
            Text(topic)
                .font(Theme.serif(34, italic: true))
                .foregroundStyle(mode.paper)
                .lineLimit(4)
            VStack(alignment: .leading, spacing: 16) {
                StepRow(title: request.replay == nil ? "Planning the session" : "Opening your saved session",
                        done: controller.prep.plan, active: !controller.prep.plan, mode: mode)
                StepRow(title: request.replay == nil ? "Finding real sources" : "Text from your library",
                        done: controller.prep.sources, active: controller.prep.plan && !controller.prep.sources, mode: mode)
                StepRow(title: voiceTitle, done: controller.prep.voice, active: !controller.prep.voice, mode: mode,
                        fraction: (controller.downloadFraction > 0 && controller.downloadFraction < 1) ? controller.downloadFraction : nil)
                StepRow(title: "First words", done: controller.prep.words,
                        active: controller.prep.voice && controller.prep.sources && !controller.prep.words, mode: mode)
            }
            if !controller.status.isEmpty {
                Text(controller.status).font(.footnote).foregroundStyle(mode.paper.opacity(0.5))
                    .contentTransition(.opacity)
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .leading)
    }

    private var voiceTitle: String {
        if controller.downloadFraction > 0, controller.downloadFraction < 1, !TTSEngine.isInstalled {
            return "Downloading the voice, once"
        }
        return "Waking the voice"
    }

    private var finishedView: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text(mode == .sleep ? "Goodnight." : (mode == .walk ? "That's the end of the road." : "Well done."))
                .font(Theme.serif(44, italic: true))
                .foregroundStyle(mode.accent)
            HStack(spacing: 28) {
                stat(value: max(1, Int((controller.elapsed / 60).rounded())), label: "minutes")
                stat(value: controller.chapterCount, label: "chapters")
            }
            if let plan = controller.plan, plan.isGrounded {
                Text("Retold from Wikipedia: \(plan.sources.joined(separator: ", ")). Text under CC BY-SA 4.0.")
                    .font(.caption).foregroundStyle(mode.paper.opacity(0.5))
            }
            Text("Saved to Listen again on the home screen.")
                .font(.caption).foregroundStyle(mode.paper.opacity(0.4))
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .leading)
    }

    private func stat(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            CountUp(target: value).font(Theme.serif(36)).foregroundStyle(mode.paper)
            Text(label).capsStyle(10).foregroundStyle(mode.paper.opacity(0.5))
        }
    }

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            Text("That didn't work.").font(Theme.serif(32, italic: true)).foregroundStyle(mode.paper)
            Text(message).font(.subheadline).foregroundStyle(mode.paper.opacity(0.7))
            HStack(spacing: 12) {
                Button(action: retry) {
                    Text("Try again").font(.subheadline.weight(.semibold)).foregroundStyle(mode.onAccent)
                        .padding(.horizontal, 20).padding(.vertical, 11)
                        .background(mode.accent, in: Capsule())
                }
                if message.contains("Apple Intelligence"), let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url).font(.subheadline).foregroundStyle(mode.accent)
                }
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 14) {
            if isPlaying {
                VStack(spacing: 8) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(mode.paper.opacity(0.18)).frame(height: 2)
                            Rectangle().fill(mode.accent).frame(width: geo.size.width * progress, height: 2)
                        }
                    }
                    .frame(height: 2)
                    HStack {
                        Text(timeString(controller.elapsed))
                        Spacer()
                        Text("-" + timeString(max(0, controller.targetSeconds - controller.elapsed)))
                    }
                    .font(Theme.caps(10)).foregroundStyle(mode.paper.opacity(0.55))
                }
                .padding(.horizontal, 24)

                HStack {
                    Menu {
                        ForEach([Float(0.85), 1.0, 1.15, 1.3], id: \.self) { value in
                            Button { controller.setSpeed(value); revealControls() } label: {
                                Label(speedLabel(value), systemImage: controller.speed == value ? "checkmark" : "")
                            }
                        }
                    } label: {
                        Text(speedLabel(controller.speed)).capsStyle(11)
                            .foregroundStyle(mode.paper.opacity(0.85))
                            .frame(width: 64, height: 40)
                            .overlay(Capsule().strokeBorder(mode.paper.opacity(0.3), lineWidth: 1))
                    }
                    Spacer()
                    Button {
                        controller.togglePause()
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        revealControls()
                    } label: {
                        Image(systemName: controller.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(mode.onAccent)
                            .frame(width: 74, height: 74)
                            .background(mode.accent, in: Circle())
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(controller.isPaused ? "Resume" : "Pause")
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.5)) { showText.toggle() }
                        revealControls()
                    } label: {
                        Image(systemName: showText ? "text.alignleft" : "text.alignleft")
                            .font(.system(size: 17))
                            .foregroundStyle(showText ? mode.accent : mode.paper.opacity(0.6))
                            .frame(width: 64, height: 40)
                            .overlay(Capsule().strokeBorder(showText ? mode.accent : mode.paper.opacity(0.3), lineWidth: 1))
                    }
                    .accessibilityLabel(showText ? "Hide text" : "Show text")
                }
                .padding(.horizontal, 24)
            }

            if isDone {
                Button { dismiss() } label: {
                    Text("Done").font(Theme.serif(20, weight: .semibold)).foregroundStyle(mode.onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(mode.accent, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(PressableStyle())
                .padding(.horizontal, 20)
            }

            credit
        }
        .padding(.bottom, 14)
        .opacity(hideChrome ? 0 : 1)
        .allowsHitTesting(!hideChrome)
    }

    @ViewBuilder
    private var credit: some View {
        let parts = [controller.photoCredit,
                     (controller.plan?.isGrounded == true && !isDone)
                        ? "Based on Wikipedia: \((controller.plan?.sources ?? []).prefix(2).joined(separator: ", ")) · CC BY-SA 4.0" : ""]
            .filter { !$0.isEmpty }
        if !parts.isEmpty {
            VStack(spacing: 2) {
                ForEach(parts, id: \.self) { Text($0).lineLimit(1) }
            }
            .font(.system(size: 9)).foregroundStyle(mode.paper.opacity(0.35))
            .padding(.horizontal, 24)
        }
    }

    private var isDone: Bool {
        switch controller.phase {
        case .finished, .failed: return true
        default: return false
        }
    }

    private func speedLabel(_ value: Float) -> String { value == 1 ? "1×" : String(format: "%.2g×", value) }

    private func timeString(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return total >= 3600 ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
                             : String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Pieces

/// One line of the preparation checklist: a ring that spins, then a check that draws itself.
private struct StepRow: View {
    let title: String
    let done: Bool
    let active: Bool
    let mode: ListenMode
    var fraction: Double? = nil

    @State private var spin = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().strokeBorder(mode.paper.opacity(done ? 0 : 0.2), lineWidth: 1.5)
                if active && !done {
                    Circle().trim(from: 0, to: fraction ?? 0.28)
                        .stroke(mode.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(fraction == nil && spin ? 360 : -90))
                        .animation(fraction == nil ? .linear(duration: 1.1).repeatForever(autoreverses: false) : .easeOut, value: spin)
                }
                if done {
                    Circle().fill(mode.accent)
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(mode.onAccent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 24, height: 24)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: done)
            Text(title)
                .font(Theme.serif(18))
                .foregroundStyle(mode.paper.opacity(done ? 0.5 : (active ? 1 : 0.35)))
                .animation(.easeOut(duration: 0.4), value: done)
            if let fraction {
                Text("\(Int(fraction * 100))%").font(Theme.caps(11)).foregroundStyle(mode.accent)
            }
        }
        .onAppear { spin = true }
    }
}

/// A number that counts up from zero when it appears.
private struct CountUp: View {
    let target: Int
    @State private var value = 0

    var body: some View {
        Text("\(value)")
            .contentTransition(.numericText(value: Double(value)))
            .task {
                for step in 1...max(target, 1) where target > 0 {
                    try? await Task.sleep(for: .milliseconds(max(20, 700 / max(target, 1))))
                    withAnimation { value = min(step, target) }
                }
            }
    }
}

/// Synchronized lyrics: left-aligned serif; the sentence being spoken is bright, the rest recede.
struct LyricsView: View {
    let lines: [String]
    let current: Int
    let mode: ListenMode

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: geo.size.height * 0.34)
                        ForEach(lines.indices, id: \.self) { index in
                            let distance = index - current
                            Text(lines[index])
                                .font(Theme.serif(26, weight: .medium))
                                .lineSpacing(6)
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(mode.paper)
                                .opacity(Self.opacity(distance: distance))
                                .blur(radius: min(CGFloat(abs(distance)) * 0.9, 3))
                                .scaleEffect(distance == 0 ? 1 : 0.9, anchor: .leading)
                                .offset(y: distance == 0 ? 0 : (distance > 0 ? 6 : -6))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .animation(.spring(response: 0.9, dampingFraction: 0.9), value: current)
                                .id(index)
                        }
                        Color.clear.frame(height: geo.size.height * 0.34)
                    }
                    .padding(.horizontal, 24)
                }
                .scrollDisabled(true)
                .onChange(of: current) { _, new in
                    withAnimation(.spring(response: 1.1, dampingFraction: 0.9)) { proxy.scrollTo(new, anchor: .center) }
                }
                .onAppear { proxy.scrollTo(current, anchor: .center) }
            }
        }
        .mask(
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                   .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.indices.contains(current) ? lines[current] : "")
    }

    private static func opacity(distance: Int) -> Double {
        switch distance {
        case 0: return 1
        case 1: return 0.42
        case 2: return 0.22
        case -1: return 0.28
        case -2: return 0.12
        default: return 0.06
        }
    }
}

/// A photo that drifts and zooms very slowly (Ken Burns), so the screen feels alive but never busy.
struct KenBurnsImage: View {
    let image: UIImage
    var moves = true
    @State private var zoomed = false

    var body: some View {
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(zoomed ? 1.16 : 1.0)
                .offset(x: zoomed ? -14 : 14, y: zoomed ? 8 : -8)
                .clipped()
                .opacity(0.8)
        }
        .ignoresSafeArea()
        .onAppear {
            guard moves else { return }
            withAnimation(.easeInOut(duration: 45).repeatForever(autoreverses: true)) { zoomed = true }
        }
    }
}
