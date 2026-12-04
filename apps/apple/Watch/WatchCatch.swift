import PulselingKit
import SwiftUI
import WatchKit

/// 表冠小游戏 (docs/design/12): once a day, two games taking turns by day.
/// Fruit: ten seconds of fruit falling; turn the crown (or drag) to move the pet under it.
/// Fishing: the float bobs; when it dips and the wrist taps, tap the screen before the fish lets go.
/// The bar on top runs out, the count ticks up, every catch is a tap on the wrist.
/// A 3-2-1 on the wrist starts it; catches in a row build a streak (a flame in the bar, stronger taps); now and then a
/// golden fruit counts double; the last three seconds tick; at the end the haul tumbles into a basket.
struct WatchCatch: View {
    enum Mode { case fruit, fish }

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
        /// Worth two; glows gold.
        var golden = false
        /// Fell past the pet: dims, and the streak is over.
        var missed = false
    }

    var mode = Mode.fruit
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

    private enum Stage { case ready, countdown, playing, done }
    @State private var stage = Stage.ready
    /// 3, 2, 1 before the round.
    @State private var count = 3
    /// Catches in a row without a miss.
    @State private var combo = 0
    /// Golden fruit dropped this round (at most two) and caught (fires the sparks and the +2).
    @State private var golds = 0
    @State private var goldCaught = 0
    /// One flash of the bar per second in the last three.
    @State private var tick = 0
    /// What was caught, in order: it lands in the basket at the end.
    @State private var haul: [Fruit] = []
    /// The result: how many pieces have landed in the basket, the count shown so far, and whether it's all in.
    @State private var landed = 0
    @State private var shown = 0
    @State private var counted = false
    @State private var failed = false
    @State private var attempt = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var crown = 0.5
    @State private var fruits: [Fruit] = []
    @State private var caught = 0
    @State private var t = 0.0
    @State private var outcome: Outcome?
    @State private var nextId = 0
    @State private var nextDrop = 0.3
    /// Fishing: when the current bite began (nil while the float rests), and when the next one comes.
    @State private var biteAt: Double?
    @State private var nextBite = 1.0
    @State private var spooked = 0
    @Environment(\.dismiss) private var dismiss

    private var length: Double { mode == .fish ? 14 : 10 }
    private var faces: [String] { mode == .fish ? ["🐟", "🐠", "🐡"] : ["🍎", "🍊", "🍐", "🍇", "🍓", "🍑"] }
    private static let biteWindow = 0.75
    private static let petY = 0.84

    var body: some View {
        Group {
            if mode == .fish { pond } else { orchard }
        }
        // An opaque backdrop: the page underneath (its bobbing fruit) shouldn't glow through the cover.
        .background(Color.black.ignoresSafeArea())
        .overlay(alignment: .top) { if stage == .playing || stage == .countdown { hud } }
        .overlay { if stage == .ready { ready } }
        .overlay {
            if stage == .countdown {
                countdown.transition(reduceMotion ? AnyTransition.opacity : .scale(scale: 1.8).combined(with: .opacity))
            }
        }
        // A new best: confetti behind the card, once the haul is in and the server has said so.
        .overlay { if stage == .done && celebrate { ConfettiBurst().ignoresSafeArea() } }
        .overlay {
            if stage == .done {
                done.transition(reduceMotion ? AnyTransition.opacity : .scale(scale: 0.85).combined(with: .opacity))
            }
        }
        // The crown already moves the pet during the 3-2-1, so the round starts where you are.
        .focusable((stage == .playing || stage == .countdown) && mode == .fruit)
        .digitalCrownRotation($crown, from: 0.08, through: 0.92, by: 0.005, sensitivity: .high, isContinuous: false, isHapticFeedbackEnabled: false)
        .task(id: stage) {
            switch stage {
            case .ready: break
            case .countdown: await countdownTicks()
            case .playing: await loop()
            // Sent from its own stage, so setting `.done` at the end of the round can't cancel the request.
            case .done: await submit()
            }
        }
        .task(id: attempt) { if attempt > 0 { await submit() } }
        .sensoryFeedback(.success, trigger: celebrate) { _, new in new }
        .animation(.spring(duration: 0.4, bounce: 0.3), value: stage)
        .toolbar(.hidden, for: .navigationBar)
        // Screenshots: straight into a round.
        .onAppear { if ["catch-play", "fish-play"].contains(UserDefaults.standard.string(forKey: "screen") ?? "") { stage = .playing } }
    }

    /// Fishing: water, the float, the pet on the bank. A bite pulls the float under with rings spreading.
    private var pond: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color.blue.opacity(0.25), Color.blue.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                    .frame(height: g.size.height * 0.55)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                let biting = biteAt != nil
                ZStack {
                    ForEach(0..<2, id: \.self) { i in
                        Circle().stroke(.white.opacity(biting ? 0.5 : 0), lineWidth: 1.5)
                            .frame(width: 26, height: 10)
                            .scaleEffect(biting ? 2.2 + Double(i) : 1)
                            .animation(biting ? .easeOut(duration: 0.6).repeatForever(autoreverses: false).delay(Double(i) * 0.25) : .default, value: biting)
                    }
                    VStack(spacing: 0) {
                        Circle().fill(.red).frame(width: 12, height: 12)
                        Circle().fill(.white).frame(width: 12, height: 8)
                    }
                    .offset(y: biting ? 7 : 0)
                    .keyframeAnimator(initialValue: 0.0, trigger: spooked) { content, dx in content.offset(x: dx) } keyframes: { _ in
                        SpringKeyframe(5, duration: 0.06); SpringKeyframe(-5, duration: 0.08); SpringKeyframe(0, duration: 0.12)
                    }
                    .animation(.spring(duration: 0.18, bounce: 0.5), value: biting)
                }
                .position(x: g.size.width * 0.58, y: g.size.height * 0.62)
                // The catch flies up out of the water.
                Text(faces[caught % faces.count]).font(.system(size: 26))
                    .keyframeAnimator(initialValue: FishJump(), trigger: caught) { content, j in
                        content.offset(y: j.y).opacity(j.opacity).rotationEffect(.degrees(j.spin))
                    } keyframes: { _ in
                        KeyframeTrack(\.y) { CubicKeyframe(-60, duration: 0.3); CubicKeyframe(-20, duration: 0.3); LinearKeyframe(0, duration: 0.01) }
                        KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: 0.05); LinearKeyframe(1, duration: 0.45); LinearKeyframe(0, duration: 0.1) }
                        KeyframeTrack(\.spin) { LinearKeyframe(360, duration: 0.6); LinearKeyframe(0, duration: 0.01) }
                    }
                    .opacity(caught == 0 ? 0 : 1)
                    .position(x: g.size.width * 0.58, y: g.size.height * 0.6)
                PetFigure(look: look, size: 42, action: stage == .done ? .happy : biteAt != nil ? .happy : .idle)
                    .position(x: g.size.width * 0.2, y: g.size.height * 0.4)
            }
            .contentShape(.rect)
            .onTapGesture { reel() }
        }
    }

    private struct FishJump {
        var y = 0.0
        var opacity = 0.0
        var spin = 0.0
    }

    /// A tap: in a bite it's a catch; too early, the fish is spooked and the next bite waits a little longer.
    private func reel() {
        guard stage == .playing else { return }
        if biteAt != nil {
            biteAt = nil
            caught += 1
            combo += 1
            haul.append(Fruit(id: caught, x: 0, born: t, speed: 0, face: faces[caught % faces.count]))
            WKInterfaceDevice.current().play(combo >= 3 ? .notification : .success)
            nextBite = t + .random(in: 0.5...1.3)
        } else {
            spooked += 1
            combo = 0
            nextBite = max(nextBite, t + 0.6)
            WKInterfaceDevice.current().play(.failure)
        }
    }

    /// Fruit: falling fruit and the pet underneath, moved by the crown or a finger.
    private var orchard: some View {
        GeometryReader { g in
            ZStack {
                ForEach(fruits) { f in
                    fruitFace(f, size: 22)
                        .opacity(f.missed ? 0.3 : 1)
                        .position(x: f.x * g.size.width, y: y(f) * g.size.height)
                }
                PetFigure(look: look, size: 42, action: stage == .done || combo >= 3 ? .happy : .idle)
                    .keyframeAnimator(initialValue: 1.0, trigger: caught) { content, s in
                        content.scaleEffect(s)
                    } keyframes: { _ in
                        SpringKeyframe(1.2, duration: 0.08)
                        SpringKeyframe(1.0, duration: 0.22)
                    }
                    // A golden catch: gold sparks and a +2 rising off the pet.
                    .overlay { HitSparks(trigger: goldCaught).frame(width: 90, height: 90) }
                    .overlay(alignment: .top) {
                        Text(verbatim: "+2")
                            .font(.headline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(.yellow)
                            .keyframeAnimator(initialValue: Pop(), trigger: reduceMotion ? 0 : goldCaught) { content, p in
                                content.offset(y: p.y).opacity(p.opacity)
                            } keyframes: { _ in
                                KeyframeTrack(\.y) { LinearKeyframe(0, duration: 0.01); CubicKeyframe(-30, duration: 0.6) }
                                KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: 0.01); LinearKeyframe(1, duration: 0.35); LinearKeyframe(0, duration: 0.25) }
                            }
                            .fixedSize()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .position(x: crown * g.size.width, y: Self.petY * g.size.height)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                guard stage == .playing || stage == .countdown else { return }
                crown = min(0.92, max(0.08, v.location.x / max(1, g.size.width)))
            })
        }
    }

    private func y(_ f: Fruit) -> Double { -0.06 + (t - f.born) * f.speed }

    private struct Pop {
        var y = 0.0
        var opacity = 0.0
    }

    /// A fruit as it's drawn: a golden one is the apple turned to gold, glowing.
    @ViewBuilder
    private func fruitFace(_ f: Fruit, size: Double) -> some View {
        if f.golden {
            Text(verbatim: f.face).font(.system(size: size))
                .grayscale(1)
                .brightness(0.35)
                .colorMultiply(.yellow)
                .shadow(color: .yellow.opacity(0.9), radius: 5)
        } else {
            Text(verbatim: f.face).font(.system(size: size))
        }
    }

    private var hud: some View {
        HStack(spacing: 6) {
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.2))
                    .overlay(alignment: .leading) {
                        Capsule().fill(t > length - 3 ? Color.orange : Color.green)
                            .frame(width: g.size.width * max(0, 1 - t / length))
                            // Each of the last three seconds flashes the bar along with the tap on the wrist.
                            .keyframeAnimator(initialValue: 1.0, trigger: tick) { content, o in content.opacity(o) } keyframes: { _ in
                                LinearKeyframe(0.25, duration: 0.06)
                                LinearKeyframe(1.0, duration: 0.3)
                            }
                    }
            }
            .frame(height: 5)
            // The streak: a flame and the run length, from three in a row; it goes when a fruit gets past.
            if combo >= 3 {
                HStack(spacing: 1) {
                    Image(systemName: "flame.fill")
                    Text(verbatim: "\(combo)")
                        .contentTransition(.numericText(value: Double(combo)))
                }
                .font(.caption2.weight(.heavy).monospacedDigit())
                .foregroundStyle(combo >= 6 ? Color.red : Color.orange)
                .transition(reduceMotion ? AnyTransition.opacity : .scale.combined(with: .opacity))
            }
            Text("\(caught)")
                .font(.headline.weight(.heavy).monospacedDigit())
                .contentTransition(.numericText(value: Double(caught)))
        }
        .animation(.snappy, value: caught)
        .animation(.snappy, value: combo)
        .padding(.horizontal, 14)
        .padding(.top, 2)
    }

    /// 3, 2, 1: each number lands with a tap on the wrist, then the round starts.
    private var countdown: some View {
        Text(verbatim: "\(count)")
            .font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 6)
            .contentTransition(.numericText(countsDown: true))
            .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : count) { content, s in content.scaleEffect(s) } keyframes: { _ in
                SpringKeyframe(1.25, duration: 0.08)
                SpringKeyframe(1.0, duration: 0.3)
            }
            .animation(.snappy, value: count)
            .allowsHitTesting(false)
    }

    private var ready: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(faces.prefix(3).enumerated()), id: \.offset) { i, face in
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
                stage = .countdown
            } label: {
                Image(systemName: "play.fill").font(.title2)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .accessibilityLabel(Text("开始"))
        }
        .padding(.bottom, 40)
    }

    /// A new best, shown once the haul has landed and the server has confirmed it.
    private var celebrate: Bool { outcome?.best == true && counted }

    private var done: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                basket
                Text(verbatim: "×\(shown)")
                    .font(.title.weight(.heavy).monospacedDigit())
                    .contentTransition(.numericText(value: Double(shown)))
                if celebrate {
                    Image(systemName: "crown.fill").foregroundStyle(.yellow)
                        .symbolEffect(.bounce, options: .repeat(2), value: celebrate)
                        .transition(reduceMotion ? AnyTransition.opacity : .scale.combined(with: .opacity))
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
            } else if failed {
                // The round didn't reach the server: send it again (the same count).
                Button { failed = false; attempt += 1 } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .accessibilityLabel(Text("再试一次"))
                    .transition(.opacity)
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
        .animation(.spring(duration: 0.4, bounce: 0.35), value: celebrate)
        .animation(.snappy, value: shown)
        .animation(.snappy, value: failed)
        .task { await tally() }
    }

    /// The haul (up to six pieces) tumbling into a basket, or a bucket for fish; the basket dips as each one lands.
    private var basket: some View {
        let pieces = Array(haul.prefix(6).enumerated())
        return ZStack(alignment: .bottom) {
            ForEach(pieces, id: \.offset) { i, f in
                fruitFace(f, size: 15)
                    .rotationEffect(.degrees(i < landed ? Double((i * 37) % 50 - 25) : -160))
                    .offset(x: Double(i % 3 - 1) * 9, y: i < landed ? -13 - Double(i / 3) * 6 : -70)
                    .opacity(i < landed ? 1 : 0)
            }
            Text(verbatim: mode == .fish ? "🪣" : "🧺").font(.system(size: 30))
        }
        .frame(width: 44, height: 42, alignment: .bottom)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.45), value: landed)
        .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : landed) { content, dy in content.offset(y: dy) } keyframes: { _ in
            SpringKeyframe(3, duration: 0.07)
            SpringKeyframe(0, duration: 0.25)
        }
        .accessibilityHidden(true)
    }

    /// Drop the haul into the basket one piece at a time, counting up as it goes; all at once with Reduce Motion.
    private func tally() async {
        let pieces = min(haul.count, 6)
        if reduceMotion || pieces == 0 {
            landed = pieces
            shown = caught
            counted = true
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        for i in 1...pieces {
            if Task.isCancelled { return }
            landed = i
            shown = caught * i / pieces
            WKInterfaceDevice.current().play(.click)
            try? await Task.sleep(for: .milliseconds(170))
        }
        shown = caught
        counted = true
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
        var lastTick = Int.max
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(33))
            let now = Date.now.timeIntervalSince(start)
            t = now
            // The last three seconds tick on the wrist.
            let left = Int((length - now).rounded(.up))
            if left >= 1, left <= 3, left < lastTick {
                lastTick = left
                tick += 1
                WKInterfaceDevice.current().play(.click)
            }
            if mode == .fish {
                if biteAt == nil, now >= nextBite, now < length - 0.5 {
                    biteAt = now
                    WKInterfaceDevice.current().play(.directionDown)
                } else if let at = biteAt, now - at > Self.biteWindow {
                    // The fish let go: the streak is over.
                    biteAt = nil
                    combo = 0
                    nextBite = now + .random(in: 0.6...1.5)
                }
                if now >= length { break }
                continue
            }
            if now >= nextDrop, now < length - 0.8 {
                // Now and then (at most twice a round, never in the first second and a half) a golden one, a touch faster.
                let golden = now > 1.5 && golds < 2 && Double.random(in: 0...1) < 0.12
                if golden { golds += 1 }
                fruits.append(Fruit(
                    id: nextId, x: .random(in: 0.1...0.9), born: now,
                    speed: .random(in: 0.7...0.95) + now * 0.035 + (golden ? 0.12 : 0),
                    face: golden ? "🍎" : faces.randomElement()!, golden: golden
                ))
                nextId += 1
                nextDrop = now + .random(in: 0.42...0.75) - now * 0.012
            }
            var kept: [Fruit] = []
            for var f in fruits {
                let fy = y(f)
                if !f.missed, fy >= Self.petY - 0.06, fy <= Self.petY + 0.04, abs(f.x - crown) < 0.14 {
                    caught += f.golden ? 2 : 1
                    combo += 1
                    haul.append(f)
                    if f.golden { goldCaught += 1 }
                    // Stronger taps as the streak grows; a golden catch is its own big one.
                    let haptic: WKHapticType = f.golden ? .notification : combo >= 6 ? .success : combo >= 3 ? .directionUp : .click
                    WKInterfaceDevice.current().play(haptic)
                    continue
                }
                if !f.missed, fy > Self.petY + 0.04 {
                    f.missed = true
                    combo = 0
                }
                if fy < 1.1 { kept.append(f) }
            }
            fruits = kept
            if now >= length { break }
        }
        guard !Task.isCancelled else { return }
        fruits = []
        biteAt = nil
        combo = 0
        WKInterfaceDevice.current().play(.stop)
        stage = .done
    }

    /// Three taps on the wrist with the numbers, then the start buzz and the round.
    private func countdownTicks() async {
        for n in [3, 2, 1] {
            count = n
            WKInterfaceDevice.current().play(.click)
            try? await Task.sleep(for: .milliseconds(700))
            if Task.isCancelled { return }
        }
        WKInterfaceDevice.current().play(.start)
        stage = .playing
    }

    /// Send the round's count (the same contract as before: one integer, the server clamps it).
    private func submit() async {
        guard outcome == nil else { return }
        let out = await play(caught)
        guard !Task.isCancelled else { return }
        if let out { outcome = out } else { failed = true }
    }
}

