import Pow
import PulselingKit
import SwiftUI

/// 图鉴: every wild species, and the collection book (things it found). Unknown ones are a question mark,
/// seen-but-not-caught ones a shadow. Tapping a monster zooms its page out of the tile.
struct DexScreen: View {
    let view: PetView
    @Namespace private var zoom
    @Namespace private var tabs
    @State private var filled = false
    @State private var page = UserDefaults.standard.string(forKey: "screen") == "dex-items" ? 1 : 0
    /// Show only this element type (nil: every monster).
    @State private var only: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12)]

    /// The element types in the roster, in roster order, each once.
    private var types: [String] {
        var met = Set<String>()
        return view.roster.map(\.element).filter { met.insert($0).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageSceneSlot(h: 16, top: 16, gap: 16)
                switcher
                if page == 0 { monsters.transition(.opacity) } else { CollectionBook(view: view).transition(.opacity) }
            }
            .padding(16)
            .animation(Motion.base, value: page)
        }
        .background(Tone.bg)
        .navigationTitle("图鉴")
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.1)) { filled = true } }
    }

    /// Monsters / collection: two icons in one glass control.
    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach([(0, "pawprint.fill"), (1, "sparkles")], id: \.0) { i, symbol in
                Button { page = i } label: {
                    Image(systemName: symbol)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(page == i ? Palette.ink : Palette.muted)
                        .background {
                            if page == i { Capsule().fill(Tone.card).matchedGeometryEffect(id: "on", in: tabs) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(i == 0 ? Text("野怪") : Text("收藏"))
                .accessibilityAddTraits(page == i ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Tone.chip, in: .capsule)
        .animation(Motion.pop, value: page)
        .sensoryFeedback(.selection, trigger: page)
    }

    @ViewBuilder
    private var monsters: some View {
        let captured = view.roster.filter(\.captured).count
        let types = self.types
        let active: String? = only.flatMap { t in types.contains(t) ? t : nil }
        let shown = active.map { t in view.roster.filter { $0.element == t } } ?? view.roster
        VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(filled ? captured : 0)").font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(filled ? captured : 0)))
                        // Read as one: "12 / 30 caught" (the real count, not the one still counting up).
                        .accessibilityLabel(Text(verbatim: "\(captured) ") + Text("/ \(view.roster.count) 已收服"))
                        .changeEffect(.rise(origin: .top) { Image(systemName: "sparkle").foregroundStyle(Palette.good) }, value: filled)
                    Text("/ \(view.roster.count) 已收服").font(.headline).foregroundStyle(Tone.muted)
                        .accessibilityHidden(true)
                    Spacer()
                    let shinies = view.roster.filter(\.shiny).count
                    if shinies > 0 {
                        Label(String(shinies), systemImage: "sparkles")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.yellow)
                            .symbolEffect(.pulse, options: .repeating)
                    }
                }
                ProgressBar(value: filled ? Double(captured) / Double(max(1, view.roster.count)) : 0, color: Palette.good, height: 10)
                    .accessibilityHidden(true)
                if types.count > 1 {
                    typeChips(types, active: active)
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(shown, id: \.id) { sp in
                        NavigationLink {
                            DexDetail(id: sp.id, name: sp.name, element: sp.element, typeName: sp.typeName, stars: sp.rarityStars, seen: sp.seen, caught: sp.captured, shiny: sp.shiny, seenOn: sp.seenOn, caughtOn: sp.caughtOn,
                                      bio: sp.bio, likeItems: sp.likes?.items ?? [], likeSpot: sp.likes?.spot, likeWhen: sp.likes?.when)
                                .navigationTransition(.zoom(sourceID: sp.id, in: zoom))
                        } label: {
                            tile(sp.id, name: sp.name, element: sp.element, stars: sp.rarityStars, seen: sp.seen, caught: sp.captured, shiny: sp.shiny)
                        }
                        .buttonStyle(PressScale())
                        .disabled(!sp.seen)
                        .matchedTransitionSource(id: sp.id, in: zoom)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
        }
    }

    /// One dot per element type in its colour, plus "all"; tapping the lit one again shows everyone.
    private func typeChips(_ types: [String], active: String?) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                typeChip(nil, active: active)
                ForEach(types, id: \.self) { t in
                    typeChip(t, active: active)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: active)
    }

    private func typeChip(_ t: String?, active: String?) -> some View {
        let on = active == t
        let color = t.map { Palette.type($0) } ?? Palette.ink
        let name: String? = t.map { t in view.roster.first { $0.element == t }?.typeName ?? t }
        return Button {
            withAnimation(reduceMotion ? nil : Motion.pop) { only = on ? nil : t }
        } label: {
            ZStack {
                if t == nil {
                    Circle().fill(Tone.chip)
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(on ? Palette.ink : Palette.muted)
                } else {
                    Circle().fill(color.gradient)
                }
            }
            .frame(width: 28, height: 28)
            .padding(4)
            .overlay { Circle().strokeBorder(color, lineWidth: 2).opacity(on ? 1 : 0) }
            .scaleEffect(on ? 1 : 0.86)
            .opacity(on || active == nil ? 1 : 0.45)
            .frame(width: 44, height: 44)
            .contentShape(.circle)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(name.map { Text($0) } ?? Text("全部显示"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func tile(_ id: String, name: String?, element: String, stars: Int, seen: Bool, caught: Bool, shiny: Bool = false) -> some View {
        VStack(spacing: 6) {
            if seen {
                PetFigure(look: .wild(id: id, caught: caught), size: 68)
                    .shimmer((caught && stars >= 3) || shiny)
                    .overlay(alignment: .topTrailing) {
                        if shiny {
                            Image(systemName: "sparkle").font(.caption.weight(.bold)).foregroundStyle(.yellow)
                                .symbolEffect(.pulse, options: .repeating)
                        }
                    }
            } else {
                Image(systemName: "questionmark").font(.title2.weight(.semibold)).foregroundStyle(Palette.faint).frame(width: 68, height: 68)
            }
            Text(caught ? (name ?? "") : "？？？")
                .font(.caption.weight(.semibold))
                .foregroundStyle(caught ? Palette.ink : Palette.muted)
                .lineLimit(1)
            Text(String(repeating: "★", count: stars)).font(.caption2).foregroundStyle(.yellow)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(caught ? Palette.type(element).opacity(0.13) : Palette.card, in: .rect(cornerRadius: 20, style: .continuous))
        // Caught: its name; seen: met; never seen: question marks. Then its stars (and shiny).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caught ? Text(name ?? "") : seen ? Text("遇见") : Text(verbatim: "？？？"))
        .accessibilityValue(shiny ? Text("\(stars) 星") + Text(verbatim: ", ") + Text("闪光") : Text("\(stars) 星"))
        .scrollTransition(.interactive, axis: .vertical) { content, phase in
            content.opacity(phase.isIdentity ? 1 : 0.5).scaleEffect(phase.isIdentity ? 1 : 0.92)
        }
    }
}

/// One species: big on its type's sky, breathing; tap it and it hops and sings (or, still a shadow, shakes its
/// question mark). Its rarity fills in star by star, and the day it was met leads to the day it was caught.
struct DexDetail: View {
    let id: String
    let name: String?
    let element: String
    let typeName: String
    let stars: Int
    let seen: Bool
    let caught: Bool
    var shiny = false
    var seenOn: String?
    var caughtOn: String?
    /// A line about it, once caught.
    var bio: String?
    /// What brings it to the island (docs/design/18): things, a place, a time of day. Shown as pictures while it's uncaught.
    var likeItems: [String] = []
    var likeSpot: String?
    var likeWhen: String?

    private let size: CGFloat = 190
    @Environment(\.dismiss) private var dismiss

    /// Idle: a slow breath (and the halo and the question mark sway with it).
    @State private var breathe = false
    /// Hop: how high it is (negative is up) and its squash and stretch.
    @State private var lift: CGFloat = 0
    @State private var squash: CGFloat = 1
    @State private var hops = 0
    @State private var lands = 0
    @State private var hopTask: Task<Void, Never>?
    /// Taps on a shadow it hasn't caught yet.
    @State private var pokes = 0
    /// Its shiny colours (only for one caught shiny); on by default, it's the one you have.
    @State private var shinyOn = true
    /// How many rarity stars have filled in, and how far the met → caught line has drawn (0, 1 eye, 2 ball).
    @State private var litStars = 0
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color { Palette.type(element) }
    private var showShiny: Bool { caught && shiny && shinyOn }

    /// What brings this type out more, as one picture (the dex never explains it in words).
    private var lure: String {
        ["grass": "figure.walk", "water": "bed.double.fill", "shadow": "moon.zzz.fill", "fire": "flame.fill",
         "fighting": "dumbbell.fill", "flying": "figure.run", "electric": "bolt.heart.fill", "ground": "figure.stairs", "dragon": "sparkles"][element] ?? "sparkles"
    }

    private var likes: some View {
        HStack(spacing: 8) {
            ForEach(likeItems, id: \.self) { item in
                if let ui = UIImage(named: "world-i-\(item)") {
                    Image(uiImage: ui).interpolation(.none).resizable().scaledToFit()
                        .frame(width: 30, height: 30)
                        .frame(width: 52, height: 52)
                        .background(tint.opacity(0.16), in: .rect(cornerRadius: 14, style: .continuous))
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            if let spot = likeSpot, let symbol = Self.spotSymbols[spot] { likeChip(symbol) }
            if let when = likeWhen, let symbol = Self.whenSymbols[when] { likeChip(symbol) }
        }
        .accessibilityHidden(true)
    }

    private func likeChip(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.title3.weight(.semibold))
            .foregroundStyle(tint)
            .frame(width: 52, height: 52)
            .background(tint.opacity(0.16), in: .rect(cornerRadius: 14, style: .continuous))
    }

    private static let spotSymbols = ["fire": "flame.fill", "pond": "drop.fill", "garden": "leaf.fill", "rock": "mountain.2.fill"]
    /// "any" has no picture: it comes whenever.
    private static let whenSymbols = ["morning": "sunrise.fill", "day": "sun.max.fill", "evening": "sunset.fill", "night": "moon.stars.fill"]

    private func short(_ d: String) -> String { d.dropFirst(5).replacingOccurrences(of: "-", with: "/") }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hero
                Text(caught ? (name ?? "") : "？？？").font(.largeTitle.weight(.bold))
                HStack(spacing: 10) {
                    Pill(text: typeName, color: tint)
                    rarity
                }
                if caught, let bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(.callout, design: .serif))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                        .transition(.opacity)
                }
                journey
                    .padding(.top, 4)
                // Not caught yet: what to set out, where, and when, as pictures; then what to do more of to meet it.
                if !caught, !likeItems.isEmpty { likes }
                if !caught {
                    Image(systemName: lure)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(tint.gradient, in: .circle)
                        .symbolEffect(.pulse, options: .repeating)
                }
            }
            .padding(.bottom, 32)
        }
        .background(Tone.bg)
        .ignoresSafeArea(.container, edges: .top)
        // The system's back button would be glass over the sky: a paper one, beside the book's strap.
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: { Image(systemName: "chevron.left").font(.body.weight(.bold)).frame(width: 40, height: 40) }
                .buttonStyle(PressScale())
                .glassCircle()
                .accessibilityLabel(Text("返回"))
                .padding(.leading, JournalCloseButton.width + 22)
                .padding(.top, 14)
        }
        .task { await reveal() }
        .onDisappear { hopTask?.cancel() }
    }

    // MARK: Hero

    private var hero: some View {
        ZStack(alignment: .bottom) {
            SkyMesh(type: element, hour: 12).accessibilityHidden(true)
            // A soft glow of its colour behind it (gold while shiny), breathing with it.
            Circle()
                .fill(RadialGradient(colors: [(showShiny ? Color.yellow : tint).opacity(caught ? 0.6 : 0.3), .clear], center: .center, startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 300)
                .scaleEffect(breathe ? 1.06 : 0.94)
                .padding(.bottom, 20)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            Hill().fill(Tone.bg).frame(height: 70).accessibilityHidden(true)
            monster.padding(.bottom, 30)
        }
        .frame(height: 360)
        .overlay(alignment: .bottomTrailing) {
            if caught && shiny { shinyToggle.padding(.trailing, 20).padding(.bottom, 8) }
        }
    }

    private var monster: some View {
        PetFigure(look: .wild(id: id, caught: caught), size: size)
            .shimmer(showShiny)
            .overlay(alignment: .topTrailing) {
                if showShiny {
                    Image(systemName: "sparkle").font(.title2.weight(.bold)).foregroundStyle(.yellow)
                        .symbolEffect(.pulse, options: .repeating)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottomLeading) {
                if showShiny {
                    Image(systemName: "sparkle").font(.headline.weight(.bold)).foregroundStyle(.yellow)
                        .symbolEffect(.pulse, options: .repeating)
                        .padding(.bottom, size * 0.2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay {
                if !caught { mystery }
            }
            .scaleEffect(x: 2 - squash, y: squash, anchor: .bottom)
            .scaleEffect(x: 1, y: breathe ? 1.025 : 0.99, anchor: .bottom)
            .offset(y: lift)
            .background(alignment: .bottom) {
                // Its shadow stays on the ground and shrinks while it's in the air.
                Ellipse()
                    .fill(.black.opacity(0.16))
                    .frame(width: size * 0.5, height: size * 0.07)
                    .blur(radius: 2)
                    .scaleEffect(1 + lift / 160)
                    .offset(y: -size * 0.04)
            }
            .changeEffect(.spray(origin: .top) { Image(systemName: "music.note").font(.title3.weight(.bold)).foregroundStyle(tint) }, value: hops, isEnabled: !reduceMotion)
            .changeEffect(.spray(origin: .center) { Image(systemName: "sparkle").foregroundStyle(.yellow) }, value: shinyOn, isEnabled: shinyOn && !reduceMotion)
            .changeEffect(.shake(rate: .fast), value: pokes, isEnabled: !reduceMotion)
            .contentShape(.rect)
            .onTapGesture { poke() }
            .sensoryFeedback(.impact(weight: .light), trigger: hops)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.6), trigger: lands)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: pokes)
            .sound(.tap, trigger: hops, volume: 0.4)
            .accessibilityElement()
            .accessibilityLabel(Text("摸摸它"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { poke() }
    }

    /// Not caught yet: a big question mark over its shadow, swaying; it jumps when the shadow is poked.
    private var mystery: some View {
        Image(systemName: "questionmark")
            .font(.system(size: size * 0.3, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: tint.opacity(0.8), radius: 8)
            .rotationEffect(.degrees(reduceMotion ? 0 : (breathe ? 9 : -9)), anchor: .bottom)
            .symbolEffect(.bounce, value: pokes)
            .offset(y: -size * 0.08)
            .accessibilityHidden(true)
    }

    private var shinyToggle: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.pop) { shinyOn.toggle() }
        } label: {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(shinyOn ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(Palette.muted))
                .symbolEffect(.bounce, value: shinyOn)
                .frame(width: 48, height: 48)
                .glassCircle()
        }
        .buttonStyle(PressScale())
        .sensoryFeedback(.selection, trigger: shinyOn)
        .accessibilityLabel(Text("闪光"))
        .accessibilityAddTraits(shinyOn ? .isSelected : [])
    }

    // MARK: Rarity

    /// Its stars, outlined at first, filling in one by one with a tick each.
    private var rarity: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(stars, 0), id: \.self) { i in
                let on = i < litStars
                Image(systemName: on ? "star.fill" : "star")
                    .foregroundStyle(on ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(Palette.faint))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: on)
            }
        }
        .font(.headline)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: litStars)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("稀有度"))
        .accessibilityValue(Text("\(max(stars, 0)) 星"))
    }

    // MARK: Met → caught

    /// The day it was first met (an eye) and the day it was caught (a ball), joined by a line drawn from one to
    /// the other; still dotted, and the ball a grey outline, while it's not caught.
    private var journey: some View {
        HStack(alignment: .top, spacing: 6) {
            node(date: seenOn, shown: step >= 1, label: Text("遇见")) {
                Image(systemName: "eye.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
            }
            TrailLine()
                .stroke(caught ? tint : Palette.faint, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: caught ? [] : [1, 7]))
                .frame(width: 84, height: 48)
                .scaleEffect(x: step >= 2 ? 1 : 0.001, y: 1, anchor: .leading)
                .accessibilityHidden(true)
            node(date: caughtOn, shown: step >= 2, filled: caught, label: Text("已收服")) {
                CaptureBall(color: tint)
                    .saturation(caught ? 1 : 0)
                    .opacity(caught ? 1 : 0.35)
            }
        }
        .sensoryFeedback(.success, trigger: caught && step == 2)
    }

    private func node<Icon: View>(date: String?, shown: Bool, filled: Bool = true, label: Text, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 6) {
            icon()
                .frame(width: 48, height: 48)
                .background {
                    if filled {
                        Circle().fill(tint.gradient)
                    } else {
                        Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])).foregroundStyle(Palette.faint)
                    }
                }
            Text(verbatim: date.map(short) ?? "--/--")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Tone.muted)
                .opacity(date == nil ? 0 : 1)
        }
        .scaleEffect(shown ? 1 : 0.5)
        .opacity(shown ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: date ?? ""))
        .accessibilityHidden(date == nil && !filled)
    }

    // MARK: Motion

    /// On arrival (after the zoom has landed): start breathing, fill the stars, then draw met → caught.
    private func reveal() async {
        guard !reduceMotion else {
            litStars = stars
            step = 2
            return
        }
        try? await Task.sleep(for: .milliseconds(380))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true }
        var n = 0
        while n < stars {
            try? await Task.sleep(for: .milliseconds(130))
            guard !Task.isCancelled else { return }
            n += 1
            withAnimation(Motion.pop) { litStars = n }
        }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.pop) { step = 1 }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        withAnimation(Motion.slow) { step = 2 }
    }

    /// Caught: it crouches, hops and lands with a little bounce, singing. A shadow just shakes.
    private func poke() {
        guard caught else {
            pokes += 1
            return
        }
        hops += 1
        guard !reduceMotion else { return }
        hopTask?.cancel()
        hopTask = Task {
            withAnimation(.spring(duration: 0.12, bounce: 0)) { squash = 0.86; lift = 0 }
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.26, bounce: 0.2)) { squash = 1.08; lift = -size * 0.24 }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.42, bounce: 0.55)) { squash = 1; lift = 0 }
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            lands += 1
        }
    }
}

