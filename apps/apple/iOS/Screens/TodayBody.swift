import Charts
import PulselingKit
import SwiftUI

/// One part of the morning's readiness, with what the professional view needs (docs/design/42 §5.1): your usual range
/// over the month before and the last seven nights.
struct BodyPart: Hashable {
    let key: String
    let value: Double
    let usual: Double
    let score: Int
    let band: ClosedRange<Double>?
    let week: [Double]

    /// Its name, short for the chips and full for the professional view.
    var short: LocalizedStringKey {
        switch key {
        case "hrv": "HRV"
        case "rhr": "静息"
        case "breath": "呼吸"
        default: "睡眠"
        }
    }
    var name: LocalizedStringKey {
        switch key {
        case "hrv": "心率变异 HRV"
        case "rhr": "静息心率"
        case "breath": "呼吸频率"
        default: "睡眠"
        }
    }
    var unit: String {
        switch key {
        case "hrv": "ms"
        case "rhr": "bpm"
        case "breath": String(localized: "次/分")
        default: ""
        }
    }
    var text: String {
        switch key {
        case "sleep": JournalToday.hours(value)
        case "breath": String(format: "%.1f", value)
        default: "\(Int(value.rounded()))"
        }
    }
    func format(_ v: Double) -> String {
        switch key {
        case "sleep": JournalToday.hours(v)
        case "breath": String(format: "%.1f", v)
        default: "\(Int(v.rounded()))"
        }
    }

    /// Above or below your usual range (or within it); for heart rate and breathing lower is the good side.
    enum Side { case above, within, below }
    var side: Side {
        guard let band else { return value > usual * 1.05 ? .above : value < usual * 0.95 ? .below : .within }
        return value > band.upperBound ? .above : value < band.lowerBound ? .below : .within
    }
    var good: Bool? {
        switch (key, side) {
        case (_, .within): nil
        case ("hrv", let s), ("sleep", let s): s == .above
        default: side == .below
        }
    }
}

/// The morning's readiness on Today (§3.3): the score in a ring, its word, the parts as chips, and what to do with the
/// day. Tap for the professional view.
struct ReadinessSummary: View {
    let score: Int
    let grade: String
    let parts: [BodyPart]
    let advice: Text?
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    static func tint(_ grade: String) -> Color {
        switch grade {
        case "high": Paper.good
        case "low": Paper.fire
        default: Paper.night
        }
    }
    static func word(_ grade: String) -> LocalizedStringKey {
        switch grade {
        case "high": "状态好"
        case "low": "该歇歇"
        default: "一般"
        }
    }

    var body: some View {
        let tint = Self.tint(grade)
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(tint.opacity(0.15), lineWidth: 8)
                    Circle().trim(from: 0, to: shown ? Double(score) / 100 : 0)
                        .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(verbatim: "\(score)").font(PixelFont.font(22).monospacedDigit()).foregroundStyle(tint)
                }
                .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("恢复度").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        Text(Self.word(grade)).font(.headline).foregroundStyle(tint)
                    }
                    FlowChips(parts: parts.filter { $0.key != "breath" })
                    if let advice { advice.font(.subheadline.weight(.bold)).monospacedDigit() }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
            }
            .paperCard(padding: 12)
        }
        .buttonStyle(PressScale())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("看每一项"))
        .task { if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } } }
    }
}

/// The parts as small chips: name, number, and an arrow when it sits outside your usual.
private struct FlowChips: View {
    let parts: [BodyPart]
    var body: some View {
        HStack(spacing: 5) {
            ForEach(parts, id: \.key) { p in
                HStack(spacing: 3) {
                    Text(p.short)
                    Text(verbatim: p.text).font(.caption.weight(.heavy).monospacedDigit())
                    if p.side != .within {
                        Image(systemName: p.side == .above ? "arrow.up" : "arrow.down")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(p.good == true ? Paper.good : Paper.fire)
                    }
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 7).fill(Paper.well.opacity(0.3)))
            }
        }
        .minimumScaleFactor(0.75)
    }
}

