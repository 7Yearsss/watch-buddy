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
            .animation(reduceMotion ? nil : Motion.base, value: page)
        }
        .background(Tone.bg)
        .navigationTitle("图鉴")
        .onAppear { withAnimation(reduceMotion ? nil : Motion.slow) { filled = true } }
    }

    /// Monsters / collection: two pixel icons in one paper strip; the lit one sits in a raised box.
    private var switcher: some View {
        HStack(spacing: 6) {
            ForEach([(0, "journal-tab-pet"), (1, "pi-Bag")], id: \.0) { i, icon in
                Button { page = i } label: {
                    Label {
                        (i == 0 ? Text("野怪") : Text("收藏"))
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                    } icon: {
                        PixelIcon(name: icon, size: 20, prefix: "").accessibilityHidden(true)
                    }
                        .padding(.horizontal, 4)
                        .opacity(page == i ? 1 : 0.55)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if page == i {
                                NotchRect(notch: 4).fill(Paper.card).overlay { NotchRect(notch: 4).stroke(Paper.ink, lineWidth: 2) }
                                    .matchedGeometryEffect(id: "on", in: tabs)
                            }
                        }
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(i == 0 ? Text("野怪") : Text("收藏"))
                .accessibilityAddTraits(page == i ? .isSelected : [])
            }
        }
        .padding(4)
        .background(NotchRect(notch: 4).fill(Paper.well.opacity(0.4)))
        .animation(reduceMotion ? nil : Motion.pop, value: page)
        .sensoryFeedback(.selection, trigger: page)
    }

    @ViewBuilder
    private var monsters: some View {
        let captured = view.roster.filter(\.captured).count
        let types = self.types
        let active: String? = only.flatMap { t in types.contains(t) ? t : nil }
        let shown = Array(view.roster.enumerated()).filter { active == nil || $0.element.element == active }
        let next = shown.filter {
            $0.element.seen && !$0.element.captured && (1...2).contains($0.element.hearts ?? 0)
        }.max {
            ($0.element.hearts ?? 0) < ($1.element.hearts ?? 0)
        }
        VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(filled ? captured : 0)").font(PixelFont.font(32)).foregroundStyle(Paper.ink)
                        .contentTransition(.numericText(value: Double(filled ? captured : 0)))
                        // Read as one: "12 / 30 caught" (the real count, not the one still counting up).
                        .accessibilityLabel(Text(verbatim: "\(captured) ") + Text("/ \(view.roster.count) 已收服"))
                    Text("/ \(view.roster.count) 已收服").font(PixelFont.font(16)).foregroundStyle(Paper.soft)
                        .accessibilityHidden(true)
                    Spacer()
                    let shinies = view.roster.filter(\.shiny).count
                    if shinies > 0 {
                        HStack(spacing: 4) {
                            PixelGlyph(kind: .star, color: ItemLook.gold, size: 16)
                            Text(verbatim: "\(shinies)").font(PixelFont.font(16)).foregroundStyle(Paper.ink)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("闪光"))
                        .accessibilityValue(Text(verbatim: "\(shinies)"))
                    }
                }
                PixelBar(value: filled ? Double(captured) / Double(max(1, view.roster.count)) : 0, segments: 24, height: 12)
                    .accessibilityHidden(true)
                if types.count > 1 {
                    typeChips(types, active: active)
                }
                if let next {
                    entry(at: next.offset, featured: true)
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(shown, id: \.element.id) { index, _ in
                        entry(at: index, featured: false)
                    }
                }
        }
    }

    private func entry(at index: Int, featured: Bool) -> some View {
        let sp = view.roster[index]
        let source = featured ? "featured-\(sp.id)" : sp.id
        return NavigationLink {
            DexDetail(id: sp.id, name: sp.name, element: sp.element, typeName: sp.typeName, stars: sp.rarityStars,
                      seen: sp.seen, caught: sp.captured, shiny: sp.shiny, seenOn: sp.seenOn, caughtOn: sp.caughtOn,
                      how: (sp.how ?? nil)?.rawValue, hearts: sp.hearts ?? 0,
                      bio: sp.bio, likeItems: sp.likes?.items ?? [], likeSpot: sp.likes?.spot,
                      likeWhen: sp.likes?.when, land: sp.land ?? nil)
                .navigationTransition(.zoom(sourceID: source, in: zoom))
        } label: {
            if featured {
                HStack(spacing: 12) {
                    PetFigure(look: .wild(id: sp.id, caught: false), size: 44)
                        .frame(width: 58, height: 58)
                        .background(Palette.type(sp.element).opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("快成朋友了").font(.subheadline.weight(.heavy)).foregroundStyle(Paper.ink)
                        HStack(spacing: 6) {
                            PixelGlyph(kind: .heart, color: Paper.fire, size: 14).accessibilityHidden(true)
                            Text("\(sp.hearts ?? 0)/3").font(.caption.weight(.semibold).monospacedDigit())
                        }
                        .foregroundStyle(Paper.soft)
                        .accessibilityLabel(Text("好感"))
                        .accessibilityValue(Text(verbatim: "\(sp.hearts ?? 0)/3"))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
                        .accessibilityHidden(true)
                }
                .padding(9)
                .background(Paper.card, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityElement(children: .combine)
            } else {
                tile(sp.id, name: sp.name, element: sp.element, stars: sp.rarityStars, seen: sp.seen, caught: sp.captured, shiny: sp.shiny)
            }
        }
        .buttonStyle(PressScale())
        .disabled(!sp.seen)
        .matchedTransitionSource(id: source, in: zoom)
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
            PixelIcon(name: t.map { ItemLook.kindIcon($0) } ?? "Interact", size: 22)
                .frame(width: 34, height: 34)
                .pixelBox(fill: t == nil ? Paper.card : color.opacity(0.3), border: on ? Paper.ink : Paper.soft.opacity(0.35))
                .scaleEffect(on ? 1 : 0.9)
                .opacity(on || active == nil ? 1 : 0.5)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(name.map { Text($0) } ?? Text("全部显示"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func tile(_ id: String, name: String?, element: String, stars: Int, seen: Bool, caught: Bool, shiny: Bool = false) -> some View {
        VStack(spacing: 6) {
            if seen {
                PetFigure(look: .wild(id: id, caught: caught), size: 68)
                    .shimmer(!reduceMotion && ((caught && stars >= 3) || shiny))
                    .overlay(alignment: .topTrailing) {
                        if shiny { PixelGlyph(kind: .star, color: ItemLook.gold, size: 14) }
                    }
            } else {
                // never met: a fainter shadow, so you can see what's out there
                PetFigure(look: .wild(id: id, caught: false), size: 68).opacity(0.5)
            }
            Text(caught ? (name ?? "") : "？？？")
                .font(.caption.weight(.semibold))
                .foregroundStyle(caught ? Paper.ink : Paper.soft)
                .lineLimit(1)
            HStack(spacing: 2) {
                ForEach(0..<max(stars, 0), id: \.self) { _ in PixelGlyph(kind: .star, color: ItemLook.gold, size: 9) }
            }
            .frame(height: 9)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .pixelBox(fill: caught ? Paper.card.mix(with: Palette.type(element), by: 0.2) : Paper.sheet.mix(with: Paper.well, by: 0.35),
                  border: caught ? Paper.ink : Paper.soft.opacity(0.35), notch: 6)
        // Caught: its name; seen: met; never seen: question marks. Then its stars (and shiny).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caught ? Text(name ?? "") : seen ? Text("遇见") : Text(verbatim: "？？？"))
        .accessibilityValue(shiny ? Text("\(stars) 星") + Text(verbatim: ", ") + Text("闪光") : Text("\(stars) 星"))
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
    /// How it joined: beat / visit / greet / egg.
    var how: String?
    /// Hearts with it; three befriend it.
    var hearts = 0
    /// A line about it, once caught.
    var bio: String?
    /// What brings it to the island (docs/design/18): things, a place, a time of day. Shown as pictures while it's uncaught.
    var likeItems: [String] = []
    var likeSpot: String?
    var likeWhen: String?
    /// The place it lives in (docs/design/35): met there by boat, not lured home.
    var land: String?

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
        let table: [String: String] = ["grass": "Boot", "water": "Potion", "shadow": "Moon", "fire": "Fireball", "fighting": "AttackUpgrade",
                                       "flying": "BookWind", "electric": "Heal", "ground": "DefenseUpgrade", "dragon": "OrbLight"]
        return table[element] ?? "OrbLight"
    }

    private var likes: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("喜欢").font(.subheadline.weight(.heavy))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], spacing: 8) {
                ForEach(likeItems, id: \.self) { item in
                    if let ui = UIImage(named: "world-i-\(item)") {
                        VStack(spacing: 4) {
                            Image(uiImage: ui).interpolation(.none).resizable().scaledToFit()
                                .frame(width: 26, height: 26)
                                .accessibilityHidden(true)
                            Text(PocketSheet.name(item)).font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Palette.type(element).opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
            if let spot = likeSpot, let icon = Self.spotSymbols[spot] {
                Label {
                    Text(LureSheet.title(spot))
                } icon: {
                    PixelIcon(name: icon, size: 19).accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
            }
            if let when = likeWhen, let icon = Self.whenSymbols[when], let word = Self.whenNames[when] {
                Label { Text(word) } icon: { PixelIcon(name: icon, size: 19).accessibilityHidden(true) }
                    .font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(Paper.ink)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paper.card, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 20)
    }

    private static let spotSymbols = ["fire": "Fireball", "pond": "Water", "garden": "Plant", "rock": "Mine"]
    /// "any" has no picture: it comes whenever.
    private static let whenSymbols = ["morning": "Mist", "day": "Sun", "evening": "OrbFire", "night": "Moon"]

    private static let whenNames: [String: LocalizedStringKey] = [
        "morning": "早上", "day": "白天", "evening": "傍晚", "night": "夜里",
    ]

    private func short(_ d: String) -> String { d.dropFirst(5).replacingOccurrences(of: "-", with: "/") }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hero
                Text(caught ? (name ?? "") : "？？？").font(PixelFont.font(32)).foregroundStyle(Paper.ink)
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        PixelIcon(name: ItemLook.kindIcon(element), size: 20)
                        Text(verbatim: typeName).font(PixelFont.font(16)).foregroundStyle(Paper.ink)
                    }
                    .padding(.horizontal, 10).frame(height: 32)
                    .pixelBox(fill: tint.opacity(0.25), notch: 4)
                    if let land {
                        HStack(spacing: 6) {
                            Image(systemName: Trips.symbol(land)).font(.subheadline)
                            Text(Trips.name(land)).font(PixelFont.font(16))
                        }
                        .foregroundStyle(Paper.ink)
                        .padding(.horizontal, 10).frame(height: 32)
                        .pixelBox(fill: Paper.well.opacity(0.4), notch: 4)
                    }
                    rarity
                }
                if caught, let bio, !bio.isEmpty {
                    Text(bio)
                        .font(.system(.callout, design: .serif))
                        .foregroundStyle(Paper.soft)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                        .transition(.opacity)
                }
                journey
                    .padding(.top, 4)
                if !caught, hearts > 0 { heartRow }
                // Not caught yet: what to set out, where, and when, as pictures; then what to do more of to meet it.
                if !caught, land == nil, !likeItems.isEmpty { likes }
                if !caught, land == nil {   // a resident is met by boat, not lured
                    PixelIcon(name: lure, size: 36)
                        .frame(width: 64, height: 64)
                        .pixelBox(fill: tint.opacity(0.3), notch: 6)
                }
            }
            .padding(.bottom, 32)
        }
        // pushed out of the book's pages it would fall back to the plain white: the journal's paper instead, light
        .background(Paper.sheet)
        .environment(\.inJournal, true)
        .environment(\.colorScheme, .light)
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
            Hill().fill(Paper.sheet).frame(height: 70).accessibilityHidden(true)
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
                    PixelGlyph(kind: .star, color: ItemLook.gold, size: 28)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottomLeading) {
                if showShiny {
                    PixelGlyph(kind: .star, color: ItemLook.gold, size: 18)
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
            .changeEffect(.spray(origin: .top) { PixelIcon(name: "Sing", size: 22) }, value: hops, isEnabled: !reduceMotion)
            .changeEffect(.spray(origin: .center) { PixelGlyph(kind: .star, color: ItemLook.gold, size: 14) }, value: shinyOn, isEnabled: shinyOn && !reduceMotion)
            .changeEffect(.shake(rate: .fast), value: pokes, isEnabled: !reduceMotion)
            .contentShape(.rect)
            .onTapGesture { poke() }
            .sensoryFeedback(.impact(weight: .light), trigger: hops)
            .sensoryFeedback(.impact(weight: .medium, intensity: 0.6), trigger: lands)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: pokes)
            .sound(.pat, trigger: hops, volume: 0.5)
            .accessibilityElement()
            .accessibilityLabel(Text("摸摸它"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { poke() }
    }

    /// Not caught yet: a big question mark over its shadow, swaying; it jumps when the shadow is poked.
    private var mystery: some View {
        PixelGlyph(kind: .question, color: .white, size: size * 0.3)
            .shadow(color: tint.opacity(0.8), radius: 8)
            .rotationEffect(.degrees(reduceMotion ? 0 : (breathe ? 9 : -9)), anchor: .bottom)
            .offset(y: -size * 0.08)
            .accessibilityHidden(true)
    }

    private var shinyToggle: some View {
        Button {
            withAnimation(reduceMotion ? nil : Motion.pop) { shinyOn.toggle() }
        } label: {
            PixelGlyph(kind: .star, color: shinyOn ? ItemLook.gold : Paper.soft.opacity(0.5), size: 22)
                .frame(width: 48, height: 48)
                .pixelBox(fill: Paper.card, notch: 6)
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
                PixelGlyph(kind: .star, color: on ? ItemLook.gold : Paper.soft.opacity(0.5), filled: on, size: 18)
                    .scaleEffect(on ? 1 : 0.85)
            }
        }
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
                PixelIcon(name: "Vision", size: 28)
            }
            TrailLine()
                .stroke(caught ? tint : Palette.faint, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: caught ? [] : [1, 7]))
                .frame(width: 84, height: 48)
                .scaleEffect(x: step >= 2 ? 1 : 0.001, y: 1, anchor: .leading)
                .accessibilityHidden(true)
            node(date: caughtOn, shown: step >= 2, filled: caught, label: Text("已收服"), caption: Self.howName(how)) {
                CaptureBall(color: tint)
                    .saturation(caught ? 1 : 0)
                    .opacity(caught ? 1 : 0.35)
            }
        }
        .sensoryFeedback(.success, trigger: caught && step == 2)
    }

    /// One word for how it joined, under the day it did.
    static func howName(_ how: String?) -> LocalizedStringKey? {
        switch how {
        case "beat": "打赢"
        case "visit": "来访"
        case "greet": "打招呼"
        case "egg": "孵化"
        default: nil
        }
    }

    /// Not yet befriended: how many of the three hearts it already gave.
    private var heartRow: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { k in
                PixelGlyph(kind: .heart, color: Color(red: 0.86, green: 0.3, blue: 0.35), filled: k < hearts, size: 14)
            }
            Text("好感")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Paper.soft)
        }
        .opacity(step >= 2 ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("好感"))
        .accessibilityValue(Text(verbatim: "\(min(hearts, 3))/3"))
    }

    private func node<Icon: View>(date: String?, shown: Bool, filled: Bool = true, label: Text, caption: LocalizedStringKey? = nil, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 6) {
            icon()
                .frame(width: 48, height: 48)
                .pixelBox(fill: filled ? tint.opacity(0.3) : Paper.well.opacity(0.25), border: filled ? Paper.ink : Paper.soft.opacity(0.35), notch: 6)
            Text(verbatim: date.map(short) ?? "--/--")
                .font(PixelFont.font(12)).monospacedDigit()
                .foregroundStyle(Paper.soft)
                .opacity(date == nil ? 0 : 1)
            if let caption {
                Text(caption)
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            }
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

/// The collection book: a counter with a bar of blocks, the three places on the hill, then everything it can find by
/// kind, each in a pixel box: found ones in colour (a count, gold while out on the hill), the rest a grey "?".
struct CollectionBook: View {
    let view: PetView
    @State private var shown = false
    @AppStorage(Decor.key) private var decor = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Item { let id: String; let name: String; let count: Int }
    private struct Group { let kind: String; let items: [Item] }

    private var groups: [Group] {
        var order: [String] = []
        var by: [String: [Item]] = [:]
        for item in view.itemBook {
            if by[item.kind] == nil { order.append(item.kind) }
            by[item.kind, default: []].append(Item(id: item.id, name: item.name, count: item.count))
        }
        return order.map { Group(kind: $0, items: by[$0] ?? []) }
    }

    /// A kind's name: the element's own name, or one of the few fixed kinds; the places go by their picture.
    private func title(_ kind: String) -> Text? {
        switch kind {
        case "treasure": return Text("宝物")
        case "challenge": return Text("挑战")
        case "friends": return Text("朋友")
        default:
            guard let sp = view.roster.first(where: { $0.element == kind }) else { return nil }
            return Text(verbatim: sp.typeName)
        }
    }

    var body: some View {
        let found = view.itemBook.filter { $0.count > 0 }.count
        let total = max(1, view.itemBook.count)
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(shown ? found : 0)").font(PixelFont.font(32)).foregroundStyle(Paper.ink)
                        .contentTransition(.numericText(value: Double(shown ? found : 0)))
                    Text(verbatim: "/ \(view.itemBook.count)").font(PixelFont.font(16)).foregroundStyle(Paper.soft)
                }
                PixelBar(value: shown ? Double(found) / Double(total) : 0, segments: 24, height: 12)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(found) / \(view.itemBook.count)"))
            hill
            ForEach(groups, id: \.kind) { group in
                VStack(alignment: .leading, spacing: 10) {
                    PixelHead(icon: ItemLook.kindIcon(group.kind), title: title(group.kind), right: "\(group.items.filter { $0.count > 0 }.count)/\(group.items.count)")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 12) {
                        ForEach(group.items, id: \.id) { item in
                            ItemTile(id: item.id, name: item.name, type: group.kind, count: item.count, placed: Decor.ids(decor).contains(item.id)) {
                                decor = Decor.toggled(decor, item.id)
                            }
                        }
                    }
                }
            }
        }
        .onAppear { withAnimation(reduceMotion ? nil : .smooth(duration: 0.9).delay(0.1)) { shown = true } }
    }

    /// The hill on 今天: three slots, each showing what is set out there (tap it to take it back in).
    private var hill: some View {
        let placed = Decor.ids(decor)
        let byID = Dictionary(view.itemBook.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: "Plant", title: Text("小山坡"), right: "\(placed.count)/\(Decor.max)")
            HStack(spacing: 10) {
                ForEach(0..<Decor.max, id: \.self) { i in
                    let id: String? = i < placed.count ? placed[i] : nil
                    let kind = id.flatMap { byID[$0]?.kind } ?? ""
                    Button {
                        if let id { decor = Decor.toggled(decor, id) }
                    } label: {
                        ZStack {
                            if let id {
                                PixelIcon(name: ItemLook.pixel(id, kind: kind), size: 36).transition(.scale(scale: 0.6).combined(with: .opacity))
                            } else {
                                PixelGlyph(kind: .plus, color: Paper.soft.opacity(0.5), size: 15)
                            }
                        }
                        .frame(width: 58, height: 58)
                        .pixelBox(fill: id == nil ? Paper.well.opacity(0.25) : ItemLook.tint(kind).opacity(0.28), border: id == nil ? Paper.soft.opacity(0.35) : ItemLook.gold)
                    }
                    .buttonStyle(PressScale())
                    .disabled(id == nil)
                    .accessibilityLabel(id.flatMap { byID[$0]?.name }.map { Text($0) } ?? Text(verbatim: ""))
                }
                Spacer(minLength: 0)
            }
            .animation(reduceMotion ? nil : Motion.pop, value: decor)
            .sensoryFeedback(.selection, trigger: decor)
        }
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
                ZStack {
                    if count > 0 {
                        PixelIcon(name: ItemLook.pixel(id, kind: type), size: 38)
                    } else {
                        PixelGlyph(kind: .question, color: Paper.soft.opacity(0.55), size: 18)
                    }
                }
                .frame(width: 64, height: 64)
                .pixelBox(fill: count > 0 ? tint.opacity(0.28) : Paper.well.opacity(0.25), border: placed ? ItemLook.gold : count > 0 ? Paper.ink : Paper.soft.opacity(0.35))
                .shimmer(count > 0 && type == "treasure")
                if placed {
                    PixelGlyph(kind: .check, color: .white, size: 11)
                        .frame(width: 18, height: 18)
                        .pixelBox(fill: ItemLook.gold, border: Paper.ink, notch: 2)
                        .offset(x: 5, y: -5)
                        .transition(.scale.combined(with: .opacity))
                } else if count > 1 {
                    Text(verbatim: "×\(count)").font(PixelFont.font(12)).foregroundStyle(Paper.card)
                        .padding(.horizontal, 4).frame(height: 18)
                        .pixelBox(fill: Paper.ink, border: Paper.ink, notch: 2)
                        .offset(x: 5, y: -5)
                }
            }
            Text(count > 0 ? name : "？？？").font(.caption2.weight(.semibold)).foregroundStyle(count > 0 ? Paper.ink : Paper.soft).lineLimit(1)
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

