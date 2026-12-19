import Pow
import PulselingKit
import SwiftUI

/// How full, clean and happy it is now (docs/design/19): the server's reading, drifted down by the hours since.
struct Needs {
    let full: Double, clean: Double, mood: Double

    init(_ w: WorldState?, demo: Bool = false) {
        guard let n = w?.needs else { full = 80; clean = 80; mood = 80; return }
        let hours = demo ? 0 : max(0, Date.now.timeIntervalSince1970 * 1000 - n.at) / 3_600_000
        full = max(0, n.full - n.drift.full * hours).rounded()
        clean = max(0, n.clean - n.drift.clean * hours).rounded()
        mood = max(0, n.mood - n.drift.mood * hours).rounded()
    }

    var now: (full: Double, clean: Double, mood: Double) { (full, clean, mood) }
}

/// What the last outing brought back (nil: nothing, as when called back from class).
struct OutingBack: Equatable {
    /// When it came home (the server's clock, ms): what a postcard is told apart by.
    let at: Double
    let work: Bool
    let id: String
    let beans: Int
    let grade: String?
    let gain: Int
    /// Something it picked up on the way.
    let found: String?

    init?(_ w: WorldState?) {
        guard let b = w?.back, b.beans > 0 || b.gain > 0 || b.found != nil else { return nil }
        found = b.found ?? nil
        at = b.at
        work = b.kind.rawValue == "work"
        id = b.id
        beans = b.beans
        grade = b.grade?.rawValue
        gain = b.gain
    }
}

/// The board's jobs and classes: their names and pictures.
enum Board {
    static func job(_ id: String) -> LocalizedStringKey {
        switch id {
        case "courier": "送信"
        case "shop": "看店"
        case "porter": "搬货"
        default: "向导"
        }
    }

    /// Ninja Adventure's items (CC0), the world's own pixels.
    static func jobArt(_ id: String) -> String {
        switch id {
        case "courier": "world-i-letter"
        case "shop": "world-i-moneybag"
        case "porter": "world-i-crate"
        default: "world-i-scroll"
        }
    }

    /// What can be packed for lunch: the garden's crops (the game's WORLD_FOODS).
    static let foods: Set<String> = ["carrot", "radish", "beet", "berry", "onigiri", "fish", "honey"]

    static func course(_ id: String) -> LocalizedStringKey {
        switch id {
        case "hp": "体力"
        case "recovery": "恢复"
        case "attack": "攻击"
        case "speed": "速度"
        default: "防御"
        }
    }

    /// The class's pixel icon: the stat it trains.
    static func coursePixel(_ id: String) -> String {
        let table: [String: String] = ["hp": "Heal", "recovery": "Potion", "attack": "AttackUpgrade", "speed": "Boot"]
        return table[id] ?? "DefenseUpgrade"
    }

    static func courseSymbol(_ id: String) -> String {
        switch id {
        case "hp": "heart.fill"
        case "recovery": "leaf.fill"
        case "attack": "flame.fill"
        case "speed": "hare.fill"
        default: "shield.fill"
        }
    }
}

