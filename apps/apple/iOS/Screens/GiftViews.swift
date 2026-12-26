import Pow
import PulselingKit
import SwiftUI

/// Friends' gifts waiting to be opened (docs/design/12, 每天给好友送一件): a row of wrapped boxes, each with the
/// sender's pet peeking out; a treasure comes in gold. Tap one and it comes up big in a sheet to be unwrapped by hand;
/// when the sheet closes, what was inside flies off toward the collection.
struct GiftShelf: View {
    @Bindable var model: AppModel
    let gifts: [Gift]
    let friends: [Friend]

    @State private var unwrapping: Unwrapping?
    /// What the open sheet found, kept until the sheet closes so it can fly off from the shelf.
    @State private var found: Find?
    @State private var flight: Find?
    @State private var frame: CGRect = .zero
    @State private var landed = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Unwrapping: Identifiable {
        let id: String
        let gift: Gift
        /// Where its box sits in the row, so the find can leave from there.
        let slot: Int
        /// The screenshot run: tear it open without waiting for taps.
        let auto: Bool
    }

    struct Find: Equatable {
        let id: String
        let item: String
        let kind: String
        let slot: Int
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !gifts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(Array(gifts.enumerated()), id: \.element.id) { i, gift in
                            GiftBox(gift: gift, look: friend(gift.fromId)?.look, topper: friend(gift.fromId)?.topper, tint: tint(gift), away: unwrapping?.id == gift.id, beckon: i == 0 && unwrapping == nil && !reduceMotion) {
                                present(gift, auto: false)
                            }
                            .transition(.scale(scale: 0.5).combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 2)
                }
                .scrollClipDisabled()
                .animation(Motion.pop, value: gifts.map(\.id))
            }
            if let flight {
                FlyingFind(find: flight, from: slotCentre(flight.slot), to: dock)
                    .allowsHitTesting(false)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .zIndex(flight == nil ? 0 : 1)
        .sensoryFeedback(.impact(weight: .light), trigger: landed)
        .sheet(item: $unwrapping, onDismiss: { sendOff() }) { u in
            GiftUnwrap(gift: u.gift, look: look(u.gift), topper: friend(u.gift.fromId)?.topper, kind: kind(u.gift), auto: u.auto) {
                await unwrap(u)
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .task {
            if UserDefaults.standard.string(forKey: "screen") == "friends-gift", let first = gifts.first { present(first, auto: true) }
        }
    }

    private func friend(_ id: String) -> Friend? { friends.first { $0.id == id } }

    private func look(_ gift: Gift) -> PetFigure.Look {
        friend(gift.fromId)?.look ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)
    }

    private func kind(_ gift: Gift) -> String {
        gift.rare ? "treasure" : friend(gift.fromId)?.types.first ?? friend(gift.fromId)?.starter ?? "grass"
    }

    private func tint(_ gift: Gift) -> Color { ItemLook.tint(kind(gift)) }

    /// The centre of a box in the row (84 wide, 14 apart, the box itself 68 tall under 8 of padding).
    private func slotCentre(_ slot: Int) -> CGPoint {
        CGPoint(x: 2 + CGFloat(slot) * 98 + 42, y: 8 + 34)
    }

    /// Down to the tab bar, where the collection lives (its tab sits in the middle).
    private var dock: CGPoint {
        CGPoint(x: frame.width / 2, y: max(220, 830 - frame.minY))
    }

    private func present(_ gift: Gift, auto: Bool) {
        guard unwrapping == nil else { return }
        unwrapping = Unwrapping(id: gift.id, gift: gift, slot: gifts.firstIndex { $0.id == gift.id } ?? 0, auto: auto)
    }

    private func unwrap(_ u: Unwrapping) async -> GiftOpened? {
        let k = kind(u.gift)
        let out = await model.openGift(u.gift)
        if let out { found = Find(id: u.id, item: out.item, kind: k, slot: u.slot) }
        return out
    }

    /// The sheet is gone: the find leaves the empty spot on the shelf and dives toward the collection.
    private func sendOff() {
        guard let f = found else { return }
        found = nil
        guard !reduceMotion else { return }
        flight = f
        Task {
            try? await Task.sleep(for: .seconds(0.78))
            landed += 1
            try? await Task.sleep(for: .seconds(0.12))
            if flight == f { flight = nil }
        }
    }
}

/// Gold wrapping for a treasure.
private enum GiftPaper {
    static let goldLight = Color(red: 1, green: 0.86, blue: 0.42)
    static let gold = LinearGradient(colors: [goldLight, Color(red: 0.93, green: 0.62, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Pressing squeezes, letting go springs back.
private struct Squeeze: ButtonStyle {
    var amount: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? amount : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

private struct GiftBox: View {
    let gift: Gift
    let look: PetFigure.Look?
    var topper: String?
    let tint: Color
    /// Up in the sheet being unwrapped: only its outline stays behind.
    let away: Bool
    /// The first box hops now and then, so the row reads as something to tap.
    let beckon: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(gift.rare ? AnyShapeStyle(GiftPaper.gold) : AnyShapeStyle(tint.gradient))
                    // Ribbon: one band each way and a bow on top.
                    Rectangle().fill(.white.opacity(0.85)).frame(width: 9)
                    Rectangle().fill(.white.opacity(0.85)).frame(height: 9)
                    PixelGlyph(kind: .star, color: .white, size: 18)
                }
                .frame(width: 68, height: 68)
                .overlay(alignment: .bottomTrailing) {
                    if let look { PetFigure(look: look, size: 34).topper(topper, size: 34).offset(x: 12, y: 10) }
                }
                .conditionalEffect(.repeat(.shine(duration: 0.9), every: 2.6), condition: gift.rare && !away)
                .conditionalEffect(.repeat(.jump(height: 10), every: 3.2), condition: beckon)
                .scaleEffect(away ? 0.86 : 1)
                .opacity(away ? 0.35 : 1)
                .animation(Motion.base, value: away)
                Text(gift.fromName).font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).lineLimit(1)
            }
            .frame(width: 84)
        }
        .buttonStyle(Squeeze())
        .disabled(away)
        .sensoryFeedback(trigger: away) { _, new in new ? .impact(weight: .light) : nil }
        .accessibilityLabel(Text(gift.fromName))
        .accessibilityAddTraits(.isButton)
    }
}

/// A gift up close. Tap the box to tug the ribbon: each tug shakes it harder and thumps harder, the bow straining,
/// until the ribbon snaps. The lid flies off, a beam of light comes up out of the box and the find rises in it, while
/// the sender's pet hops out from behind and waves. A treasure adds a flash, turning rays, confetti and a second thump.
/// Tap anywhere afterwards and the find drops away as the sheet closes.
private struct GiftUnwrap: View {
    let gift: Gift
    let look: PetFigure.Look
    var topper: String?
    let kind: String
    let auto: Bool
    let open: @MainActor () async -> GiftOpened?