/// One of Today's three rings (§3.4): how far to its goal, the number, the goal's name, and a word against your usual.
struct TodayRing: View {
    let icon: String
    let tint: Color
    let progress: Double
    let value: String?
    let name: LocalizedStringKey
    let goal: String?
    let word: LocalizedStringKey?
    var wordColor: Color = Paper.soft
    var kept = false
    var enabled = true
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        if enabled {
            Button(action: open) { metric }
                .buttonStyle(PressScale())
                .accessibilityElement(children: .combine)
        } else {
            metric.accessibilityElement(children: .combine)
        }
    }

    private var metric: some View {
        VStack(spacing: 4) {
            ZStack {
                if value != nil {
                    Circle().stroke(tint.opacity(0.2), lineWidth: 3)
                    Circle().trim(from: 0, to: shown ? min(1, max(0, progress)) : 0)
                        .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if kept {
                    WaxSeal(size: 20).transition(reduceMotion ? .identity : .opacity)
                } else {
                    PixelIcon(name: icon, size: 16)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            Text(name).font(.caption.weight(.bold)).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.7)
            if let value {
                Text(verbatim: value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.75)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            } else {
                Text("无记录").font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            if let goal { Text(verbatim: goal).font(.caption2.monospacedDigit()).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.75) }
            if let word {
                Text(word).font(.caption2.weight(.semibold)).foregroundStyle(wordColor).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .padding(.vertical, 7).padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.35), value: kept)
        .sensoryFeedback(.success, trigger: kept) { old, new in !old && new }
        .task { if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } } }
        .onChange(of: progress) { _, _ in if !shown { shown = true } }
    }
}

/// A folded row under "更多" (§3.7): its name and one number; tap to open what's under it in place.
struct MoreRow<Content: View>: View {
    let title: LocalizedStringKey
    let value: Text?
    @Binding var open: Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : Motion.base) { open.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Text(title).font(.subheadline.weight(.bold))
                    Spacer(minLength: 4)
                    if let value { value.font(.subheadline.weight(.bold).monospacedDigit()) }
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
                .paperCard(padding: 12)
            }
            .buttonStyle(PressScale())
            .accessibilityValue(open ? Text("展开") : Text("收起"))
            if open {
                content().transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
    }
}

// MARK: - Professional views

/// A bar with your usual range shaded and today as a dot (§5.1).
struct RangeBar: View {
    let value: Double
    let band: ClosedRange<Double>?
    let others: [Double]
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let all = others + [value] + (band.map { [$0.lowerBound, $0.upperBound] } ?? [])
        let lo = (all.min() ?? 0), hi = (all.max() ?? 1)
        let pad = max(1e-6, (hi - lo) * 0.15)
        let a = lo - pad, b = hi + pad
        let x = { (v: Double) in (v - a) / (b - a) }
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Paper.well.opacity(0.3))
                if let band {
                    Capsule().fill(Paper.well.opacity(0.75))
                        .frame(width: max(6, w * (x(band.upperBound) - x(band.lowerBound))))
                        .offset(x: w * x(band.lowerBound))
                }
                Circle().fill(tint).overlay(Circle().stroke(Paper.card, lineWidth: 2))
                    .frame(width: 14, height: 14)
                    .offset(x: w * (shown ? x(value) : x(band.map { ($0.lowerBound + $0.upperBound) / 2 } ?? value)) - 7)
            }
        }
        .frame(height: 12)
        .task { if reduceMotion { shown = true } else { withAnimation(Motion.slow.delay(0.1)) { shown = true } } }
        .accessibilityHidden(true)
    }
}

