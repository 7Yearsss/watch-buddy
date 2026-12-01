import PulselingKit
import SwiftUI
import WatchKit

/// 表冠小游戏 (docs/design/12): once a day, ten seconds. Fruit falls; turn the crown (or drag) to move the pet under
/// it. The bar on top runs out, the count ticks up, every catch is a tap on the wrist.
struct WatchCatch: View {
    struct Outcome {
        let itemName: String?
        let growth: Int
        let best: Bool
    }

    private struct Fruit: Identifiable {
        let id: Int
        let x: Double
        let born: Double
        let speed: Double
        let face: String
    }

    let look: PetFigure.Look
    let best: Int
    /** Friends' best rounds, to line up against when it's over. */
    var rivals: [Rival] = []
    let play: (Int) async -> Outcome?

    struct Rival: Identifiable {
        let id: String
        let look: PetFigure.Look
        let best: Int
    }

    private enum Stage { case ready, playing, done }
    @State private var stage = Stage.ready
    @State private var crown = 0.5
    @State private var fruits: [Fruit] = []
    @State private var caught = 0
    @State private var t = 0.0
    @State private var outcome: Outcome?
    @State private var nextId = 0
    @State private var nextDrop = 0.3
    @Environment(\.dismiss) private var dismiss

    private static let length = 10.0
    private static let faces = ["🍎", "🍊", "🍐", "🍇", "🍓", "🍑"]
    private static let petY = 0.84

    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(fruits) { f in
                    Text(f.face).font(.system(size: 22))
                        .position(x: f.x * g.size.width, y: y(f) * g.size.height)
                }
                PetFigure(look: look, size: 42, action: stage == .done ? .happy : .idle)
                    .keyframeAnimator(initialValue: 1.0, trigger: caught) { content, s in
                        content.scaleEffect(s)
                    } keyframes: { _ in
                        SpringKeyframe(1.2, duration: 0.08)
                        SpringKeyframe(1.0, duration: 0.22)
                    }
                    .position(x: crown * g.size.width, y: Self.petY * g.size.height)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard stage == .playing else { return }
                crown = min(0.92, max(0.08, v.location.x / max(1, g.size.width)))
            })
        }
        .overlay(alignment: .top) { if stage == .playing { hud } }
        .overlay { if stage == .ready { ready } }
        .overlay { if stage == .done { done.transition(.scale(scale: 0.85).combined(with: .opacity)) } }
        .focusable(stage == .playing)
        .digitalCrownRotation($crown, from: 0.08, through: 0.92, by: 0.005, sensitivity: .high, isContinuous: false, isHapticFeedbackEnabled: false)
        .task(id: stage == .playing) { if stage == .playing { await loop() } }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: stage)
        .toolbar(.hidden, for: .navigationBar)
        // Screenshots: straight into a round.
        .onAppear { if UserDefaults.standard.string(forKey: "screen") == "catch-play" { stage = .playing } }
    }

    private func y(_ f: Fruit) -> Double { -0.06 + (t - f.born) * f.speed }

    private var hud: some View {
        HStack(spacing: 6) {
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.2))
                    .overlay(alignment: .leading) {
                        Capsule().fill(t > Self.length - 3 ? Color.orange : Color.green)
                            .frame(width: g.size.width * max(0, 1 - t / Self.length))
                    }
            }
            .frame(height: 5)
            Text("\(caught)")
                .font(.headline.weight(.heavy).monospacedDigit())
                .contentTransition(.numericText(value: Double(caught)))
                .animation(.snappy, value: caught)
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
    }

    private var ready: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(Self.faces.prefix(3).enumerated()), id: \.offset) { i, face in
                    Text(face).font(.title3)
                        .phaseAnimator([0.0, -6.0]) { content, dy in content.offset(y: dy) } animation: { _ in
                            .easeInOut(duration: 0.6).delay(Double(i) * 0.15)
                        }
                }
            }
            if best > 0 {
                Label("\(best)", systemImage: "crown.fill").font(.footnote.weight(.bold)).foregroundStyle(.yellow)
            }
            Button {
                stage = .playing
            } label: {
                Image(systemName: "play.fill").font(.title2)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .accessibilityLabel(Text("开始"))
        }
        .padding(.bottom, 40)
    }

    private var done: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text("🍎").font(.title3)
                Text("×\(caught)").font(.title.weight(.heavy).monospacedDigit())
                if outcome?.best == true {
                    Image(systemName: "crown.fill").foregroundStyle(.yellow)
                        .symbolEffect(.bounce, options: .repeat(2), value: outcome?.best)
                }
            }
            if let outcome {
                if outcome.growth > 0 {
                    Label("+\(outcome.growth)", systemImage: "leaf.fill").font(.footnote.weight(.bold)).foregroundStyle(.green)
                }
                if let item = outcome.itemName {
                    Label(item, systemImage: "gift.fill").font(.footnote.weight(.bold)).foregroundStyle(.pink)
                        .transition(.scale.combined(with: .opacity))
                }
            } else {
                ProgressView()
            }
            if !rivals.isEmpty { board }
            Button { dismiss() } label: { Image(systemName: "checkmark") }
                .buttonStyle(.bordered)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .animation(.spring(duration: 0.4, bounce: 0.35), value: outcome?.growth)
    }

    /// You and your friends' best rounds side by side, tallest first: a little podium of pets.
    private var board: some View {
        let me = Rival(id: "me", look: look, best: max(best, caught))
        let all = (rivals + [me]).sorted { $0.best > $1.best }.prefix(4)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(Array(all)) { r in
                VStack(spacing: 1) {
                    PetFigure(look: r.look, size: 22)
                    Text("\(r.best)").font(.system(size: 10, weight: .heavy).monospacedDigit())
                    RoundedRectangle(cornerRadius: 3)
                        .fill(r.id == "me" ? Color.green : Color.white.opacity(0.25))
                        .frame(width: 18, height: 6 + 22 * Double(r.best) / Double(max(1, all.first?.best ?? 1)))
                }
            }
        }
    }

    /// The round: drop fruit every half second or so (a little faster as it goes), catch what lands on the pet.
    private func loop() async {
        let start = Date.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(33))
            let now = Date.now.timeIntervalSince(start)
            t = now
            if now >= nextDrop, now < Self.length - 0.8 {
                fruits.append(Fruit(id: nextId, x: .random(in: 0.1...0.9), born: now, speed: .random(in: 0.7...0.95) + now * 0.035, face: Self.faces.randomElement()!))
                nextId += 1
                nextDrop = now + .random(in: 0.42...0.75) - now * 0.012
            }
            var kept: [Fruit] = []
            for f in fruits {
                let fy = y(f)
                if fy >= Self.petY - 0.06, fy <= Self.petY + 0.04, abs(f.x - crown) < 0.14 {
                    caught += 1
                    WKInterfaceDevice.current().play(.click)
                    continue
                }
                if fy < 1.1 { kept.append(f) }
            }
            fruits = kept
            if now >= Self.length { break }
        }
        guard !Task.isCancelled else { return }
        fruits = []
        stage = .done
        WKInterfaceDevice.current().play(.success)
        outcome = await play(caught)
    }
}