    enum Stage { case wrapped, opening, open }

    struct Tug {
        var angle = 0.0
        var lift = 0.0
        var squash = 1.0
    }

    static let tugsToOpen = 3

    @State private var stage = Stage.wrapped
    @State private var tugs = 0
    @State private var snapped = false
    @State private var opened: GiftOpened?
    @State private var lidOff = false
    @State private var lidGone = false
    @State private var beam = false
    @State private var risen = false
    @State private var flash = 0.0
    @State private var spin = false
    @State private var waves = 0
    @State private var goldBeat = 0
    @State private var failed = 0
    @State private var pocketed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var rare: Bool { gift.rare }
    private var tint: Color { ItemLook.tint(kind) }
    private var glow: Color { rare ? GiftPaper.goldLight : tint }
    private var paper: AnyShapeStyle { rare ? AnyShapeStyle(GiftPaper.gold) : AnyShapeStyle(tint.gradient) }

    private var present: some View {
        VStack(spacing: 14) {
            scene
            VStack(spacing: 6) {
                Text(opened?.itemName ?? " ")
                    .font(.title2.weight(.heavy))
                    .opacity(risen && !pocketed ? 1 : 0)
                    .offset(y: risen || reduceMotion ? 0 : 10)
                Text(gift.fromName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Tone.muted)
                    .opacity(pocketed ? 0 : 1)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture { if stage == .open { close() } }
        .overlay {
            if rare && lidOff { ConfettiBurst().allowsHitTesting(false) }
        }
        .interactiveDismissDisabled(stage == .opening)
    }

    var body: some View {
        present
            .sensoryFeedback(trigger: tugs) { (old: Int, new: Int) -> SensoryFeedback? in
                guard new > old, new < Self.tugsToOpen else { return nil }
                let weight: SensoryFeedback.Weight = new == 1 ? .light : .medium
                let strength: Double = 0.55 + 0.2 * Double(new)
                return SensoryFeedback.impact(weight: weight, intensity: strength)
            }
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 1), trigger: snapped) { _, on in on }
            .sensoryFeedback(.success, trigger: lidOff) { _, on in on }
            .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: goldBeat)
            .sensoryFeedback(.error, trigger: failed)
            .sensoryFeedback(.impact(weight: .light), trigger: pocketed) { _, on in on }
            .task { await openInDemo() }
    }

