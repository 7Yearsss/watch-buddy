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
    let work: Bool
    let id: String
    let beans: Int
    let grade: String?
    let gain: Int

    init?(_ w: WorldState?) {
        guard let b = w?.back, b.beans > 0 || b.gain > 0 else { return nil }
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

    static func course(_ id: String) -> LocalizedStringKey {
        switch id {
        case "hp": "体力"
        case "recovery": "恢复"
        case "attack": "攻击"
        case "speed": "速度"
        default: "防御"
        }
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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var w: WorldState? { view.world }
    private var needs: Needs { Needs(w, demo: model.demo) }
    private var busy: Bool { model.busy != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("布告栏").font(PixelFont.font(24)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Beans(n: w?.beans ?? 0, today: model.beansToday)
                }
                meters
                if let o = w?.outing {
                    out(kind: o.kind.rawValue, id: o.id, start: o.start, end: o.end)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                } else if let w, w.board != nil {
                    work(w)
                    study(w)
                }
            }
            .padding(20)
            .animation(reduceMotion ? nil : Motion.base, value: w?.outing == nil)
        }
        .foregroundStyle(Paper.ink)
        .background(Paper.card)
        .environment(\.colorScheme, .light)
        .environment(\.inJournal, true)
    }

    // MARK: How it's doing

    private var meters: some View {
        HStack(spacing: 14) {
            NeedMeter(art: "world-i-onigiri", symbol: nil, value: needs.full, tint: Color(red: 0.86, green: 0.55, blue: 0.2))
                .accessibilityLabel(Text("饱"))
            NeedMeter(art: nil, symbol: "drop.fill", value: needs.clean, tint: Color(red: 0.3, green: 0.6, blue: 0.85))
                .accessibilityLabel(Text("干净"))
            NeedMeter(art: "bean", symbol: nil, value: needs.mood, tint: Color(red: 0.86, green: 0.3, blue: 0.35))
                .accessibilityLabel(Text("心情"))
        }
        .frame(maxWidth: .infinity)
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
                        Image(systemName: Board.courseSymbol(id)).font(.title2).frame(width: 60, height: 60)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.well.opacity(0.45)))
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
            HStack {
                Spacer()
                Button("叫回来") { confirmRecall = true }
                    .otherButtonSmall()
                    .disabled(busy)
                    .confirmationDialog("现在叫它回来？", isPresented: $confirmRecall, titleVisibility: .visible) {
                        Button("叫回来") {
                            Task { await model.outing(.recall(todaySteps: model.stepsSoFar ?? 0)) }
                        }
                    } message: {
                        Text(kind == "work" ? "只拿到已经干满的小时，没有加班费。" : "这节课白上了，今天还能再上一节。")
                    }
            }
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
            let cost = b.work.first { $0.hours == hours }
            go(full: Double(cost?.full ?? 0), mood: Double(cost?.mood ?? 0), moodToGo: Double(b.moodToGo), title: "出发") {
                .goOut(kind: "work", job: job, hours: hours, todaySteps: model.stepsSoFar ?? 0)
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
                            Image(systemName: Board.courseSymbol(c.id)).font(.title3)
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
            go(full: Double(b.course.full), mood: Double(b.course.mood), moodToGo: Double(b.moodToGo), title: "去上课", blocked: b.studiedToday) {
                .goOut(kind: "study", job: course, hours: b.course.hours, todaySteps: model.stepsSoFar ?? 0)
            }
        }
        }
    }

    /// What going costs (red where it hasn't enough), and the button.
    private func go(full: Double, mood: Double, moodToGo: Double, title: LocalizedStringKey, blocked: Bool = false, action: @escaping () -> WorldAction) -> some View {
        let fed = needs.full >= full, happy = needs.mood >= moodToGo
        return HStack(spacing: 12) {
            Cost(art: "world-i-onigiri", n: Int(full), short: !fed)
            Cost(art: "bean", n: Int(mood), short: !happy)
            Spacer()
            Button(title) {
                Task {
                    if await model.outing(action()) { dismiss() }
                }
            }
            .mainButtonSmall()
            .disabled(!fed || !happy || blocked || busy)
        }
    }
}

/// One of the three: its picture, and a bar that fills.
private struct NeedMeter: View {
    let art: String?
    let symbol: String?
    let value: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            if let art, let ui = UIImage(named: art) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 18, height: 18)
            } else if let symbol {
                Image(systemName: symbol).font(.subheadline).foregroundStyle(tint).frame(width: 18, height: 18)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Paper.well.opacity(0.45))
                    Capsule().fill(value < 30 ? Paper.fire : tint)
                        .frame(width: max(6, geo.size.width * value / 100))
                }
            }
            .frame(height: 8)
            .animation(Motion.slow, value: value)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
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
                        BeanIcon(size: 12)
                        Text(verbatim: "\(rate)").font(.caption.weight(.heavy).monospacedDigit())
                        Image(systemName: "clock").font(.caption2).foregroundStyle(Paper.soft)
                    }
                } else {
                    HStack(spacing: 6) {
                        ForEach(needs, id: \.course) { n in
                            HStack(spacing: 2) {
                                Image(systemName: Board.courseSymbol(n.course)).font(.caption2)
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

/// What a trip costs from one of the needs.
private struct Cost: View {
    let art: String
    let n: Int
    let short: Bool

    var body: some View {
        HStack(spacing: 3) {
            if let ui = UIImage(named: art) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 16, height: 16)
            }
            Text(verbatim: "−\(n)").font(.caption.weight(.heavy).monospacedDigit())
        }
        .foregroundStyle(short ? Paper.fire : Paper.soft)
        .changeEffect(.shake(rate: .fast), value: short)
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
                Image(systemName: Board.courseSymbol(back.id))
                Text(verbatim: "+\(back.gain)").font(.headline.monospacedDigit())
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