/// The notice board: how it's doing, and where it can go — a job (for beans) or a class (for its battle stats).
/// While it's out: where, how long still, and calling it back.
struct OutingSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var job = "courier"
    @State private var hours = 4
    @State private var course = "hp"
    @State private var confirmRecall = false
    /// The ? at the top: the walkthrough again.
    @State private var guideAgain = false
    /// A food from the pocket packed for the way (nil: none).
    @State private var lunch: String?
    /// A meter tapped: what brings it back, done on the island (the board closes first). Nil: the meters only show.
    var care: ((String) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var w: WorldState? { view.world }
    private var needs: Needs { Needs(w, demo: model.demo) }
    private var busy: Bool { model.busy != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PanelTitle(title: "布告栏") {
                    HStack(spacing: 12) {
                        Beans(n: w?.beans ?? 0, today: model.beansToday).guideAnchor("beans")
                        Button { guideAgain = true } label: { PixelIcon(name: "Help", size: 24).frame(width: 36, height: 36) }
                            .buttonStyle(PressScale())
                            .accessibilityLabel(Text("帮助"))
                    }
                }
                meters.guideAnchor("meters")
                if let o = w?.outing {
                    out(kind: o.kind.rawValue, id: o.id, start: o.start, end: o.end)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if model.trip != nil {
                    TripCard(model: model)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if let w, w.board != nil {
                    if let p = w.board?.pick { pickCard(kind: p.kind.rawValue, id: p.id, hours: p.hours, why: p.why.rawValue).transition(.opacity) }
                    work(w).guideAnchor("work")
                    if Unlocks.open(.study, view: view, model: model) { study(w).guideAnchor("study") }
                    stall(w)
                    if Unlocks.open(.trip, view: view, model: model), let places = w.places, !places.isEmpty {
                        TripPicker(model: model, places: places.map { (id: $0.id, goal: $0.goal, souvenir: $0.souvenir, beans: $0.beans) }) { dismiss() }
                    }
                    if let lands = w.lands?.filter(\.open), !lands.isEmpty {
                        BoatRow(lands: lands.map(\.id)) { id in
                            dismiss()
                            JournalSound.world("swoosh")
                            // the board slides away first: one sheet can't be swapped for a cover in the same moment
                            Task { try? await Task.sleep(for: .milliseconds(450)); model.landShown = LandVisit(id: id) }
                        }
                    }
                }
            }
            .padding(20)
            .animation(reduceMotion ? nil : Motion.base, value: w?.outing == nil && w?.trip == nil)
        }
        .walkthrough([
            GuideStep(id: "meters", line: "饱、干净、心情都过六成：出门捡到东西翻倍"),
            GuideStep(id: "beans", line: "心跳豆：打工赚，摆东西、买东西用"),
            GuideStep(id: "work", line: "打工：它出门时你走路，走越多豆越多"),
        ] + (Unlocks.open(.study, view: view, model: model) ? [GuideStep(id: "study", line: "上课：练属性，打架更强")] : []), key: "board", look: .init(view.display), replay: $guideAgain)
        .islandPanel()
        .task(id: pickKey) { await loadPickLine() }
        .onAppear {
            // The board opens on what it would like to do today.
            guard let p = w?.board?.pick, let id = p.id else { return }
            if p.kind.rawValue == "work" { job = id; hours = p.hours ?? hours } else if p.kind.rawValue == "study" { course = id }
        }
    }

    // MARK: Today's pick (docs/design/48)

    /// What it said about today, once the server has written it (a stock line until then, or without AI).
    @State private var pickLine: String?

    private var pickKey: String {
        guard let p = w?.board?.pick else { return "" }
        return "\(AppModel.dayString(.now)):\(p.kind.rawValue):\(p.id ?? "")"
    }

    private func loadPickLine() async {
        pickLine = nil
        guard !pickKey.isEmpty, view.aiOk == true else { return }
        let text = await model.line("pick", key: pickKey)
        withAnimation(reduceMotion ? nil : Motion.base) { pickLine = text }
    }

    static func stockLine(kind: String, why: String) -> String {
        switch (kind, why) {
        case ("study", "slept_well"): String(localized: "睡得好，想去上课")
        case ("study", _): String(localized: "想去上课")
        case ("work", _): String(localized: "想出去打工")
        case (_, "low"): String(localized: "想在家待着")
        default: String(localized: "今天够啦")
        }
    }

    /// Its line about today, and the one button that does it (the sections below still offer everything).
    private func pickCard(kind: String, id: String?, hours: Int?, why: String) -> some View {
        HStack(spacing: 12) {
            PetFigure(look: .init(view.display), size: 44)
            Text(verbatim: pickLine ?? Self.stockLine(kind: kind, why: why))
                .font(.callout)
                .foregroundStyle(Paper.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let id, let w {
                let study = kind == "study"
                Button {
                    let action: WorldAction = study
                        ? .goOut(kind: "study", job: id, hours: w.board?.course.hours ?? 4, todaySteps: model.stepsSoFar ?? 0, lunch: nil)
                        : .goOut(kind: "work", job: id, hours: hours ?? 4, todaySteps: model.stepsSoFar ?? 0, lunch: nil)
                    Task { if await model.outing(action) { dismiss() } }
                } label: {
                    HStack(spacing: 6) {
                        PixelIcon(name: study ? Board.coursePixel(id) : "Boot", size: 18)
                        study ? Text(Board.course(id)) : Text(Board.job(id))
                    }
                }
                .mainButtonSmall()
                .disabled(busy)
            }
        }
        .paperCard(padding: 12)
    }

    // MARK: How it's doing

    /// Fed, clean and happy, each 60 or more (packages/game outing.ts CARED_AT): out in good spirits, it brings
    /// something back twice as often.
    private var spirited: Bool { needs.full >= 60 && needs.clean >= 60 && needs.mood >= 60 }

    private var meters: some View {
        VStack(spacing: 10) {
        HStack(spacing: 14) {
            meter("full", NeedMeter(art: "world-i-onigiri", symbol: nil, value: needs.full, tint: Color(red: 0.86, green: 0.55, blue: 0.2), helper: careHelper(w, "full")), Text("饱"))
            meter("clean", NeedMeter(art: nil, symbol: "Water", value: needs.clean, tint: Color(red: 0.3, green: 0.6, blue: 0.85), helper: careHelper(w, "clean")), Text("干净"))
            meter("mood", NeedMeter(art: "heart", symbol: nil, value: needs.mood, tint: Color(red: 0.86, green: 0.3, blue: 0.35), helper: careHelper(w, "mood")), Text("心情"))
        }
        .frame(maxWidth: .infinity)
            // What being looked after does: the find on the way doubles. Lit when it holds, faint when it doesn't.
            HStack(spacing: 6) {
                Image(systemName: spirited ? "sparkles" : "sparkle").font(.caption.weight(.bold))
                Text("精神").font(.caption.weight(.semibold))
                Image(systemName: "bag.fill").font(.caption)
                Text(verbatim: "×2").font(.caption.monospacedDigit().weight(.bold))
            }
            .foregroundStyle(spirited ? Paper.ink : Paper.soft.opacity(0.6))
            .padding(.horizontal, 10).frame(height: 26)
            .background(Capsule().fill(spirited ? ItemLook.gold.opacity(0.35) : Paper.well.opacity(0.3)))
            .animation(reduceMotion ? nil : Motion.base, value: spirited)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("精神"))
            .accessibilityValue(Text(verbatim: spirited ? "×2" : "—"))
        }
    }

    /// A meter is also the way to fill it: tapped, the board closes and it's done (food: the pocket opens).
    @ViewBuilder private func meter(_ need: String, _ m: NeedMeter, _ name: Text) -> some View {
        if let care, w?.outing == nil, model.trip == nil {
            Button {
                dismiss()
                care(need)
            } label: { m.contentShape(Rectangle()) }
            .buttonStyle(PressScale())
            .accessibilityLabel(name)
            .accessibilityHint(need == "full" ? Text("口袋") : need == "clean" ? Text("洗澡") : Text("摸摸"))
        } else {
            m.accessibilityLabel(name)
        }
    }

    // MARK: Out

    private func out(kind: String, id: String, start: Double, end: Double) -> some View {
        let from = Date(timeIntervalSince1970: start / 1000), to = Date(timeIntervalSince1970: max(start + 1000, end) / 1000)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Group {
                    if kind == "work" {
                        ArtTile(art: Board.jobArt(id), size: 40)
                    } else {
                        PixelIcon(name: Board.coursePixel(id), size: 36).frame(width: 60, height: 60)
                            .pixelBox(fill: Paper.well.opacity(0.35), border: Paper.soft.opacity(0.6), notch: 4)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(kind == "work" ? Board.job(id) : Board.course(id)).font(PixelFont.font(16))
                    Text(timerInterval: from...to, countsDown: true)
                        .font(.title3.monospacedDigit().weight(.semibold))
                        .contentTransition(.numericText(countsDown: true))
                    ProgressView(timerInterval: from...to, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(Paper.good)
                }
            }
            .paperCard()
            // Calling it back asks first, on a slip of paper that unfolds in place of the button.
            Group {
                if confirmRecall {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(kind == "work" ? "只拿到已经干满的小时，没有加班费。" : "这节课白上了，今天还能再上一节。")
                            .font(.subheadline)
                            .foregroundStyle(Paper.soft)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Spacer()
                            Button("算了") { confirmRecall = false }
                                .otherButtonSmall()
                            Button("叫回来") {
                                confirmRecall = false
                                Task { await model.outing(.recall(todaySteps: model.stepsSoFar ?? 0)) }
                            }
                            .mainButtonSmall()
                            .disabled(busy)
                        }
                    }
                    .paperCard()
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)),
                                            removal: .opacity))
                } else {
                    HStack {
                        Spacer()
                        Button("叫回来") { confirmRecall = true }
                            .otherButtonSmall()
                            .disabled(busy)
                    }
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : Motion.base, value: confirmRecall)
        }
    }

    // MARK: Work

    @ViewBuilder
    private func work(_ w: WorldState) -> some View {
        if let b = w.board {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "打工")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(b.jobs, id: \.id) { j in
                    Button { if j.open { job = j.id } } label: {
                        JobCard(id: j.id, rate: j.rate, open: j.open, chosen: job == j.id,
                                needs: j.needs.map { need in Want(course: need.course, n: need.n, taken: b.courses.first { $0.id == need.course }?.taken ?? 0) })
                    }
                    .buttonStyle(PressScale())
                    .disabled(!j.open)
                    .accessibilityLabel(Board.job(j.id))
                    .accessibilityAddTraits(job == j.id ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: job)
            .opacity(b.workedToday ? 0.45 : 1)
            .disabled(b.workedToday)
            HStack(spacing: 8) {
                ForEach(b.work, id: \.hours) { option in
                    Button { hours = option.hours } label: {
                        Text("\(option.hours) 小时").font(PixelFont.font(16)).padding(.horizontal, 12).frame(height: 34)
                            .background {
                                if hours == option.hours {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Paper.well.opacity(0.8))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(hours == option.hours ? .isSelected : [])
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.3)))
            .animation(reduceMotion ? nil : Motion.pop, value: hours)
            .sensoryFeedback(.selection, trigger: hours)
            .opacity(b.workedToday ? 0.45 : 1)
            .disabled(b.workedToday)
            let cost = b.work.first { $0.hours == hours }
            go(w, full: cost?.full ?? 0, mood: cost?.mood ?? 0, title: "出发", blocked: b.workedToday) {
                .goOut(kind: "work", job: job, hours: hours, todaySteps: model.stepsSoFar ?? 0, lunch: lunch)
            }
        }
        }
    }

    // MARK: Classes

    @ViewBuilder
    private func study(_ w: WorldState) -> some View {
        if let b = w.board {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                SectionHeader(title: "上课")
                // Tonight's sleep sets tomorrow's grade: today's is already known.
                Text(verbatim: b.grade.rawValue).font(PixelFont.font(16))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(b.grade.rawValue == "A" ? Paper.good.opacity(0.25) : Paper.well.opacity(0.5)))
                    .accessibilityLabel(Text("今天的成绩 \(b.grade.rawValue)"))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(b.courses, id: \.id) { c in
                    Button { course = c.id } label: {
                        VStack(spacing: 4) {
                            PixelIcon(name: Board.coursePixel(c.id), size: 26)
                            Text(Board.course(c.id)).font(.caption.weight(.semibold))
                            Text(verbatim: "×\(c.taken)").font(.caption2.monospacedDigit()).foregroundStyle(Paper.soft)
                        }
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background { SlotBackground(chosen: course == c.id) }
                    }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(course == c.id ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: course)
            .opacity(b.studiedToday ? 0.45 : 1)
            .disabled(b.studiedToday)
            go(w, full: b.course.full, mood: b.course.mood, title: "去上课", blocked: b.studiedToday) {
                .goOut(kind: "study", job: course, hours: b.course.hours, todaySteps: model.stepsSoFar ?? 0, lunch: lunch)
            }
        }
        }
    }

    // MARK: The stall (docs/design/46)

    /// Today's order: a few crops, any kind, for beans. The slots show what would go (the biggest piles first, as the
    /// server takes them); handed over, they pop into the basket one after another and the card settles with a tick.
    @ViewBuilder
    private func stall(_ w: WorldState) -> some View {
        if let o = w.board?.order {
            let crops = Self.stallCrops(w, need: o.need)
            let ready = crops.count >= o.need
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "菜摊")
                HStack(spacing: 8) {
                    ForEach(0..<o.need, id: \.self) { i in
                        StallSlot(crop: o.done || i >= crops.count ? nil : crops[i], done: o.done)
                            .animation(reduceMotion ? nil : Motion.pop.delay(Double(i) * 0.07), value: o.done)
                    }
                    Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        .accessibilityHidden(true)
                    Beans(n: o.beans)
                    Spacer(minLength: 4)
                    if o.done {
                        Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Paper.good)
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                            .accessibilityLabel(Text("交过了"))
                    } else {
                        Button("交") {
                            Task { await model.sell() }
                        }
                        .mainButtonSmall()
                        .disabled(!ready || busy)
                        .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : Motion.base, value: o.done)
                .sensoryFeedback(.success, trigger: o.done) { old, new in !old && new }
            }
            .opacity(o.done ? 0.6 : 1)
            .animation(reduceMotion ? nil : Motion.base, value: o.done)
        }
    }

    /// The crops an order would take from the pocket: the biggest pile first, then the next (the server's rule).
    static func stallCrops(_ w: WorldState, need: Int) -> [String] {
        let counts = Dictionary(w.pocket.map { ($0.item, $0.count) }, uniquingKeysWith: +)
        var out: [String] = []
        // the game's CROPS order breaks a tie, as on the server
        let kinds = ["carrot", "radish", "beet"]
        let rank = { (c: String) in kinds.firstIndex(of: c) ?? 0 }
        for crop in kinds.sorted(by: { (counts[$0, default: 0], rank($1)) > (counts[$1, default: 0], rank($0)) }) {
            out += Array(repeating: crop, count: max(0, min(need - out.count, counts[crop, default: 0])))
        }
        return out
    }

    /// The foods in the pocket that can go in its lunch box.
    private func foods(_ w: WorldState) -> [String] {
        w.pocket.filter { Board.foods.contains($0.item) && $0.count > 0 }.map(\.item)
    }

    /// The lunch box (tap a food to pack it, again to take it out), what going costs, and the button. It always
    /// goes: a packed lunch just means its tummy doesn't pay.
    private func go(_ w: WorldState, full: Int, mood: Int, title: LocalizedStringKey, blocked: Bool = false, action: @escaping () -> WorldAction) -> some View {
        let packed = lunch.map { foods(w).contains($0) } ?? false
        return HStack(spacing: 12) {
            LunchBox(foods: foods(w), packed: packed ? lunch : nil) { item in
                lunch = lunch == item ? nil : item
            }
            Cost(art: "world-i-onigiri", n: full, spared: packed)
            Cost(art: "heart", n: mood, spared: false)
            Spacer()
            Button(title) {
                let sent = action()
                Task {
                    if await model.outing(sent) { lunch = nil; dismiss() }
                }
            }
            .mainButtonSmall()
            .disabled(blocked || busy)
        }
        .animation(reduceMotion ? nil : Motion.pop, value: packed)
        .sensoryFeedback(.selection, trigger: lunch)
    }
}