/// The last few readings as a small line, the latest as a dot.
struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { g in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let span = max(1e-6, hi - lo)
            let pts = values.enumerated().map { i, v in
                CGPoint(x: values.count < 2 ? g.size.width : g.size.width * Double(i) / Double(values.count - 1),
                        y: 3 + (g.size.height - 6) * (1 - (v - lo) / span))
            }
            ZStack {
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let last = pts.last { Circle().fill(tint).frame(width: 6, height: 6).position(last) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Readiness, opened (§5.1): each part's number and unit against your usual range, its week, the night's stages, the
/// training load against your four weeks, and cardio fitness.
struct ReadinessSheet: View {
    let score: Int
    let grade: String
    let advice: Text?
    let night: String
    let parts: [BodyPart]
    let deep: Double?
    let rem: Double?
    let load: (ratio: Double, trend: String, week: Int, usual: Int, trimp: Bool)?
    let vo2: [Double]
    let vo2Best: Double?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(night).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.subheadline.weight(.bold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("关闭"))
                }
                HStack(alignment: .center, spacing: 12) {
                    Text(verbatim: "\(score)").font(PixelFont.font(40).monospacedDigit()).foregroundStyle(ReadinessSummary.tint(grade))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("恢复度").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        Text(ReadinessSummary.word(grade)).font(.headline).foregroundStyle(ReadinessSummary.tint(grade))
                    }
                    Spacer(minLength: 0)
                    if let advice { advice.font(.subheadline.weight(.heavy)).monospacedDigit() }
                }
                .paperCard()

                HStack {
                    SectionHeader(title: "组成")
                }
                HStack(spacing: 6) {
                    Capsule().fill(Paper.well.opacity(0.75)).frame(width: 18, height: 8)
                    Text("近 4 周的平常").font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                }
                .padding(.horizontal, 4)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(parts, id: \.key) { partRow($0) }
                }
                .paperCard()

                if let load {
                    SectionHeader(title: "训练负荷")
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("近 7 天 ÷ 前 4 周").font(.subheadline.weight(.bold))
                            Spacer(minLength: 4)
                            Text(verbatim: String(format: "%.1f", load.ratio)).font(PixelFont.font(18).monospacedDigit())
                            Text(load.trend == "spike" ? "加得太快" : load.trend == "dip" ? "偏松" : "正好")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(load.trend == "spike" ? Paper.fire : load.trend == "dip" ? Paper.soft : Paper.good)
                        }
                        LoadBand(ratio: load.ratio)
                        HStack {
                            Text(verbatim: "< 0.8")
                            Spacer()
                            Text(verbatim: "0.8–1.3")
                            Spacer()
                            Text(verbatim: "> 1.3")
                        }
                        .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
                        Divider().overlay(Paper.well)
                        HStack {
                            Text(load.trimp ? "本周 TRIMP" : "本周分钟")
                            Text(verbatim: "\(load.week)").monospacedDigit().fontWeight(.heavy)
                            Spacer()
                            Text("平常")
                            Text(verbatim: "\(load.usual)").monospacedDigit().fontWeight(.heavy)
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .paperCard()
                }

                if let latest = vo2.last {
                    SectionHeader(title: "心肺适能")
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(verbatim: String(format: "%.1f", latest)).font(PixelFont.font(22).monospacedDigit())
                                Text(verbatim: "VO₂max").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                            }
                            HStack(spacing: 4) {
                                Text(verbatim: "ml/kg/min")
                                if let vo2Best { Text("最高 \(String(format: "%.1f", vo2Best))") }
                            }
                            .font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                        }
                        Spacer(minLength: 8)
                        if vo2.count > 1 { Sparkline(values: vo2, tint: Paper.fire).frame(width: 120, height: 40) }
                    }
                    .paperCard()
                }
            }
            .padding(16)
        }
        .foregroundStyle(Paper.ink)
        .environment(\.inJournal, true)
    }

    private func partRow(_ p: BodyPart) -> some View {
        let tint = p.good == nil ? (p.key == "sleep" ? Paper.night : Paper.soft) : p.good! ? Paper.good : Paper.fire
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(p.name).font(.subheadline.weight(.bold))
                Spacer(minLength: 4)
                Text(verbatim: p.text).font(PixelFont.font(18).monospacedDigit())
                if !p.unit.isEmpty { Text(verbatim: p.unit).font(.caption2.weight(.bold)).foregroundStyle(Paper.soft) }
            }
            RangeBar(value: p.value, band: p.band, others: p.week, tint: tint)
            if p.key == "sleep", let deep, let rem {
                SleepStages(minutes: p.value, deep: deep, rem: rem)
            }
            HStack(spacing: 8) {
                if let band = p.band {
                    Text("平常 \(p.format(band.lowerBound))–\(p.format(band.upperBound))")
                } else {
                    if p.key == "sleep" { Text("好觉 \(p.format(p.usual))") } else { Text("平常 \(p.format(p.usual))") }
                }
                Spacer(minLength: 4)
                if p.week.count > 1 {
                    Text("7 天").font(.caption2.weight(.semibold))
                    Sparkline(values: p.week, tint: tint).frame(width: 90, height: 20)
                }
            }
            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(p.name))
        .accessibilityValue(Text(verbatim: "\(p.text) \(p.unit)") + (p.band.map { b in Text("，平常 \(p.format(b.lowerBound)) 到 \(p.format(b.upperBound))") } ?? Text(verbatim: "")))
    }
}