/// The game's page in the vertical pager: fruit bobbing over the pet and a play button, or today's done mark.
struct CatchPage: View {
    @Bindable var model: WatchModel
    @State private var playing = false

    /// Fruit one day, fishing the next.
    private var mode: WatchCatch.Mode {
        if let s = model.screen, s.hasPrefix("fish") { return .fish }
        if let s = model.screen, s.hasPrefix("catch") { return .fruit }
        return (model.view?.dayNumber ?? 0) % 2 == 0 ? .fruit : .fish
    }

    var body: some View {
        let played = model.view?.playedToday ?? true
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(Array((mode == .fish ? ["🐟", "🐠", "🐡"] : ["🍎", "🍊", "🍇"]).enumerated()), id: \.offset) { i, face in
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
        .containerBackground((mode == .fish ? Color.blue : Color.green).opacity(0.25).gradient, for: .tabView)
        .fullScreenCover(isPresented: $playing) {
            WatchCatch(
                mode: mode,
                look: model.petLook,
                best: model.view?.bestCatch ?? 0,
                rivals: (model.friends?.friends ?? []).filter { $0.bestCatch > 0 }.map {
                    .init(id: $0.id, look: .pet(starter: $0.starter, stage: $0.stage, variant: $0.variant, shiny: false), best: $0.bestCatch)
                }
            ) { await model.playCatch($0) }
        }
        .onAppear { if model.screen == "catch-play" || model.screen == "fish-play", !played { playing = true } }
    }
}
