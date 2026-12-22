import Pow
import PulselingKit
import SwiftUI

/// This morning, told as four full-screen beats (docs/design/07 §1): last night → yesterday → growth → the surprise.
/// Like a story: bars at the top fill as it plays, tap the right side to go on, the left to go back, swipe down or
/// tap ✕ to close. Each beat has its own sky, and the growth number rolls up.
struct MorningStory: View {
    let card: MorningCard
    let display: PetDisplay
    var startPage = 0
    /// Off for screenshots: stay on one beat.
    var autoplay = true
    let close: () -> Void

    @State private var page = 0
    @State private var fill: CGFloat = 0
    @State private var gain = 0
    @State private var ring: Double = 0
    @State private var drag: CGFloat = 0
    @State private var postcardIn = false
    @State private var timer: Task<Void, Never>?
    /// The count-up: one tick every few numbers, and a bump when it lands (haptic, burst, the number pops).
    @State private var counting: Task<Void, Never>?
    @State private var tick = 0
    @State private var landed = 0
    /// The last beat has played out: the ✕ nudges once instead of the story closing over the surprise.
    @State private var finished = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Four beats, five when it came back from an expedition (the postcard comes before the surprise).
    private var pages: Int { card.expedition == nil ? 4 : 5 }
    private let beat: Double = 3.4

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            VStack(spacing: 0) {
                bars.padding(.horizontal, 16).padding(.top, 8)
                HStack {
                    Text("今天早上").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 44, height: 44)
                            .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? 0 : finished)
                    }
                    .buttonStyle(.plain)
                    .glassCircle()
                    .accessibilityLabel(Text("关闭"))
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                Spacer(minLength: 0)
                content
                    .id(page)
                    .transition(.opacity)
                    .padding(.horizontal, 28)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        }
        .contentShape(.rect)
        .gesture(
            SpatialTapGesture().onEnded { tap in
                tap.location.x < 120 ? go(page - 1) : go(page + 1)
            }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { drag = max(0, $0.translation.height) }
                .onEnded { value in
                    if value.translation.height > 140 { close() } else { withAnimation(.snappy) { drag = 0 } }
                }
        )
        .offset(y: reduceMotion ? 0 : drag)
        .scaleEffect(reduceMotion ? 1 : 1 - min(drag, 200) / 2400)
        .sensoryFeedback(.impact(weight: .light), trigger: page)
        .onChange(of: page) { _, _ in JournalSound.page() }
        .sensoryFeedback(.selection, trigger: tick)
        .sensoryFeedback(.success, trigger: landed)
        .onAppear { go(min(startPage, pages - 1), first: true) }
        .onDisappear { timer?.cancel(); counting?.cancel() }
        .statusBarHidden()
    }

    // MARK: Beats

    @ViewBuilder
    private var content: some View {
        switch page {
        case 0:
            beatView(symbol: nightSymbol, action: nightAction, title: "昨晚") {
                Text(card.night.text).font(.title.weight(.bold)).multilineTextAlignment(.center)
            }
        case 1:
            beatView(symbol: "figure.walk.motion", action: .happy, title: "昨天") {
                VStack(spacing: 14) {
                    ForEach(Array(card.highlights.enumerated()), id: \.offset) { i, line in
                        let parts = line.components(separatedBy: " → ")
                        if i == 0, parts.count == 2 {
                            VStack(spacing: 8) {
                                Text(parts[0]).font(.title3.weight(.semibold))
                                Text(parts[1])
                                    .font(.title.weight(.heavy))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(.white.opacity(0.17), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .multilineTextAlignment(.center)
                            .accessibilityElement(children: .combine)
                        } else {
                            Text(line).font(i == 0 ? .title.weight(.bold) : .title3.weight(.semibold))
                                .multilineTextAlignment(.center)
                        }
                    }
                }
            }
        case 2:
            VStack(spacing: 22) {
                ZStack {
                    Circle().stroke(.white.opacity(0.2), lineWidth: 14)
                    Circle().trim(from: 0, to: ring)
                        .stroke(.white, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("+\(gain)").font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(value: Double(gain)))
                            // Lands with a pop: a quick swell and a springy settle.
                            .keyframeAnimator(initialValue: 1.0, trigger: landed) { [reduceMotion] content, s in
                                content.scaleEffect(reduceMotion ? 1 : s)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    CubicKeyframe(1.18, duration: 0.12)
                                    SpringKeyframe(1, duration: 0.45, spring: .bouncy)
                                }
                            }
                        Text("成长值").font(.subheadline.weight(.semibold)).opacity(0.8)
                    }
                }
                .frame(width: 220, height: 220)
                .changeEffect(.ping(shape: Circle(), style: Color.white.opacity(0.6), count: 1), value: landed, isEnabled: landed > 0 && !reduceMotion)
                .changeEffect(.spray(origin: .center) { Image(systemName: "star.fill").foregroundStyle(.yellow) }, value: landed, isEnabled: landed > 0 && !reduceMotion)
                // It crossed a level (docs/design/49 §A): the new level pops in once the count lands.
                if let from = card.levelFrom, let to = card.levelTo, to > from, landed > 0 || !autoplay {
                    Text("升级 Lv \(to)")
                        .font(.title3.weight(.heavy).monospacedDigit())
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.white.opacity(0.22), in: Capsule())
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .bouncy(duration: 0.45), value: landed)
            .onAppear { if autoplay { playGrowth() } }
        case 3 where card.expedition != nil:
            if let e = card.expedition {
                postcard(Postcard(place: e.place, placeName: e.placeName, item: e.item, itemName: e.itemName, tier: e.tier, line: e.line))
            }
        default:
            if card.surprise.kind == .capture, let species = card.surprise.species {
                CaptureMoment(wildID: species, name: card.surprise.text, badge: card.surprise.label, tint: .white)
            } else {
                SurpriseReveal(
                    display: display, label: card.surprise.label, text: card.surprise.text, move: card.surprise.move,
                    extras: card.extras.map(\.text), instant: !autoplay
                )
            }
        }
    }

    /// Back from the expedition: a tilted postcard of the place with the pet on it, its line, and the keepsake popping in.
    private struct Postcard { let place: String; let placeName: String; let item: String; let itemName: String; let tier: Int; let line: String }

    private func postcard(_ e: Postcard) -> some View {
        VStack(spacing: 22) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [PlaceLook.color(e.place).mix(with: .white, by: 0.2), PlaceLook.color(e.place).mix(with: .black, by: 0.25)], startPoint: .top, endPoint: .bottom))
                Image(systemName: PlaceLook.symbol(e.place))
                    .font(.system(size: 130, weight: .bold))
                    .foregroundStyle(.white.opacity(0.28))
                    .offset(y: -10)
                VStack {
                    HStack {
                        Spacer()
                        Text(e.placeName).font(.title3.weight(.heavy)).foregroundStyle(.white)
                    }
                    Spacer()
                    HStack {
                        PetFigure(look: .init(display), size: 110, action: .happy)
                        Spacer()
                    }
                }
                .padding(18)
            }
            .frame(height: 260)
            .rotationEffect(.degrees(postcardIn ? -2.5 : -12))
            .scaleEffect(postcardIn ? 1 : 0.85)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
            Text(e.line).font(.title2.weight(.bold)).multilineTextAlignment(.center)
            if postcardIn {
                HStack(spacing: 12) {
                    Image(systemName: ItemLook.symbol(e.item))
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(PlaceLook.color(e.place).gradient, in: .circle)
                        .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 2))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.itemName).font(.headline)
                        Text(String(repeating: "★", count: max(1, e.tier))).font(.caption).foregroundStyle(.yellow)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .glassCapsule()
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .onAppear {
            postcardIn = false
            withAnimation(.spring(duration: 0.6, bounce: 0.35).delay(0.15)) { postcardIn = true }
        }
    }

    /// The surprise, opened like a present: a gift sits there and knocks twice (a tick each time), then bursts — a
    /// flash, sparkles, the pet springs out of it — and the words drift up after. Tapping it while it knocks opens it
    /// now rather than skipping past it. Screenshots and Reduce Motion get it already open.
    private struct SurpriseReveal: View {
        let display: PetDisplay
        let label: String
        let text: String
        let move: String?
        let extras: [String]
        var instant = false

        @State private var knock = 0
        @State private var open = false
        @State private var words = false
        @State private var flash = 0.0
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            VStack(spacing: 18) {
                ZStack {
                    if open {
                        LivePet(look: .init(display), size: 170, showOff: move)
                            .overlay {
                                if !instant {
                                    Particles(style: .sparkles([.white, Color(red: 1, green: 0.85, blue: 0.4)]))
                                        .frame(width: 360, height: 360)
                                }
                            }
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 0.35, anchor: .bottom).combined(with: .opacity))
                    } else {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 96, weight: .bold))
                            .symbolRenderingMode(.hierarchical)
                            .keyframeAnimator(initialValue: 0.0, trigger: knock) { content, a in
                                content
                                    .rotationEffect(.degrees(a), anchor: .bottom)
                                    .scaleEffect(x: 1 + abs(a) * 0.006, y: 1 - abs(a) * 0.006, anchor: .bottom)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    CubicKeyframe(-9, duration: 0.08)
                                    CubicKeyframe(8, duration: 0.11)
                                    CubicKeyframe(-5, duration: 0.1)
                                    SpringKeyframe(0, duration: 0.25, spring: .bouncy)
                                }
                            }
                            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale(scale: 1.5).combined(with: .opacity))
                    }
                    Circle().fill(.white).frame(width: 170, height: 170).blur(radius: 30).opacity(flash)
                        .allowsHitTesting(false)
                }
                .frame(height: 190)
                // Laid out from the start (only faded), so the pet doesn't get shoved up when the words arrive.
                VStack(spacing: 18) {
                    Text(label).font(.subheadline.weight(.semibold)).opacity(0.8)
                    Text(text).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    ForEach(Array(extras.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.subheadline).opacity(0.85).multilineTextAlignment(.center)
                    }
                }
                .opacity(words ? 1 : 0)
                .offset(y: words || reduceMotion ? 0 : 14)
                .accessibilityHidden(!words)
            }
            .contentShape(.rect)
            // While it's still wrapped, a tap here opens it; once open, taps fall through to the story (and the pet).
            .gesture(TapGesture().onEnded { pop() }, including: open ? .subviews : .all)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: knock)
            .sensoryFeedback(.success, trigger: open)
            .task {
                if instant || reduceMotion {
                    open = true
                    words = true
                    return
                }
                for wait in [0.3, 0.55] {
                    try? await Task.sleep(for: .seconds(wait))
                    if Task.isCancelled || open { return }
                    knock += 1
                }
                try? await Task.sleep(for: .seconds(0.6))
                if !Task.isCancelled { pop() }
            }
        }

        private func pop() {
            guard !open else { return }
            if reduceMotion {
                withAnimation(.smooth(duration: 0.3)) { open = true; words = true }
                return
            }
            withAnimation(.easeOut(duration: 0.1)) { flash = 0.85 }
            withAnimation(.spring(duration: 0.5, bounce: 0.4)) { open = true }
            withAnimation(.easeOut(duration: 0.7).delay(0.1)) { flash = 0 }
            withAnimation(.smooth(duration: 0.5).delay(0.22)) { words = true }
        }
    }

    /// A beat: the pet acting it out (asleep for the night, happy for a good day), with a small badge saying what.
    private func beatView<Content: View>(symbol: String, action: PetFigure.Action, title: LocalizedStringKey, @ViewBuilder _ body: () -> Content) -> some View {
        VStack(spacing: 22) {
            PetFigure(look: .init(display), size: 150, action: action)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: symbol)
                        .font(.title2.weight(.semibold))
                        .symbolRenderingMode(.hierarchical)
                        .symbolEffect(.bounce, options: .nonRepeating, value: page)
                        .frame(width: 52, height: 52)
                        .glassCircle()
                        .offset(x: 12, y: -6)
                }
            Text(title).font(.headline).opacity(0.8)
            body()
        }
    }

    private var nightAction: PetFigure.Action {
        switch card.night.icon {
        case .good, .ok: .sleep
        case .short: .sleepy
        case .none: .idle
        }
    }

    private var nightSymbol: String {
        switch card.night.icon {
        case .good: "moon.stars.fill"
        case .ok: "cloud.moon.fill"
        case .short: "moon.zzz.fill"
        case .none: "applewatch.and.arrow.forward"
        }
    }

    // MARK: Background and progress

    private var background: some View {
        let tint = Palette.type(display.starter.rawValue)
        let sets: [[Color]] = [
            [Color(red: 0.06, green: 0.08, blue: 0.24), Color(red: 0.20, green: 0.17, blue: 0.45), Color(red: 0.10, green: 0.25, blue: 0.48)],
            [Color(red: 0.98, green: 0.55, blue: 0.35), Color(red: 0.93, green: 0.36, blue: 0.45), Color(red: 0.55, green: 0.30, blue: 0.65)],
            [Color(red: 0.10, green: 0.55, blue: 0.40), Color(red: 0.18, green: 0.70, blue: 0.50), Color(red: 0.05, green: 0.40, blue: 0.45)],
            [tint, tint.mix(with: .purple, by: 0.4), tint.mix(with: .black, by: 0.35)],
        ]
        let hasPostcard = card.expedition != nil
        let c = hasPostcard && page == 3
            ? [PlaceLook.color(card.expedition!.place), PlaceLook.color(card.expedition!.place).mix(with: .indigo, by: 0.35), PlaceLook.color(card.expedition!.place).mix(with: .black, by: 0.4)]
            : sets[min(3, hasPostcard && page > 3 ? page - 1 : page)]
        return MeshGradient(
            width: 3, height: 3,
            points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.6, 0.45], [1, 0.5], [0, 1], [0.5, 1], [1, 1]],
            colors: [c[0], c[0], c[1], c[1], c[2], c[0], c[2], c[1], c[2]]
        )
        .animation(.smooth(duration: 0.6), value: page)
    }

    private var bars: some View {
        HStack(spacing: 4) {
            ForEach(0..<pages, id: \.self) { i in
                Capsule().fill(.white.opacity(0.3))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white)
                            .scaleEffect(x: i < page ? 1 : i == page ? max(0.001, fill) : 0.001, y: 1, anchor: .leading)
                    }
                    .frame(height: 3)
            }
        }
    }

    // MARK: Flow

    private func go(_ next: Int, first: Bool = false) {
        guard next >= 0 else { return }
        guard next < pages else { close(); return }
        timer?.cancel()
        counting?.cancel()
        withAnimation(first || reduceMotion ? nil : Motion.fast) { page = next }
        fill = 0
        if next != 2 { gain = 0; ring = card.from }
        guard autoplay else { fill = 0.4; if next == 2 { gain = Int(card.gain); ring = card.to }; return }
        withAnimation(.linear(duration: beat)) { fill = 1 }
        timer = Task {
            try? await Task.sleep(for: .seconds(beat))
            guard !Task.isCancelled else { return }
            // The last beat stays: the surprise isn't whisked away mid-read. The ✕ nods once to say "done".
            if next + 1 < pages { go(next + 1) } else { finished += 1 }
        }
    }

    /// The ring fills from yesterday's bar to today's while the number counts up beside it, fast then easing in
    /// (a light tick every few numbers), and lands with a pop, a star burst and a success tap.
    private func playGrowth() {
        counting?.cancel()
        let target = Int(card.gain)
        ring = card.from
        gain = 0
        guard target > 0, !reduceMotion else {
            ring = card.to
            gain = target
            if target > 0 { landed += 1 }
            return
        }
        let duration = 1.2
        withAnimation(.smooth(duration: duration).delay(0.25)) { ring = card.to }
        counting = Task {
            try? await Task.sleep(for: .seconds(0.25))
            let steps = min(target, 24)
            var at = 0.0
            for step in 1...steps {
                let p = Double(step) / Double(steps)
                // Ease-out (quadratic), inverted: when the count should reach p.
                let due = (1 - (1 - p).squareRoot()) * duration
                try? await Task.sleep(for: .seconds(due - at))
                at = due
                if Task.isCancelled { return }
                withAnimation(.snappy(duration: 0.2)) { gain = Int((Double(target) * p).rounded()) }
                if step < steps, step % 3 == 0 { tick += 1 }
            }
            landed += 1
        }
    }
}