/// Last night's stages: deep, REM and core, as one bar with their times.
private struct SleepStages: View {
    let minutes: Double
    let deep: Double
    let rem: Double

    var body: some View {
        let core = max(0, 1 - deep - rem)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    Rectangle().fill(Color(red: 0.17, green: 0.25, blue: 0.48)).frame(width: max(2, (g.size.width - 4) * deep))
                    Rectangle().fill(Color(red: 0.44, green: 0.54, blue: 0.84)).frame(width: max(2, (g.size.width - 4) * rem))
                    Rectangle().fill(Color(red: 0.68, green: 0.74, blue: 0.91))
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 10)
            HStack(spacing: 10) {
                Text("深睡 \(JournalToday.hours(minutes * deep))")
                Text("REM \(JournalToday.hours(minutes * rem))")
                Text("核心 \(JournalToday.hours(minutes * core))")
            }
            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
        }
    }
}

/// The load ratio on its scale: too light under 0.8, right to 1.3, too fast above (scale 0.4–1.8).
private struct LoadBand: View {
    let ratio: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let x = { (r: Double) in w * (min(1.8, max(0.4, r)) - 0.4) / 1.4 }
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Rectangle().fill(Paper.well.opacity(0.35)).frame(width: x(0.8))
                    Rectangle().fill(Paper.good.opacity(0.3)).frame(width: x(1.3) - x(0.8))
                    Rectangle().fill(Paper.fire.opacity(0.3))
                }
                .clipShape(Capsule())
                Circle().fill(Paper.ink).overlay(Circle().stroke(Paper.card, lineWidth: 2))
                    .frame(width: 14, height: 14).offset(x: x(ratio) - 7)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// Steps, opened (§5.2): today's running total against your usual at each hour and the wish, each hour's steps, the