/// Today's page (docs/design/20): how it's doing, and where it is: out (the job, and the time till it's back) or home
/// (the board's letter, to send it out). The whole card opens the board.
struct CareCard: View {
    @Bindable var model: AppModel
    let view: PetView
    let openBoard: () -> Void

    var body: some View {
        let needs = Needs(view.world, demo: model.demo)
        Button(action: openBoard) {
            HStack(spacing: 14) {
                VStack(spacing: 8) {
                    NeedMeter(art: "world-i-onigiri", symbol: nil, name: "饱", value: needs.full, tint: Color(red: 0.86, green: 0.55, blue: 0.2), helper: careHelper(view.world, "full"))
                    NeedMeter(art: nil, symbol: "Water", name: "干净", value: needs.clean, tint: Color(red: 0.3, green: 0.6, blue: 0.85), helper: careHelper(view.world, "clean"))
                    NeedMeter(art: "heart", symbol: nil, name: "心情", value: needs.mood, tint: Color(red: 0.86, green: 0.3, blue: 0.35), helper: careHelper(view.world, "mood"))
                }
                .frame(maxWidth: .infinity)
                Rectangle().fill(Paper.well).frame(width: 1, height: 54)
                Group {
                    if let o = view.world?.outing {
                        let from = Date(timeIntervalSince1970: o.start / 1000), to = Date(timeIntervalSince1970: max(o.start + 1000, o.end) / 1000)
                        VStack(spacing: 4) {
                            if o.kind.rawValue == "work", let ui = UIImage(named: Board.jobArt(o.id)) {
                                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 24, height: 24)
                            } else {
                                PixelIcon(name: Board.coursePixel(o.id), size: 24)
                            }
                            Text(timerInterval: from...to, countsDown: true)
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .frame(width: 64)
                        }
                    } else if let t = model.trip {
                        VStack(spacing: 6) {
                            PixelIcon(name: Trips.pixel(t.dest), size: 24)
                            PixelBar(value: min(1, t.road / max(1, t.goal)), color: Paper.good, segments: 8, height: 8).frame(width: 56)
                        }
                    } else if let ui = UIImage(named: "world-i-letter") {
                        VStack(spacing: 4) {
                            Image(uiImage: ui).interpolation(.none).resizable().frame(width: 28, height: 28)
                                .phaseAnimator([0.0, -8, 8, 0]) { c, a in c.rotationEffect(.degrees(a)) } animation: { _ in .easeInOut(duration: 0.14).delay(2.4) }
                            Text("布告栏").font(.caption2.weight(.bold)).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
                .frame(width: 72)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            .padding(12)
            .paperCard(padding: 0)
            .animation(Motion.base, value: view.world?.outing == nil && view.world?.trip == nil)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(Text("布告栏"))
    }
}

/// One of the three: its picture, and a bar that fills.
struct NeedMeter: View {
    let art: String?
    let symbol: String?
    /// Its one word, beside the picture.
    var name: LocalizedStringKey? = nil
    let value: Double
    let tint: Color
    /// The piece in the room that's looking after this need (board ㉔), in a dashed gold box at the end.
    var helper: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let art, let ui = UIImage(named: art) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 18, height: 18)
            } else if let symbol {
                PixelIcon(name: symbol, size: 18)
            }
            if let name {
                Text(name).font(.caption2.weight(.bold)).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.7).frame(width: 30, alignment: .leading)
            }
            PixelBar(value: value / 100, color: value < 30 ? Paper.fire : tint, segments: 10, height: 8)
                .animation(Motion.slow, value: value)
            if let helper, let img = RoomArt.furniture(helper) {
                Image(decorative: img, scale: 1).interpolation(.none).resizable().scaledToFit()
                    .frame(width: 18, height: 18)
                    .padding(2)
                    .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(ItemLook.gold, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])) }
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(Motion.pop, value: helper)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("\(Int(value))"))
    }
}