/// A straight line across the middle of its frame (the met → caught trail).
private struct TrailLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 4, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX - 4, y: rect.midY))
        return p
    }
}

/// A little capture ball: the top half in the monster's colour, a band and a button.
private struct CaptureBall: View {
    let color: Color
    private let ink = Color(white: 0.15)

    var body: some View {
        ZStack {
            Circle().fill(.white)
            Circle().trim(from: 0.5, to: 1).fill(color)
            Rectangle().fill(ink).frame(height: 2.5)
            Circle().fill(.white).frame(width: 9, height: 9)
                .overlay { Circle().strokeBorder(ink, lineWidth: 2) }
        }
        .frame(width: 26, height: 26)
        .clipShape(.circle)
        .overlay { Circle().strokeBorder(ink, lineWidth: 2) }
    }
}

/// Press feedback for tappable tiles: a quick shrink that springs back.
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.pop, value: configuration.isPressed)
    }
}

/// The collection book: everything it can find, by type; found ones in colour with a count, the rest an outline.
struct CollectionBook: View {
    let view: PetView
    @State private var shown = false
    @AppStorage(Decor.key) private var decor = ""

    private struct Item { let id: String; let name: String; let count: Int }
    private struct Group { let type: String; let items: [Item] }

    private var groups: [Group] {
        var order: [String] = []
        var by: [String: [Item]] = [:]
        for item in view.itemBook {
            if by[item.kind] == nil { order.append(item.kind) }
            by[item.kind, default: []].append(Item(id: item.id, name: item.name, count: item.count))
        }
        return order.map { Group(type: $0, items: by[$0] ?? []) }
    }