/// last seven days, and distance, flights and daylight.
struct StepsSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    let target: Double
    let wishTarget: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var hours: [Double] = []
    @State private var usual: [ClosedRange<Double>] = []
    @State private var loaded = false
    @AppStorage(StepGoal.key) private var stepGoal = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var running: [Double] {
        var total = 0.0
        return hours.map { total += $0; return total }
    }
    private var steps: Double { model.stepsSoFar ?? running.last ?? 0 }
    private var hourNow: Int { Calendar.current.component(.hour, from: .now) }
    private var usualNow: ClosedRange<Double>? { usual.indices.contains(hourNow) ? usual[hourNow] : nil }

    private var lastWeek: [(label: String, steps: Double, today: Bool)] {
        let past = view.calendar.suffix(6).map { c -> (label: String, steps: Double, today: Bool) in
            let d = QualityCalendar.parse(c.date) ?? .now
            return (label: d.formatted(.dateTime.weekday(.narrow)), steps: Double(c.steps ?? 0), today: false)
        }
        return past + [(label: String(localized: "今天"), steps: steps, today: true)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: JournalToday.short(steps)).font(PixelFont.font(32).monospacedDigit()).foregroundStyle(Paper.walk)
                            .contentTransition(.numericText())
                        Text("步数 · 今天").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Group {
                            if wishTarget { Text("心愿 \(JournalToday.short(target))") } else { Text("目标 \(JournalToday.short(target))") }
                        }
                        .font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Paper.soft)
                        if steps < target {
                            Text("还差 \(JournalToday.short(target - steps))").font(.subheadline.weight(.heavy).monospacedDigit())
                        } else {
                            Text("达成").font(.subheadline.weight(.heavy)).foregroundStyle(Paper.good)
                        }
                    }
                }
                .paperCard()
                // the close button sits in the corner over the card's top edge, instead of taking a row of its own
                .padding(.trailing, 40)
                .overlay(alignment: .topTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.subheadline.weight(.bold)).foregroundStyle(Paper.soft)
                            .frame(width: 44, height: 44)
                    }
                    .offset(x: 6)
                    .accessibilityLabel(Text("关闭"))
                }

                goalCard

                SectionHeader(title: "到现在", trailing: usualNow.map { String(localized: "平常这时 \(JournalToday.short($0.lowerBound))–\(JournalToday.short($0.upperBound))") })
                runningChart.paperCard(padding: 12)

                SectionHeader(title: "每小时")
                hourlyChart.paperCard(padding: 12)

                SectionHeader(title: "近 7 天")
                weekChart.paperCard(padding: 12)

                if let row = model.todayRow {
                    HStack(spacing: 0) {
                        stat(row.distanceKm.map { String(format: "%.1f", $0) }, "距离 km")
                        Rectangle().fill(Paper.well).frame(width: 1, height: 30)
                        stat(row.flightsClimbed.map { "\(Int($0))" }, "爬楼 层")
                        Rectangle().fill(Paper.well).frame(width: 1, height: 30)
                        stat(row.daylightMinutes.map { "\(Int($0))" }, "日照 分")
                    }
                    .paperCard(padding: 12)
                }
            }
            .padding(16)
        }
        .foregroundStyle(Paper.ink)
        .environment(\.inJournal, true)
        .task {
            async let h = model.stepsByHour()
            async let u = model.usualStepsByHour()
            let (hh, uu) = await (h, u)
            withAnimation(Motion.slow) { hours = hh; usual = uu; loaded = true }
        }
    }

    /// Your own daily goal: minus and plus by 500, and two one-tap choices when they differ from it (your usual's top,
    /// and the guideline). Changing it moves the ring, the charts' dashed line and the Dynamic Island at once.
    private var goalCard: some View {
        let guideline = view.fitness?.targets.stepsAt ?? 7000
        let goal = stepGoal > 0 ? stepGoal : guideline
        let suggested = StepGoal.suggested(usual: view.fitness?.usualRange.steps)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("每天目标").font(.subheadline.weight(.bold))
                Spacer()
                goalButton("minus", enabled: goal - StepGoal.step >= StepGoal.range.lowerBound, label: "少 500 步") { setGoal(goal - StepGoal.step) }
                Text(verbatim: goal.formatted()).font(PixelFont.font(18).monospacedDigit())
                    .contentTransition(.numericText(value: Double(goal)))
                    .frame(minWidth: 64)
                goalButton("plus", enabled: goal + StepGoal.step <= StepGoal.range.upperBound, label: "多 500 步") { setGoal(goal + StepGoal.step) }
            }
            if (suggested != nil && suggested != goal) || goal != guideline {
                HStack(spacing: 8) {
                    if let suggested, suggested != goal {
                        goalChip(Text("按你平常 \(suggested.formatted())")) { setGoal(suggested) }
                    }
                    if goal != guideline {
                        goalChip(Text("健康指南 \(guideline.formatted())")) { setGoal(guideline, guideline: guideline) }
                    }
                }
                .transition(.opacity)
            }
        }
        .paperCard(padding: 12)
        .sensoryFeedback(.selection, trigger: stepGoal)
        .animation(reduceMotion ? Motion.fast : Motion.base, value: stepGoal)
    }

    private func setGoal(_ n: Int, guideline: Int? = nil) {
        let v = min(StepGoal.range.upperBound, max(StepGoal.range.lowerBound, n))
        // Back on the guideline: unset, so it follows the guideline if that ever changes.
        stepGoal = v == (guideline ?? view.fitness?.targets.stepsAt ?? 7000) ? 0 : v
        Analytics.event("step_goal", ["goal": v])
        Task { await model.refreshToday() }
    }

    private func goalButton(_ icon: String, enabled: Bool, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.subheadline.weight(.bold))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Paper.well))
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(Text(label))
    }

    private func goalChip(_ text: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            text.font(.caption.weight(.bold).monospacedDigit())
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().strokeBorder(Paper.walk.opacity(0.5)))
                .foregroundStyle(Paper.walk)
        }
        .buttonStyle(PressScale())
    }

    private func stat(_ value: String?, _ name: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: value ?? "—").font(PixelFont.font(16).monospacedDigit())
            Text(name).font(.caption2.weight(.bold)).foregroundStyle(Paper.soft)
        }
        .frame(maxWidth: .infinity)
    }

    /// Today's running total (by each hour's end) over your usual band, with the wish as a dashed line.
    private var runningChart: some View {
        Chart {
            ForEach(Array(usual.enumerated()), id: \.offset) { h, r in
                AreaMark(x: .value("h", h + 1), yStart: .value("lo", r.lowerBound), yEnd: .value("hi", r.upperBound))
                    .foregroundStyle(Paper.well.opacity(0.55))
                    .interpolationMethod(.monotone)
            }
            RuleMark(y: .value("target", target))
                .foregroundStyle(Paper.walk)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            ForEach(Array(([0] + running).enumerated()), id: \.offset) { h, v in
                LineMark(x: .value("h", h), y: .value("steps", v), series: .value("s", "today"))
                    .foregroundStyle(Paper.walk)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = running.last {
                PointMark(x: .value("h", running.count), y: .value("steps", last))
                    .foregroundStyle(Paper.walk)
                    .symbolSize(60)
            }
        }
        .chartXScale(domain: 0...24)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18, 24]) { v in AxisValueLabel { Text(verbatim: "\(v.as(Int.self) ?? 0)") } }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Paper.well.opacity(0.4))
                AxisValueLabel { Text(verbatim: JournalToday.short(v.as(Double.self) ?? 0)) }
            }
        }
        .frame(height: 160)
        .accessibilityLabel(Text("累计步数"))
        .accessibilityValue(Text(verbatim: JournalToday.short(steps)) + (usualNow.map { r in Text("，平常这时 \(JournalToday.short(r.lowerBound)) 到 \(JournalToday.short(r.upperBound))") } ?? Text(verbatim: "")))
    }

    private var hourlyChart: some View {
        Chart {
            ForEach(0..<24, id: \.self) { h in
                // an hour's own span on a number axis (a ratio width has no band to take a ratio of there, and
                // drew nothing)
                BarMark(xStart: .value("from", Double(h) - 0.36), xEnd: .value("to", Double(h) + 0.36),
                        y: .value("steps", h < hours.count ? hours[h] : 0))
                    .foregroundStyle(Paper.walk)
                    .cornerRadius(2)
            }
        }
        .chartXScale(domain: -0.5...23.5)
        .chartXAxis {
            AxisMarks(values: [0, 6, 12, 18]) { v in AxisValueLabel { Text(verbatim: "\(v.as(Int.self) ?? 0)") } }
        }
        .chartYAxis(.hidden)
        .frame(height: 90)
        .accessibilityLabel(Text("每小时"))
    }

    private var weekChart: some View {
        let range = JournalToday.band(view.fitness?.usualRange.steps)
        return VStack(alignment: .leading, spacing: 6) {
            Chart {
                if let range {
                    RectangleMark(yStart: .value("lo", range.lowerBound), yEnd: .value("hi", range.upperBound))
                        .foregroundStyle(Paper.well.opacity(0.45))
                }
                RuleMark(y: .value("target", target))
                    .foregroundStyle(Paper.walk)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                ForEach(Array(lastWeek.enumerated()), id: \.offset) { i, d in
                    BarMark(x: .value("d", "\(i)"), y: .value("steps", d.steps), width: .ratio(0.6))
                        .foregroundStyle(Paper.walk.opacity(d.steps >= target || d.today ? 1 : 0.5))
                        .cornerRadius(4)
                }
            }
            .chartXAxis {
                AxisMarks { v in
                    AxisValueLabel {
                        if let i = v.as(String.self).flatMap(Int.init), lastWeek.indices.contains(i) { Text(verbatim: lastWeek[i].label) }
                    }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 120)
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Rectangle().fill(Paper.walk).frame(width: 14, height: 2)
                    Text(wishTarget ? "心愿" : "目标")
                }
                if let range {
                    HStack(spacing: 4) {
                        Rectangle().fill(Paper.well.opacity(0.6)).frame(width: 14, height: 10)
                        Text("平常 \(JournalToday.short(range.lowerBound))–\(JournalToday.short(range.upperBound))")
                    }
                }
            }
            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("近 7 天"))
    }
}