/// A job on the board: what it is, what it pays an hour, and (until it's open) the classes it wants.
private struct JobCard: View {
    let id: String
    let rate: Int
    let open: Bool
    let chosen: Bool
    let needs: [Want]

    var body: some View {
        HStack(spacing: 10) {
            ArtTile(art: Board.jobArt(id), size: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(Board.job(id)).font(PixelFont.font(16))
                if open {
                    HStack(spacing: 3) {
                        // beans for each thousand steps walked while it's out
                        BeanIcon(size: 12)
                        Text(verbatim: "\(rate)").font(.caption.weight(.heavy).monospacedDigit())
                        Text("/千步").font(.caption2).foregroundStyle(Paper.soft)
                    }
                } else {
                    HStack(spacing: 6) {
                        ForEach(needs, id: \.course) { n in
                            HStack(spacing: 2) {
                                PixelIcon(name: Board.coursePixel(n.course), size: 14)
                                Text(verbatim: "\(n.taken)/\(n.n)").font(.caption2.monospacedDigit())
                            }
                        }
                    }
                    .foregroundStyle(Paper.soft)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background { SlotBackground(chosen: chosen) }
        .opacity(open ? 1 : 0.55)
    }
}

/// A class a job wants: how many it needs, and how many it's had.
private struct Want: Hashable {
    let course: String
    let n: Int
    let taken: Int
}

/// The kit's paper slot, its rim gold when chosen.
private struct SlotBackground: View {
    let chosen: Bool

    var body: some View {
        if let art = chosen ? JournalArt.slotOn : JournalArt.slot {
            Image(uiImage: art).interpolation(.none)
                .resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8), resizingMode: .tile)
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Paper.well.opacity(chosen ? 0.7 : 0.35))
        }
    }
}