    var body: some View {
        let found = view.itemBook.filter { $0.count > 0 }.count
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(shown ? found : 0)").font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: Double(shown ? found : 0)))
                Text("/ \(view.itemBook.count)").font(.headline).foregroundStyle(Tone.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(found) / \(view.itemBook.count)"))
            ForEach(groups, id: \.type) { group in
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 12) {
                    ForEach(group.items, id: \.id) { item in
                        ItemTile(id: item.id, name: item.name, type: group.type, count: item.count, placed: Decor.ids(decor).contains(item.id)) {
                            decor = Decor.toggled(decor, item.id)
                        }
                    }
                }
            }
        }
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.1)) { shown = true } }
    }
}

private struct ItemTile: View {
    let id: String
    let name: String
    let type: String
    let count: Int

    /// On the hill on 今天 (tap a found one to put it there or take it back).
    var placed = false
    var toggle: () -> Void = {}

    private var tint: Color { ItemLook.tint(type) }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: ItemLook.symbol(id))
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(count > 0 ? AnyShapeStyle(.white) : AnyShapeStyle(Palette.faint))
                    .frame(width: 64, height: 64)
                    .background {
                        if count > 0 {
                            Circle().fill(tint.gradient)
                        } else {
                            Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])).foregroundStyle(Palette.faint)
                        }
                    }
                    .shimmer(count > 0 && type == "treasure")
                if placed {
                    Image(systemName: "house.fill").font(.caption2.weight(.bold))
                        .padding(4).background(Palette.accent, in: .circle).foregroundStyle(.white)
                        .offset(x: 4, y: -4)
                        .transition(.scale.combined(with: .opacity))
                } else if count > 1 {
                    Text("\(count)").font(.caption2.weight(.heavy).monospacedDigit())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Tone.ink, in: .capsule)
                        .foregroundStyle(Tone.bg)
                        .offset(x: 4, y: -4)
                }
            }
            Text(count > 0 ? name : "？？？").font(.caption2.weight(.semibold)).foregroundStyle(count > 0 ? Palette.ink : Palette.muted).lineLimit(1)
        }
        .frame(width: 76)
        .contentShape(.rect)
        .onTapGesture { if count > 0 { toggle() } }
        .animation(Motion.pop, value: placed)
        .sensoryFeedback(.selection, trigger: placed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 0 ? Text(name) : Text(verbatim: "？？？"))
        .accessibilityValue(placed ? Text("在小山坡上") : count > 1 ? Text(verbatim: "×\(count)") : Text(verbatim: ""))
        .accessibilityAddTraits(count > 0 ? .isButton : [])
    }
}