/// A pixel icon per collectible (the Ninja Adventure set, see PixelIcon).
enum ItemLook {
    static let gold = Color(red: 0.85, green: 0.62, blue: 0.10)

    static func tint(_ kind: String) -> Color {
        if kind == "treasure" { return Color(red: 0.95, green: 0.72, blue: 0.2) }
        if kind == "challenge" { return Color(red: 0.86, green: 0.36, blue: 0.62) }
        if kind == "friends" { return Color(red: 0.95, green: 0.45, blue: 0.55) }
        if PlaceLook.isPlace(kind) { return PlaceLook.color(kind) }
        return Palette.type(kind)
    }

    /// The icon of a kind: its element's book or orb, or the treasure, the challenge, the friends, the place.
    static func kindIcon(_ kind: String) -> String {
        let table: [String: String] = [
            "grass": "OrbPlant", "water": "OrbWater", "fire": "OrbFire", "electric": "BookThunder", "ground": "BookRock",
            "flying": "BookWind", "shadow": "OrbDarkness", "fighting": "Punch", "dragon": "OrbLight",
            "treasure": "Money", "challenge": "Ring", "friends": "Talk",
            "wind-hill": "Mist", "rock-camp": "Mine", "thunder-peak": "Explosion",
        ]
        return table[kind] ?? "Scroll"
    }