/// One crop of the stall's order: the crop that would go, an empty square while there isn't one, and gone once handed over.
private struct StallSlot: View {
    let crop: String?
    let done: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Paper.soft.opacity(crop == nil && !done ? 0.5 : 0), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(crop == nil ? 0.2 : 0.45)))
            if let crop, let ui = UIImage(named: "world-i-\(crop)") {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 26, height: 26)
                    .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity), removal: .scale(scale: 0.4).combined(with: .opacity)))
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityElement()
        .accessibilityLabel(crop.map { Text(PocketSheet.name($0)) } ?? Text(verbatim: "—"))
    }
}

/// An item's world sprite on a small tile.
private struct ArtTile: View {
    let art: String
    var size: CGFloat

    var body: some View {
        Group {
            if let ui = UIImage(named: art) {
                Image(uiImage: ui).interpolation(.none).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .padding(size * 0.25)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Paper.well.opacity(0.45)))
        .accessibilityHidden(true)
    }
}

/// What a trip costs from one of the needs; struck through when the lunch box pays it instead.
private struct Cost: View {
    let art: String
    let n: Int
    let spared: Bool

    var body: some View {
        HStack(spacing: 3) {
            if let ui = UIImage(named: art) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 16, height: 16)
            }
            Text(verbatim: "−\(n)").font(.caption.weight(.heavy).monospacedDigit())
                .strikethrough(spared)
        }
        .foregroundStyle(Paper.soft)
        .opacity(spared ? 0.45 : 1)
    }
}