/// One SF Symbol per collectible.
enum ItemLook {
    static func tint(_ kind: String) -> Color {
        if kind == "treasure" { return Color(red: 0.95, green: 0.72, blue: 0.2) }
        if kind == "challenge" { return Color(red: 0.86, green: 0.36, blue: 0.62) }
        if kind == "friends" { return Color(red: 0.95, green: 0.45, blue: 0.55) }
        if PlaceLook.isPlace(kind) { return PlaceLook.color(kind) }
        return Palette.type(kind)
    }

    static func symbol(_ id: String) -> String {
        [
            "squad-banner": "flag.fill", "friend-band": "heart.circle.fill",
            "clover": "leaf.fill", "acorn": "tree.fill", "bud": "camera.macro",
            "shell": "fossil.shell.fill", "dewdrop": "drop.fill", "blue-pebble": "circle.hexagongrid.fill",
            "moonstone": "moon.fill", "night-jasmine": "camera.filters", "star-shard": "sparkle",
            "flint": "flame", "warm-ember": "flame.fill", "maple-leaf": "leaf",
            "wristband": "bandage.fill", "tiny-dumbbell": "dumbbell.fill", "glove-buckle": "figure.boxing",
            "white-feather": "wind", "dandelion": "sun.dust.fill", "pinwheel": "fan.fill",
            "battery-stone": "battery.100.bolt", "copper-wire": "bolt.horizontal.fill", "storm-cloud": "cloud.bolt.fill",
            "fossil": "fossil.shell", "pottery-shard": "cup.and.saucer.fill", "gold-sand": "hourglass",
            "hill-flower": "camera.macro.circle.fill", "kite-string": "scribble.variable", "cloud-wisp": "cloud.fill",
            "campfire-stone": "flame.circle.fill", "climbing-rope": "lasso", "crystal-chunk": "rhombus.fill",
            "static-fluff": "circle.dotted.circle", "thunder-bead": "smallcircle.filled.circle", "lightning-feather": "bolt.fill",
            "trail-badge": "shoeprints.fill", "summit-flag": "flag.fill", "night-cap": "moon.zzz.fill",
            "sun-dial": "sun.max.fill", "medal": "medal.fill", "pillow-star": "star.fill",
            "map-piece": "map.fill", "golden-acorn": "crown.fill", "rainbow-shell": "rainbow", "star-sand": "sparkles", "glowing-stone": "diamond.fill",
        ][id] ?? "questionmark"
    }
}

/// Expedition places: a colour (the element it's drawn in) and a landmark symbol.
enum PlaceLook {
    static func isPlace(_ id: String) -> Bool { ["wind-hill", "rock-camp", "thunder-peak"].contains(id) }

    static func color(_ id: String) -> Color {
        switch id {
        case "wind-hill": Palette.type("flying")
        case "rock-camp": Palette.type("ground")
        default: Palette.type("electric")
        }
    }

    static func symbol(_ id: String) -> String {
        switch id {
        case "wind-hill": "wind"
        case "rock-camp": "tent.fill"
        default: "cloud.bolt.fill"
        }
    }
}

/// Up to three keepsakes set out on the hill on 今天, kept on the phone ("id,id,id"). Putting a fourth one out takes
/// the oldest back in.
enum Decor {
    static let key = "decor"
    static let max = 3

    static func ids(_ stored: String) -> [String] { stored.split(separator: ",").map(String.init) }

    static func toggled(_ stored: String, _ id: String) -> String {
        var list = ids(stored)
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        return list.suffix(max).joined(separator: ",")
    }
}