    private func openInDemo() async {
        guard auto else { return }
        do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
        snap()
    }

    // MARK: The scene

    /// Laid out around the centre: the box's bottom sits 151 below it, its top (under the lid) at 39, and the find
    /// floats 70 above it.
    private var scene: some View {
        ZStack {
            Rays(color: GiftPaper.goldLight)
                .frame(width: 380, height: 380)
                .rotationEffect(.degrees(spin ? 360 : 0))
                .animation(.linear(duration: 30).repeatForever(autoreverses: false), value: spin)
                .scaleEffect(rare && lidOff ? 1 : 0.3)
                .opacity(rare && lidOff && !pocketed ? 1 : 0)
                .offset(y: -70)
            lightBeam
            if lidOff {
                Particles(style: sparkles)
                    .frame(width: 320, height: 320)
                    .offset(y: -70)
            }
            find
            sender
            boxButton
            Circle().fill(glow).frame(width: 220, height: 220).blur(radius: 44)
                .opacity(flash)
                .offset(y: -50)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 420)
    }

    private var sparkles: Particles.Style {
        var s = Particles.Style.sparkles(rare ? [GiftPaper.goldLight, .white, .orange] : [.white, tint])
        if rare { s.count = 46 }
        return s
    }

    /// A cone of light standing on the open box, with motes drifting up in it.
    private var lightBeam: some View {
        ZStack {
            Beam()
                .fill(LinearGradient(colors: [glow.opacity(0), glow.opacity(rare ? 0.75 : 0.55)], startPoint: .top, endPoint: .bottom))
                .blur(radius: 6)
            if beam {
                Particles(style: .init(shape: .mote, count: rare ? 22 : 14, colors: [glow, .white], origin: .init(x: 0.5, y: 0.98), speed: 30...70, angle: -100 ... -80, gravity: -10, life: 1.6...2.6, size: 3...6, stream: true))
            }
        }
        .frame(width: 210, height: 250)
        .scaleEffect(x: beam ? 1 : 0.4, y: beam ? 1 : 0, anchor: .bottom)
        .opacity(beam && !pocketed ? 1 : 0)
        .offset(y: 39 - 125)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The find: hidden inside the box until it rises out of it, then bobbing gently in the beam.
    private var find: some View {
        ItemCoin(item: opened?.item ?? "", tint: tint, size: 116, rare: rare)
            .conditionalEffect(.repeat(.glow(color: glow, radius: 24), every: 1.8), condition: rare && risen && !reduceMotion)
            .phaseAnimator([0.0, -6.0]) { [reduceMotion] content, y in
                content.offset(y: reduceMotion ? 0 : y)
            } animation: { _ in .easeInOut(duration: 1.4) }
            .scaleEffect(pocketed ? 0.3 : (risen || reduceMotion ? 1 : 0.35))
            .offset(y: pocketed ? 280 : (risen || reduceMotion ? -70 : 80))
            .opacity(opened == nil || pocketed ? 0 : (reduceMotion && !risen ? 0 : 1))
            .accessibilityHidden(true)
    }

    /// The sender's pet: peeking out from behind the box, then hopping out beside it to wave.
    private var sender: some View {
        PetFigure(look: look, size: 72, action: lidOff ? .happy : .idle)
            .topper(topper, size: 72)
            .overlay(alignment: .topTrailing) {
                PixelIcon(name: "Wave", size: 24)
                    .rotationEffect(.degrees(waves.isMultiple(of: 2) ? 0 : 14))
                    .animation(.spring(duration: 0.3, bounce: 0.5), value: waves)
                    .scaleEffect(waves > 0 ? 1 : 0.3)
                    .opacity(waves > 0 && !pocketed ? 1 : 0)
                    .offset(x: 12, y: -6)
                    .animation(Motion.pop, value: waves > 0)
            }
            .keyframeAnimator(initialValue: 0.0, trigger: waves) { [reduceMotion] content, a in
                content.rotationEffect(.degrees(reduceMotion ? 0 : a), anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(-9, duration: 0.15)
                    SpringKeyframe(9, duration: 0.18)
                    SpringKeyframe(-6, duration: 0.18)
                    SpringKeyframe(6, duration: 0.18)
                    SpringKeyframe(0, duration: 0.2)
                }
            }
            .rotationEffect(.degrees(lidOff || reduceMotion ? 0 : -10), anchor: .bottom)
            .offset(x: lidOff ? -118 : -66, y: lidOff ? 115 : 112)
            .accessibilityHidden(true)
    }

    // MARK: The box

    private var boxButton: some View {
        let strength = 4 + 3 * Double(tugs)
        return Button(action: tug) {
            VStack(spacing: -4) {
                lid
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(paper)
                    .overlay {
                        // The shadow of the lid, and the ribbon band slipping off once it snaps.
                        LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.3))
                            .clipShape(.rect(cornerRadius: 18, style: .continuous))
                        Rectangle().fill(.white.opacity(0.9)).frame(width: 16)
                            .scaleEffect(y: snapped ? 0 : 1, anchor: .bottom)
                            .opacity(snapped ? 0 : 1)
                    }
                    .frame(width: 150, height: 112)
            }
            .contentShape(.rect)
            .keyframeAnimator(initialValue: Tug(), trigger: tugs) { [reduceMotion] content, t in
                content
                    .rotationEffect(.degrees(reduceMotion ? 0 : t.angle), anchor: .bottom)
                    .scaleEffect(x: reduceMotion ? 1 : 2 - t.squash, y: reduceMotion ? 1 : t.squash, anchor: .bottom)
                    .offset(y: reduceMotion ? 0 : t.lift)
            } keyframes: { [strength] _ in
                KeyframeTrack(\.angle) {
                    CubicKeyframe(-strength, duration: 0.07)
                    CubicKeyframe(strength * 0.8, duration: 0.1)
                    CubicKeyframe(-strength * 0.45, duration: 0.1)
                    SpringKeyframe(0, duration: 0.3, spring: .bouncy)
                }
                KeyframeTrack(\.squash) {
                    CubicKeyframe(0.9, duration: 0.06)
                    SpringKeyframe(1, duration: 0.4, spring: .bouncy)
                }
                KeyframeTrack(\.lift) {
                    CubicKeyframe(0, duration: 0.06)
                    CubicKeyframe(-strength * 0.9, duration: 0.12)
                    SpringKeyframe(0, duration: 0.35, spring: .bouncy)
                }
            }
            .conditionalEffect(.repeat(.jump(height: 8), every: 2.6), condition: stage == .wrapped && tugs == 0 && !auto && !reduceMotion)
            .conditionalEffect(.repeat(.wiggle(rate: .fast), every: 0.45), condition: stage == .opening && !reduceMotion)
            .conditionalEffect(.repeat(.glow(color: GiftPaper.goldLight, radius: 22), every: 1.8), condition: rare && stage != .open && !reduceMotion)
            .conditionalEffect(.repeat(.shine(duration: 0.9), every: 2.6), condition: rare && stage == .wrapped)
            .changeEffect(.shake(rate: .fast), value: failed, isEnabled: !reduceMotion)
            .opacity(pocketed ? 0 : 1)
        }
        .buttonStyle(Squeeze(amount: 0.95))
        .allowsHitTesting(stage == .wrapped)
        .offset(y: 78)
        .accessibilityLabel(Text(gift.fromName))
    }

    private var lid: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(paper)
            .overlay {
                Rectangle().fill(.white.opacity(0.9)).frame(width: 16)
                    .opacity(snapped ? 0 : 1)
            }
            .frame(width: 166, height: 38)
            .overlay(alignment: .top) { bow.offset(y: -15) }
            .shadow(color: .black.opacity(0.15), radius: 4, y: 3)
            .rotationEffect(.degrees(lidOff && !reduceMotion ? 35 : 0))
            .offset(x: lidOff && !reduceMotion ? 90 : 0, y: lidOff && !reduceMotion ? -230 : 0)
            .opacity(lidGone ? 0 : 1)
            .zIndex(1)
    }

    /// Two loops and a knot. Each tug lifts the loops further apart; when it snaps they fly off either way.
    private var bow: some View {
        ZStack {
            loop(-1)
            loop(1)
            Circle().fill(.white).frame(width: 14, height: 14)
                .scaleEffect(snapped ? 0.2 : 1)
                .opacity(snapped ? 0 : 1)
        }
        .scaleEffect(1 + 0.08 * Double(tugs))
    }

    private func loop(_ side: Double) -> some View {
        Ellipse()
            .strokeBorder(.white, lineWidth: 6)
            .frame(width: 34, height: 22)
            .offset(x: side * 15)
            .rotationEffect(.degrees(-side * (14 + 8 * Double(tugs))))
            .rotationEffect(.degrees(snapped && !reduceMotion ? side * 140 : 0))
            .offset(x: snapped && !reduceMotion ? side * 90 : 0, y: snapped && !reduceMotion ? -50 : 0)
            .opacity(snapped ? 0 : 1)
    }

    // MARK: Beats

    private func tug() {
        guard stage == .wrapped else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.5)) { tugs += 1 }
        if tugs >= Self.tugsToOpen {
            snap()
        } else {
            Sound.tap.play(volume: 0.25 + 0.15 * Float(tugs))
        }
    }

    /// The ribbon gives: it's opened on the server while the box trembles, for at least a moment so a fast answer
    /// still reads as "opening".
    private func snap() {
        guard stage == .wrapped else { return }
        stage = .opening
        withAnimation(.spring(duration: 0.5, bounce: 0.15)) { snapped = true }
        Sound.crack.play(volume: 0.5)
        Task {
            let started = ContinuousClock.now
            let out = await open()
            let left = .milliseconds(reduceMotion ? 0 : 450) - (ContinuousClock.now - started)
            if left > .zero { try? await Task.sleep(for: left) }
            if let out { reveal(out) } else { retie() }
        }
    }

    private func reveal(_ out: GiftOpened) {
        opened = out
        stage = .open
        Sound.chest.play()
        if reduceMotion {
            withAnimation(Motion.base) { lidOff = true; lidGone = true; beam = true; risen = true }
            waves += 1
            return
        }
        withAnimation(.spring(duration: 0.6, bounce: 0.2)) { lidOff = true }
        withAnimation(.easeIn(duration: 0.3).delay(0.2)) { lidGone = true }
        withAnimation(.easeOut(duration: 0.45).delay(0.05)) { beam = true }
        withAnimation(.spring(duration: 0.7, bounce: 0.35).delay(0.12)) { risen = true }
        if rare {
            withAnimation(.easeOut(duration: 0.12)) { flash = 0.85 }
            withAnimation(.easeOut(duration: 0.8).delay(0.15)) { flash = 0 }
            spin = true
        }
        Task {
            try? await Task.sleep(for: .seconds(0.35))
            if rare {
                goldBeat += 1
                Sound.star.play(volume: 0.5)
            }
            try? await Task.sleep(for: .seconds(0.3))
            waves += 1
            try? await Task.sleep(for: .seconds(1.2))
            if !pocketed { waves += 1 }
        }
    }

    /// It didn't open: the ribbon ties itself back, one tug short, so the next tap tries again.
    private func retie() {
        stage = .wrapped
        failed += 1
        withAnimation(.spring(duration: 0.45, bounce: 0.3)) {
            snapped = false
            tugs = Self.tugsToOpen - 1
        }
    }

    private func close() {
        guard stage == .open, !pocketed else { return }
        if reduceMotion {
            dismiss()
            return
        }
        withAnimation(.timingCurve(0.4, 0, 1, 1, duration: 0.28)) { pocketed = true }
        Task {
            try? await Task.sleep(for: .seconds(0.22))
            dismiss()
        }
    }
}

