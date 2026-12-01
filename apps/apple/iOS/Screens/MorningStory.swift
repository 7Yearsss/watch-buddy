import Pow
import PulselingKit
import SwiftUI

/// This morning, told as four full-screen beats (docs/design/07 §1): last night → yesterday → growth → the surprise.
/// Like a story: bars at the top fill as it plays, tap the right side to go on, the left to go back, swipe down or
/// tap ✕ to close. Each beat has its own sky; text arrives with a soft blur, the growth number rolls up.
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
                        Image(systemName: "xmark").font(.body.weight(.bold)).frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .glassCircle()
                    .accessibilityLabel(Text("关闭"))
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                Spacer(minLength: 0)
                content
                    .id(page)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace).combined(with: .scale(scale: 0.96)))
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
        .offset(y: drag)
        .scaleEffect(1 - drag / 2400)
        .sensoryFeedback(.impact(weight: .light), trigger: page)
        .sensoryFeedback(.success, trigger: gain == Int(card.gain) && page == 2)
        .onAppear { go(min(startPage, pages - 1), first: true) }
        .onDisappear { timer?.cancel() }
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
                        Text(line).font(i == 0 ? .title.weight(.bold) : .title3.weight(.semibold))
                            .multilineTextAlignment(.center)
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
                        Text("成长值").font(.subheadline.weight(.semibold)).opacity(0.8)
                    }
                }
                .frame(width: 220, height: 220)
                .changeEffect(.spray(origin: .center) { Image(systemName: "star.fill").foregroundStyle(.yellow) }, value: gain == Int(card.gain) && gain > 0)
            }
            .onAppear { if autoplay { playGrowth() } }
        case 3 where card.expedition != nil:
            if let e = card.expedition {
                postcard(Postcard(place: e.place, placeName: e.placeName, item: e.item, itemName: e.itemName, tier: e.tier, line: e.line))
            }
        default:
            if card.surprise.kind == .capture, let species = card.surprise.species {
                CaptureMoment(wildID: species, name: card.surprise.text, badge: card.surprise.label, tint: .white)
            } else {
            VStack(spacing: 18) {
                LivePet(look: .init(display), size: 170, showOff: card.surprise.move)
                    .keyframeAnimator(initialValue: 0.0, trigger: page) { content, v in
                        content.scaleEffect(1 + v * 0.12).offset(y: -v * 18)
                    } keyframes: { _ in
                        KeyframeTrack {
                            SpringKeyframe(1, duration: 0.25)
                            SpringKeyframe(0, duration: 0.45, spring: .bouncy)
                        }
                    }
                Text(card.surprise.label).font(.subheadline.weight(.semibold)).opacity(0.8)
                Text(card.surprise.text).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                ForEach(card.extras, id: \.text) { extra in
                    Text(extra.text).font(.subheadline).opacity(0.85).multilineTextAlignment(.center)
                }
            }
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
        withAnimation(first ? nil : .smooth(duration: 0.45)) { page = next }
        fill = 0
        if next != 2 { gain = 0; ring = card.from }
        guard autoplay else { fill = 0.4; if next == 2 { gain = Int(card.gain); ring = card.to }; return }
        withAnimation(.linear(duration: beat)) { fill = 1 }
        timer = Task {
            try? await Task.sleep(for: .seconds(beat))
            if !Task.isCancelled { go(next + 1) }
        }
    }

    /// The number rolls up and the ring fills from yesterday's bar to today's.
    private func playGrowth() {
        ring = card.from
        gain = 0
        withAnimation(.smooth(duration: 1.2).delay(0.25)) {
            ring = card.to
            gain = Int(card.gain)
        }
    }
}