    /// The SF Symbol of a collectible, for the few places outside the journal that still show one.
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

    static func pixel(_ id: String, kind: String) -> String {
        let table: [String: String] = [
            "squad-banner": "Armor", "friend-band": "Ring",
            "clover": "LuckUpgrade", "acorn": "Harvest", "bud": "Plant",
            "shell": "OrbWater", "dewdrop": "Water", "blue-pebble": "Rain",
            "moonstone": "Moon", "night-jasmine": "OrbDarkness", "star-shard": "Vision",
            "flint": "Fireball", "warm-ember": "OrbFire", "maple-leaf": "Cut",
            "wristband": "Repair", "tiny-dumbbell": "AttackUpgrade", "glove-buckle": "Punch",
            "white-feather": "Mist", "dandelion": "Sun", "pinwheel": "BookWind",
            "battery-stone": "BookThunder", "copper-wire": "Shuriken", "storm-cloud": "Explosion",
            "fossil": "RockSpike", "pottery-shard": "Dish", "gold-sand": "Mine",
            "hill-flower": "OrbPlant", "kite-string": "Arrow", "cloud-wisp": "Snow",
            "campfire-stone": "BookFire", "climbing-rope": "Hook", "crystal-chunk": "BookIce",
            "static-fluff": "Counter", "thunder-bead": "Upgrade", "lightning-feather": "Kunai",
            "trail-badge": "Boot", "summit-flag": "DefenseUpgrade", "night-cap": "BookDarkness",
            "sun-dial": "BookLight", "medal": "Amulet", "pillow-star": "Sing",
            "tea-leaf": "i-TeaLeaf", "herb": "i-Grass", "sprout": "i-Plant", "twig": "i-Branch", "hazelnut": "i-Nut",
            "little-fish": "i-Fish", "shrimp": "i-Shrimp", "octopus": "i-Octopus", "calamari": "i-Calamari", "spring-water": "i-Water",
            "crescent": "i-Moon", "amethyst": "i-GemPurple", "dusk-berry": "i-Nut2", "night-eye": "i-Vision", "dream-letter": "i-Letter3",
            "ruby": "i-GemRed", "skewer": "i-Yakitori", "roast-meat": "i-Meat", "egg-pan": "i-Cook", "hot-noodle": "i-Noodle",
            "iron-bar": "i-BarIron", "copper-bar": "i-BarCopper", "silver-cup": "i-SilverCup", "gold-bar": "i-BarGold", "power-steak": "i-Beaf",
            "little-tune": "i-Note", "sunbeam": "i-Sun", "faraway-letter": "i-Letter", "wind-feather": "i-Feather", "fortune-cookie": "i-FortuneCookie",
            "topaz": "i-GemYellow", "mithril": "i-BarMithril", "silver-bar": "i-BarSilver", "spark-coin": "i-Coin2", "tangerine": "i-Seed1",
            "rock": "i-Rock", "log": "i-Log", "emerald": "i-GemGreen", "clay-pot": "i-Pot", "gold-nugget": "i-Money",
            "map-piece": "Scroll", "golden-acorn": "Money", "rainbow-shell": "Potion", "star-sand": "Alchemy", "glowing-stone": "OrbLight",
        ]
        return table[id] ?? kindIcon(kind)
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