/// A light beam: wide at the top, narrowing down to the mouth of the box.
private struct Beam: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX + r.width * 0.3, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX - r.width * 0.3, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A collectible drawn as its symbol on a coloured disc.
private struct ItemCoin: View {
    let item: String
    let tint: Color
    var size: CGFloat
    var rare = false

    var body: some View {
        PixelIcon(name: ItemLook.pixel(item, kind: ""), size: size * 0.62)
            .frame(width: size, height: size)
            .background(tint.gradient, in: .circle)
            .shimmer(rare)
    }
}

/// The find leaving the shelf: it pops up from where its box was, then arcs down toward the collection tab, shrinking
/// and fading as it goes under the bar.
private struct FlyingFind: View {
    let find: GiftShelf.Find
    let from: CGPoint
    let to: CGPoint

    @State private var go = false

    struct Leg {
        var x = 0.0
        var y = 0.0
        var scale = 0.2
        var opacity = 0.0
    }

    var body: some View {
        let dx = Double(to.x - from.x)
        let dy = Double(to.y - from.y)
        ItemCoin(item: find.item, tint: ItemLook.tint(find.kind), size: 44)
            .keyframeAnimator(initialValue: Leg(), trigger: go) { [from] content, l in
                content
                    .scaleEffect(CGFloat(l.scale))
                    .opacity(l.opacity)
                    .offset(x: from.x - 22 + CGFloat(l.x), y: from.y - 22 + CGFloat(l.y))
            } keyframes: { [dx, dy] _ in
                KeyframeTrack(\.x) {
                    LinearKeyframe(0, duration: 0.16)
                    CubicKeyframe(dx, duration: 0.62)
                }
                KeyframeTrack(\.y) {
                    SpringKeyframe(-30, duration: 0.22, spring: .snappy)
                    CubicKeyframe(dy, duration: 0.56)
                }
                KeyframeTrack(\.scale) {
                    SpringKeyframe(1.15, duration: 0.22, spring: .bouncy)
                    CubicKeyframe(0.5, duration: 0.56)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(1, duration: 0.08)
                    LinearKeyframe(1, duration: 0.5)
                    LinearKeyframe(0, duration: 0.2)
                }
            }
            .onAppear { go = true }
            .accessibilityHidden(true)
    }
}