/// The game's page in the vertical pager: fruit bobbing over the pet and a play button, or today's done mark.
struct CatchPage: View {
    @Bindable var model: WatchModel
    @State private var playing = false

    var body: some View {
        let played = model.view?.playedToday ?? true
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Array(["🍎", "🍊", "🍇"].enumerated()), id: \.offset) { i, face in
                    Text(face).font(.title2)
                        .phaseAnimator([0.0, -8.0]) { content, dy in content.offset(y: played ? 0 : dy) } animation: { _ in
                            .easeInOut(duration: 0.7).delay(Double(i) * 0.18)
                        }
                }
            }
            .opacity(played ? 0.45 : 1)
            PetFigure(look: model.petLook, size: 60, action: played ? .happy : .idle)
            if played {
                Label("\(model.view?.bestCatch ?? 0)", systemImage: "crown.fill").font(.footnote.weight(.bold)).foregroundStyle(.yellow)
            } else {
                Button { playing = true } label: { Image(systemName: "play.fill").font(.title3) }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .accessibilityLabel(Text("开始"))
            }
        }
        .containerBackground(Color.green.opacity(0.25).gradient, for: .tabView)
        .fullScreenCover(isPresented: $playing) {
            WatchCatch(
                look: model.petLook,
                best: model.view?.bestCatch ?? 0,
                rivals: (model.friends?.friends ?? []).filter { $0.bestCatch > 0 }.map {
                    .init(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.variant, shiny: false), best: $0.bestCatch)
                }
            ) { await model.playCatch($0) }
        }
        .onAppear { if model.screen == "catch-play", !played { playing = true } }
    }
}