/// The lunch box: empty, it's a dashed slot; tap and the pocket's foods fan out; tap one and it sits in the box.
private struct LunchBox: View {
    let foods: [String]
    let packed: String?
    let pick: (String) -> Void
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            Button { if foods.isEmpty { return }; open.toggle() } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Paper.soft.opacity(packed == nil ? 0.6 : 0), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Paper.well.opacity(packed == nil ? 0.2 : 0.6)))
                    if let packed, let ui = UIImage(named: "world-i-\(packed)") {
                        Image(uiImage: ui).interpolation(.none).resizable().frame(width: 20, height: 20)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    } else if let ui = UIImage(named: "world-i-onigiri") {
                        Image(uiImage: ui).interpolation(.none).resizable().frame(width: 16, height: 16).opacity(0.35)
                    }
                }
                .frame(width: 34, height: 34)
            }
            .buttonStyle(PressScale())
            .opacity(foods.isEmpty ? 0.4 : 1)
            .accessibilityLabel(Text("便当"))
            if open {
                ForEach(foods, id: \.self) { item in
                    Button { pick(item); open = false } label: {
                        if let ui = UIImage(named: "world-i-\(item)") {
                            Image(uiImage: ui).interpolation(.none).resizable().frame(width: 20, height: 20)
                                .padding(5)
                                .background(Circle().fill(Paper.well.opacity(item == packed ? 0.8 : 0.35)))
                        }
                    }
                    .buttonStyle(PressScale())
                    .transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity))
                    .accessibilityLabel(Text(PocketSheet.name(item)))
                }
            }
        }
        .animation(reduceMotion ? nil : Motion.pop, value: open)
        .animation(reduceMotion ? nil : Motion.pop, value: packed)
    }
}

/// Home from an outing: the beans it earned, or the class's grade and what it raised.
struct HomeWith: View {
    let back: OutingBack

    var body: some View {
        HStack(spacing: 8) {
            if back.work {
                BeanIcon(size: 20)
                Text(verbatim: "+\(back.beans)").font(.headline.monospacedDigit())
            } else {
                Text(verbatim: back.grade ?? "").font(PixelFont.font(24))
                PixelIcon(name: Board.coursePixel(back.id), size: 20)
                Text(verbatim: "+\(back.gain)").font(.headline.monospacedDigit())
            }
            if let found = back.found, let ui = UIImage(named: "world-i-\(found)") {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 20, height: 20)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glassCapsule()
        .foregroundStyle(Palette.ink)
        .sensoryFeedback(.success, trigger: back)
        .accessibilityElement(children: .combine)
    }
}

/// The first piece standing in the room that looks after `need` (docs/design/28, board ㉔), if any.
func careHelper(_ w: WorldState?, _ need: String) -> String? {
    guard let care = w?.needs?.care else { return nil }
    switch need {
    case "full": return care.full.first
    case "clean": return care.clean.first
    case "mood": return care.mood.first
    default: return care.find.first
    }
}
