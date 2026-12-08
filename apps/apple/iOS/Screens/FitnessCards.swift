import PulselingKit
import Charts
import SwiftUI

/// This morning's readiness (engine fitness.ts): one number, a word for it, and the three things it's made of, each
/// against your own usual, so it never reads as a verdict from nowhere. On a low morning, resting earns the workout
/// beans too, and the card says so.
struct ReadinessCard: View {
    struct Part: Hashable { let key: String; let value: Double; let usual: Double; let score: Int }
    let score: Int
    let grade: String
    let rest: Bool
    let parts: [Part]
    var restBeans = 5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var open = false

    /// Biggest pull on the score first (furthest from 70, the ordinary morning).
    private var ranked: [Part] { parts.sorted { abs($0.score - 70) > abs($1.score - 70) } }

    private var tint: Color {
        switch grade {
        case "high": Paper.good
        case "low": Paper.fire
        default: Paper.night
        }
    }
    private var word: LocalizedStringKey {
        switch grade {
        case "high": "状态好"
        case "low": "该歇歇"
        default: "一般"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: "\(shown ? score : 0)")
                    .font(PixelFont.font(34).monospacedDigit())
                    .foregroundStyle(tint)
                    .contentTransition(.numericText(value: Double(score)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("恢复度").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                    Text(word).font(.subheadline.weight(.bold)).foregroundStyle(tint)
                }
                Spacer(minLength: 0)
                if rest {
                    HStack(spacing: 4) {
                        Text("歇着也算").font(.caption.weight(.bold))
                        BeanIcon(size: 14)
                        Text(verbatim: "+\(restBeans)").font(.caption.weight(.bold)).monospacedDigit()
                    }
                    .foregroundStyle(Paper.ink)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Paper.well.opacity(0.35)))
                }
            }
            ForEach(Array(ranked.prefix(open ? ranked.count : 1)), id: \.key) { p in
                row(p).transition(.opacity.combined(with: .move(edge: .top)))
            }
            if parts.count > 1 {
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, -6)
            }
        }
        .paperCard(padding: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            guard parts.count > 1 else { return }
            withAnimation(reduceMotion ? nil : Motion.base) { open.toggle() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text(open ? "收起" : "全部")) { open.toggle() }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } }
        }
    }

    private func row(_ p: Part) -> some View {
        HStack(spacing: 8) {
            Image(systemName: Self.icon(p.key)).font(.caption.weight(.semibold)).foregroundStyle(Paper.soft).frame(width: 18)
            Text(Self.name(p.key)).font(.caption.weight(.semibold)).frame(width: 64, alignment: .leading)
            if p.score != 70 {
                PixelGlyph(kind: p.score > 70 ? .up : .down, color: p.score > 70 ? Paper.good : Paper.fire, size: 9)
            }
            Text(verbatim: Self.text(p.key, p.value)).font(.caption.weight(.bold).monospacedDigit())
            Text(Self.against(p.key)).font(.caption2).foregroundStyle(Paper.soft)
            Text(verbatim: Self.text(p.key, p.usual)).font(.caption2.monospacedDigit()).foregroundStyle(Paper.soft)
            Spacer(minLength: 4)
            Capsule().fill(Paper.soft.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(tint).scaleEffect(x: shown ? max(0.04, Double(p.score) / 100) : 0.04, anchor: .leading)
                }
                .frame(width: 56, height: 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    /// Sleep is against what a good night needs; the others against your usual.
    static func against(_ key: String) -> LocalizedStringKey { key == "sleep" ? "要" : "平常" }

    static func icon(_ key: String) -> String {
        switch key {
        case "hrv": "waveform.path.ecg"
        case "rhr": "heart.fill"
        case "breath": "lungs.fill"
        default: "moon.fill"
        }
    }
    static func name(_ key: String) -> LocalizedStringKey {
        switch key {
        case "hrv": "心率变异"
        case "rhr": "静息心率"
        case "breath": "呼吸"
        default: "睡眠"
        }
    }
    static func text(_ key: String, _ v: Double) -> String {
        switch key {
        case "hrv": "\(Int(v.rounded())) ms"
        case "rhr": "\(Int(v.rounded()))"
        case "breath": String(format: "%.1f", v)
        default: Duration.seconds(v * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
        }
    }
}

/// The week against the guidelines (WHO 2020 and the step studies): four rings, each its count over its target; all
/// four closed by Sunday bring the week's beans.
struct GuideRings: View {
    struct Ring: Hashable { let key: String; let done: Int; let target: Int }
    let rings: [Ring]
    let beans: Int
    /// Keeping it up (docs/design/39 §2.1): this week's seven days (true: it helped a ring; nil: not yet), the run
    /// of kept weeks, and the freeze (held / can buy at `freezePrice`, with `wallet` beans to spend).
    var days: [Bool?] = []
    var streak = 0
    var freezes = 0
    var freezePrice = 40
    var wallet = 0
    var buyFreeze: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var allMet: Bool { rings.allSatisfy { $0.done >= $0.target } }

    var body: some View {
        VStack(spacing: 10) {
            if !days.isEmpty { weekRow.animation(reduceMotion ? nil : Motion.base, value: freezes) }
            HStack(spacing: 6) {
                ForEach(rings, id: \.key) { ring($0) }
            }
            HStack(spacing: 4) {
                Spacer()
                Image(systemName: allMet ? "checkmark.seal.fill" : "seal")
                    .foregroundStyle(allMet ? Paper.good : Paper.soft)
                BeanIcon(size: 14).opacity(allMet ? 1 : 0.5)
                Text(verbatim: "+\(beans)").font(.caption.weight(.bold)).monospacedDigit()
                    .foregroundStyle(allMet ? Paper.ink : Paper.soft)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("豆子"))
            .accessibilityValue(Text(verbatim: "+\(beans)"))
        }
        .paperCard(padding: 12)
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.spring(duration: 0.8, bounce: 0.2)) { shown = true } }
        }
    }

    /// Seven dots, Monday first, lit for days that helped a ring; the run of weeks and the freeze on the right.
    private var weekRow: some View {
        HStack(spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, lit in
                VStack(spacing: 3) {
                    Circle()
                        .fill(lit == true ? Paper.fire : Paper.soft.opacity(lit == nil ? 0.12 : 0.28))
                        .frame(width: 12, height: 12)
                        .overlay { if lit == true { Image(systemName: "checkmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(.white) } }
                        .scaleEffect(lit == true && shown ? 1 : 0.85)
                    Text(verbatim: QualityCalendar.weekdays[i]).font(.system(size: 9, weight: .semibold)).foregroundStyle(Paper.soft)
                }
                .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.4).delay(Double(i) * 0.04), value: shown)
            }
            Spacer(minLength: 6)
            if streak > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill").foregroundStyle(Paper.fire)
                    Text("\(streak) 周").font(.caption.weight(.bold).monospacedDigit()).contentTransition(.numericText(value: Double(streak)))
                }
                .accessibilityElement(children: .combine)
            }
            freeze
        }
    }

    /// Held: a blue snowflake. Not held: a faint one that buys it (grey when there aren't enough beans).
    @ViewBuilder private var freeze: some View {
        if freezes > 0 {
            Image(systemName: "snowflake").font(.caption.weight(.bold)).foregroundStyle(Paper.night)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text("冰冻"))
        } else if let buyFreeze, streak > 0 {
            Button(action: buyFreeze) {
                HStack(spacing: 2) {
                    Image(systemName: "snowflake").font(.caption2.weight(.bold))
                    BeanIcon(size: 11)
                    Text(verbatim: "\(freezePrice)").font(.caption2.weight(.bold).monospacedDigit())
                }
                .foregroundStyle(Paper.soft)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Capsule().strokeBorder(Paper.soft.opacity(0.4)))
            }
            .buttonStyle(PressScale())
            .disabled(wallet < freezePrice)
            .opacity(wallet < freezePrice ? 0.45 : 1)
            .accessibilityLabel(Text("冰冻"))
            .accessibilityValue(Text(verbatim: "\(freezePrice)"))
        }
    }

    private func ring(_ r: Ring) -> some View {
        let fraction = r.target > 0 ? min(1, Double(r.done) / Double(r.target)) : 0
        let tint = Self.tint(r.key)
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: shown ? max(0.001, fraction) : 0.001)
                    .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: Self.icon(r.key)).font(.system(size: 13, weight: .bold)).foregroundStyle(tint)
            }
            .frame(width: 46, height: 46)
            Text(verbatim: "\(r.done)/\(r.target)").font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(r.done >= r.target ? Paper.good : Paper.ink)
                .contentTransition(.numericText(value: Double(r.done)))
            Text(Self.name(r.key)).font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Self.name(r.key)))
        .accessibilityValue(Text(verbatim: "\(r.done)/\(r.target)"))
    }

    static func icon(_ key: String) -> String {
        switch key {
        case "minutes": "figure.run"
        case "strength": "dumbbell.fill"
        case "steps": "shoeprints.fill"
        default: "moon.fill"
        }
    }
    static func name(_ key: String) -> LocalizedStringKey {
        switch key {
        case "minutes": "运动分钟"
        case "strength": "力量天数"
        case "steps": "七千步天数"
        default: "好觉"
        }
    }
    static func tint(_ key: String) -> Color {
        switch key {
        case "minutes": Paper.fire
        case "strength": Color(red: 0.55, green: 0.30, blue: 0.62)
        case "steps": Paper.walk
        default: Paper.night
        }
    }
}

/// The Data page's rhythm: how regular bedtimes were this week, this week's load against the four before (training
/// load when the watch measured it, else minutes), and how deep and dreaming the week's sleep was.
struct RhythmCard: View {
    let bedtimeSpread: Int?
    let loadWeek: Int?
    let loadUsual: Int?
    let loadTrend: String?
    var loadIsTrimp = false
    var deep: Double? = nil
    var rem: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let spread = bedtimeSpread {
                HStack(spacing: 10) {
                    Image(systemName: "bed.double.fill").foregroundStyle(Palette.muted).frame(width: 22)
                    Text("作息").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(verbatim: "±\(spread)").font(.headline.monospacedDigit())
                    Text("分").font(.caption).foregroundStyle(Tone.muted)
                    tag(Self.regularity(spread))
                }
                .accessibilityElement(children: .combine)
            }
            if let week = loadWeek, let usual = loadUsual, let trend = loadTrend {
                HStack(spacing: 10) {
                    Image(systemName: "chart.bar.fill").foregroundStyle(Palette.muted).frame(width: 22)
                    Text(loadIsTrimp ? "训练负荷" : "运动量").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(verbatim: "\(week)").font(.headline.monospacedDigit())
                    Text("平常").font(.caption).foregroundStyle(Tone.muted)
                    Text(verbatim: "\(usual)").font(.caption.monospacedDigit()).foregroundStyle(Tone.muted)
                    tag(Self.load(trend))
                }
                .accessibilityElement(children: .combine)
            }
            if let deep, let rem {
                HStack(spacing: 10) {
                    Image(systemName: "moon.zzz.fill").foregroundStyle(Palette.muted).frame(width: 22)
                    Text("睡眠结构").font(.subheadline.weight(.semibold))
                    Spacer()
                    share("深睡", deep, good: deep >= 0.13)
                    share("REM", rem, good: rem >= 0.18)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// One sleep stage's share, green when in the usual healthy range (deep 13–23 %, REM 20–25 %, loosely).
    private func share(_ name: LocalizedStringKey, _ v: Double, good: Bool) -> some View {
        HStack(spacing: 3) {
            Text(name).font(.caption).foregroundStyle(Tone.muted)
            Text(verbatim: "\(Int((v * 100).rounded()))%").font(.headline.monospacedDigit()).foregroundStyle(good ? Palette.good : Color.primary)
        }
    }

    struct Tag { let text: LocalizedStringKey; let color: Color }

    static func regularity(_ spread: Int) -> Tag {
        if spread <= 30 { return Tag(text: "规律", color: Palette.good) }
        if spread <= 60 { return Tag(text: "一般", color: Palette.muted) }
        return Tag(text: "不规律", color: Palette.bad)
    }

    static func load(_ trend: String) -> Tag {
        switch trend {
        case "spike": Tag(text: "加得太快", color: Palette.bad)
        case "dip": Tag(text: "偏少", color: Palette.muted)
        default: Tag(text: "正好", color: Palette.good)
        }
    }

    private func tag(_ t: Tag) -> some View {
        Text(t.text).font(.caption.weight(.bold)).foregroundStyle(t.color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(t.color.opacity(0.14)))
    }
}

/// The last two weeks' workouts, newest first: what, how long, how hard the heart worked (average), and the training
/// load it carried (TRIMP: minutes weighted by heart-rate zone), which is what earns the bigger workout beans.
struct WorkoutLog: View {
    struct Item: Hashable { let date: String; let activity: String; let kind: String; let minutes: Double; let avgHr: Double?; let trimp: Double?; var recovery: Double? = nil }
    let items: [Item]
    let tiers: [BeanEarn.Tier]
    var limit = 6

    @State private var all = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.prefix(all ? items.count : limit).enumerated()), id: \.offset) { i, w in
                if i > 0 { Divider().opacity(0.4) }
                row(w).transition(.opacity)
            }
            if items.count > limit {
                Button {
                    withAnimation(Motion.base) { all.toggle() }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(all ? 180 : 0))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Tone.muted)
                .accessibilityLabel(Text(all ? "收起" : "全部"))
            }
        }
    }

    private func row(_ w: Item) -> some View {
        HStack(spacing: 10) {
            Image(systemName: Self.icon(w.activity, w.kind))
                .font(.body.weight(.semibold))
                .foregroundStyle(Self.tint(w.kind))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.name(w.activity, w.kind)).font(.subheadline.weight(.semibold))
                if let d = QualityCalendar.parse(w.date) {
                    Text(d, format: .dateTime.month(.defaultDigits).day().weekday(.abbreviated)).font(.caption2).foregroundStyle(Tone.muted)
                }
            }
            Spacer(minLength: 6)
            Text("\(Int(w.minutes.rounded())) 分").font(.caption.weight(.bold).monospacedDigit())
            if let hr = w.avgHr {
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill").font(.system(size: 9))
                    Text(verbatim: "\(Int(hr.rounded()))").font(.caption.monospacedDigit())
                }
                .foregroundStyle(Palette.bad.opacity(0.8))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("平均心率"))
                .accessibilityValue(Text(verbatim: "\(Int(hr.rounded()))"))
            }
            if let rec = w.recovery {
                // How far the heart rate fell in the minute after (docs/design/39 §3.2): quicker is fitter.
                HStack(spacing: 1) {
                    Image(systemName: "arrow.down").font(.system(size: 8, weight: .heavy))
                    Text(verbatim: "\(Int(rec.rounded()))").font(.caption.monospacedDigit())
                }
                .foregroundStyle(Palette.good)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("心率恢复"))
                .accessibilityValue(Text(verbatim: "\(Int(rec.rounded()))"))
            }
            load(w.trimp)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// The load, with a bean mark when it alone reached a bean tier.
    private func load(_ trimp: Double?) -> some View {
        let beans = tiers.last { (trimp ?? 0) >= $0.at }?.beans
        return HStack(spacing: 3) {
            Text("负荷").font(.caption2).foregroundStyle(Tone.muted)
            Text(verbatim: trimp.map { "\(Int($0.rounded()))" } ?? "–").font(.caption.weight(.bold).monospacedDigit())
            if let beans {
                BeanIcon(size: 11)
                Text(verbatim: "\(beans)").font(.caption2.weight(.bold).monospacedDigit())
            }
        }
        .frame(minWidth: 62, alignment: .trailing)
    }

    static func icon(_ activity: String, _ kind: String) -> String {
        switch activity {
        case "running": "figure.run"
        case "walking", "hiking": "figure.walk"
        case "cycling": "figure.outdoor.cycle"
        case "swimming": "figure.pool.swim"
        case "yoga": "figure.yoga"
        case "rowing": "figure.rower"
        case "elliptical": "figure.elliptical"
        case "stairClimbing": "figure.stair.stepper"
        case "dance": "figure.dance"
        default:
            switch kind {
            case "strength": "dumbbell.fill"
            case "interval": "bolt.heart.fill"
            case "walk": "figure.walk"
            case "cardio": "heart.circle.fill"
            default: "figure.mixed.cardio"
            }
        }
    }

    static func name(_ activity: String, _ kind: String) -> LocalizedStringKey {
        switch activity {
        case "running": "跑步"
        case "walking": "步行"
        case "hiking": "徒步"
        case "cycling": "骑车"
        case "swimming": "游泳"
        case "yoga": "瑜伽"
        case "rowing": "划船"
        case "elliptical": "椭圆机"
        case "stairClimbing": "爬楼"
        case "dance": "跳舞"
        default:
            switch kind {
            case "strength": "力量训练"
            case "interval": "间歇训练"
            case "walk": "步行"
            case "cardio": "有氧"
            default: "运动"
            }
        }
    }

    static func tint(_ kind: String) -> Color {
        switch kind {
        case "strength": Color(red: 0.55, green: 0.30, blue: 0.62)
        case "interval": Palette.bad
        case "walk": Palette.good
        default: Palette.accent
        }
    }
}

/// Cardio fitness (VO2max, ml/kg/min): the latest reading large, the last three months as a line, and the best so
/// far; beating it by `step` earns the record beans.
struct Vo2Card: View {
    struct Point: Hashable { let date: Date; let value: Double }
    let points: [Point]
    let best: Double?
    let step: Double
    let beans: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: points.last.map { String(format: "%.1f", $0.value) } ?? "–")
                    .font(.title.weight(.bold).monospacedDigit())
                Text(verbatim: "VO₂max").font(.caption.weight(.semibold)).foregroundStyle(Tone.muted)
                Spacer()
                if let best {
                    HStack(spacing: 4) {
                        Image(systemName: "trophy.fill").font(.caption).foregroundStyle(Palette.accent)
                        Text(verbatim: String(format: "%.1f", best + step)).font(.caption.weight(.bold).monospacedDigit())
                        BeanIcon(size: 13)
                        Text(verbatim: "+\(beans)").font(.caption.weight(.bold).monospacedDigit())
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("新纪录"))
                    .accessibilityValue(Text(verbatim: String(format: "%.1f, +%ld", best + step, beans)))
                }
            }
            if points.count >= 2 {
                Chart {
                    ForEach(points, id: \.date) { p in
                        LineMark(x: .value("日期", p.date), y: .value("VO₂max", p.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Palette.accent)
                        AreaMark(x: .value("日期", p.date), yStart: .value("", lower), yEnd: .value("VO₂max", p.value))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Palette.accent.opacity(0.12).gradient)
                    }
                    if let best {
                        RuleMark(y: .value("最好", best)).foregroundStyle(Palette.muted.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .chartYScale(domain: lower...upper)
                .chartXAxis { AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
                .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                .frame(height: 110)
                .mask(alignment: .leading) {
                    GeometryReader { g in Rectangle().frame(width: shown ? g.size.width : 0) }
                }
                .accessibilityHidden(true)
            }
        }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } }
        }
    }

    private var lower: Double { floor((points.map(\.value).min() ?? 30) - 2) }
    private var upper: Double { ceil(max(points.map(\.value).max() ?? 40, best ?? 0) + 2) }
}

/// Today's training stimulus (docs/design/39 §1.1): a pixel bar that fills upward through warm-up, effective, enough
/// and over, the lines set each morning from your fitness, fatigue and readiness. One line of text says how far to the
/// next mark. Tap for today's curve, a step for each workout. Last night's "练" stamp says yesterday's training stuck.
struct StimulusCard: View {
    struct Lines: Equatable { let effective: Double; let enough: Double; let over: Double; let estimate: Bool; let perMinute: Double }
    struct Session: Hashable { let start: Double; let load: Double; let activity: String; let kind: String }
    enum Zone: Int, Comparable {
        case warm, effective, enough, over
        static func < (a: Zone, b: Zone) -> Bool { a.rawValue < b.rawValue }
    }

    let lines: Lines
    /// Today's load so far, in the lines' unit.
    let load: Double
    let sessions: [Session]
    /// Last night's stamp: "full", "half" or nil.
    var grew: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var open = false
    @State private var shown = false

    private static let segments = 20
    private var top: Double { max(lines.over * 1.15, load * 1.02, 1) }

    static func zone(_ load: Double, _ l: Lines) -> Zone {
        load >= l.over ? .over : load >= l.enough ? .enough : load >= l.effective ? .effective : .warm
    }
    static func tint(_ z: Zone) -> Color {
        switch z {
        case .warm: Paper.soft
        case .effective: Color(red: 0.86, green: 0.62, blue: 0.12)
        case .enough: Paper.good
        case .over: Paper.fire
        }
    }
    static func name(_ z: Zone) -> LocalizedStringKey {
        switch z {
        case .warm: "热身"
        case .effective: "有效"
        case .enough: "足够"
        case .over: "过量"
        }
    }

    private var zone: Zone { Self.zone(load, lines) }

    /// Today's load as the phone reads it, in the lines' unit: TRIMP, or guide minutes × perMinute.
    static func load(_ row: DailyHealth?, trimp: Bool, perMinute: Double) -> Double {
        if trimp { return row?.trimp ?? 0 }
        return ((row?.highIntensityMinutes ?? 0) + (row?.highHrZoneMinutes ?? 0)) * perMinute
    }

    /// `date` is the day before `today` (both yyyy-MM-dd).
    static func isYesterday(_ date: String, today: String) -> Bool {
        guard let d = QualityCalendar.parse(date), let t = QualityCalendar.parse(today),
              let y = Calendar.current.date(byAdding: .day, value: -1, to: t) else { return false }
        return Calendar.current.isDate(d, inSameDayAs: y)
    }

    /// Minutes of moderate effort to the next mark, rounded up to five.
    private func minutes(to mark: Double) -> Int {
        let m = max(0, mark - load) / max(1, lines.perMinute)
        return max(5, Int((m / 5).rounded(.up)) * 5)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "flame.fill").font(.subheadline.weight(.bold)).foregroundStyle(Self.tint(zone))
                Text("刺激").font(.subheadline.weight(.bold))
                Text(Self.name(zone)).font(.caption.weight(.bold)).foregroundStyle(Self.tint(zone))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Self.tint(zone).opacity(0.14)))
                    .contentTransition(.opacity)
                Spacer(minLength: 4)
                if let grew { stamp(full: grew == "full") }
            }
            bar
            HStack(spacing: 4) {
                next.font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
                    .contentTransition(.numericText())
                Spacer(minLength: 4)
                if !sessions.isEmpty {
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
            }
            if open { curve.transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .paperCard(padding: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !sessions.isEmpty else { return }
            withAnimation(reduceMotion ? nil : Motion.base) { open.toggle() }
        }
        .sensoryFeedback(.success, trigger: zone) { old, new in new > old && new != .over }
        .animation(reduceMotion ? nil : Motion.slow, value: zone)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("刺激"))
        .accessibilityValue(Text(Self.name(zone)))
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } }
        }
    }

    @ViewBuilder private var next: some View {
        switch zone {
        case .warm: Text("再 ≈ \(minutes(to: lines.effective)) 分 有效")
        case .effective: Text("再 ≈ \(minutes(to: lines.enough)) 分 足够")
        case .enough, .over: Text("足够 ✓")
        }
    }

    /// Twenty blocks: lit in the colour of the zone each stands in, up to today's load; plain paper beyond (a tinted
    /// empty block read as filled). A tick and its name where effective and enough begin.
    private var bar: some View {
        let step = top / Double(Self.segments)
        let lit = shown ? Int((load / step).rounded(.down)) : 0
        return VStack(spacing: 3) {
            HStack(spacing: 2) {
                ForEach(0..<Self.segments, id: \.self) { i in
                    let z = Self.zone((Double(i) + 0.5) * step, lines)
                    let on = i < lit || (i == 0 && load > 0 && shown)
                    Rectangle().fill(on ? AnyShapeStyle(Self.tint(z)) : AnyShapeStyle(Paper.well.opacity(0.35)))
                }
            }
            .frame(height: 14)
            .overlay {
                GeometryReader { g in
                    ForEach([lines.effective, lines.enough], id: \.self) { mark in
                        Rectangle().fill(Paper.ink.opacity(0.7)).frame(width: 2, height: 20)
                            .position(x: g.size.width * min(1, mark / top), y: g.size.height / 2)
                    }
                }
            }
            GeometryReader { g in
                ForEach([(lines.effective, Zone.effective), (lines.enough, Zone.enough)], id: \.0) { m in
                    Text(Self.name(m.1)).font(.caption2.weight(.bold)).foregroundStyle(Paper.soft).fixedSize()
                        .position(x: g.size.width * min(1, m.0 / top), y: 6)
                }
            }
            .frame(height: 12)
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.15), value: lit)
    }

    /// "练": last night turned yesterday's training into strength; half-inked when the night was short.
    private func stamp(full: Bool) -> some View {
        Text("练")
            .font(.system(size: 13, weight: .heavy, design: .serif))
            .foregroundStyle(Paper.fire.opacity(full ? 0.9 : 0.45))
            .frame(width: 26, height: 26)
            .overlay(Circle().strokeBorder(Paper.fire.opacity(full ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 1.5, dash: full ? [] : [2, 2])))
            .rotationEffect(.degrees(-12))
            .accessibilityLabel(Text("练"))
    }

    /// Today since six: the load climbing a step per workout (stamped with its icon), against the three lines.
    private var curve: some View {
        let now = Double(Calendar.current.component(.hour, from: .now) * 60 + Calendar.current.component(.minute, from: .now))
        let sorted = sessions.sorted { $0.start < $1.start }
        var points: [(x: Double, y: Double)] = [(360, 0)]
        var sum = 0.0
        for s in sorted {
            points.append((s.start, sum))
            sum += s.load
            points.append((s.start, sum))
        }
        // The rest of the day's load (heart rate outside workouts) lands at now.
        points.append((max(now, (sorted.last?.start ?? 360) + 1), max(sum, load)))
        return Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                LineMark(x: .value("时间", p.x), y: .value("刺激", p.y))
                    .foregroundStyle(Paper.ink)
                    .interpolationMethod(.linear)
            }
            ForEach(sorted, id: \.self) { s in
                PointMark(x: .value("时间", s.start), y: .value("刺激", 0))
                    .symbolSize(0)
                    .annotation(position: .top, spacing: 0) {
                        Image(systemName: WorkoutLog.icon(s.activity, s.kind)).font(.system(size: 11, weight: .bold)).foregroundStyle(WorkoutLog.tint(s.kind))
                    }
            }
            ForEach([Zone.effective, .enough, .over], id: \.self) { z in
                RuleMark(y: .value("刺激", z == .effective ? lines.effective : z == .enough ? lines.enough : lines.over))
                    .foregroundStyle(Self.tint(z).opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, alignment: .leading, spacing: 1) {
                        Text(Self.name(z)).font(.system(size: 9, weight: .semibold)).foregroundStyle(Self.tint(z))
                    }
            }
        }
        .chartXScale(domain: 360...max(1440, now))
        .chartYScale(domain: 0...top)
        .chartXAxis {
            AxisMarks(values: [360.0, 720.0, 1080.0, 1440.0]) { v in
                AxisValueLabel { if let m = v.as(Double.self) { Text(verbatim: "\(Int(m) / 60):00") } }.font(.caption2)
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 120)
        .accessibilityHidden(true)
    }
}

/// The form line (docs/design/39 §1.2): your last seven days' daily load against the band your four weeks before
/// make (×0.8–1.3), a month of it, today at the end; a stamp on days with a workout. Under 28 days: an hourglass.
struct FormLineCard: View {
    struct Day: Hashable { let date: Date; let value: Double; let low: Double; let high: Double; let kind: String? }
    let days: [Day]
    let trimp: Bool
    let need: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var selected: Date?

    private var last: Day? { days.last }
    private var trend: String? {
        guard let d = last else { return nil }
        return d.value > d.high ? "spike" : d.value < d.low ? "dip" : "steady"
    }
    private var word: RhythmCard.Tag? { trend.map(RhythmCard.load) }

    var body: some View {
        if need > 0 || days.isEmpty {
            // Not drawn yet: how many more worn days, and the days so far filling a bar.
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "hourglass").foregroundStyle(Palette.muted)
                    Text("还要 \(max(1, need)) 天").font(.headline.monospacedDigit())
                    Spacer()
                    Text(verbatim: "\(max(0, 28 - need))/28").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
                }
                PixelBar(value: Double(max(0, 28 - need)) / 28, color: Paper.good, segments: 28, height: 8)
            }
            .accessibilityElement(children: .combine)
        } else {
            chart
        }
    }

    private var chart: some View {
        let pick = selected.flatMap { s in days.first { Calendar.current.isDate($0.date, inSameDayAs: s) } } ?? last
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(trimp ? "负荷" : "运动量").font(.caption).foregroundStyle(Tone.muted)
                Text(verbatim: "\(Int(pick?.value ?? 0))").font(.headline.monospacedDigit()).contentTransition(.numericText())
                Text("平常").font(.caption).foregroundStyle(Tone.muted)
                Text(verbatim: "\(Int(pick?.low ?? 0))–\(Int(pick?.high ?? 0))").font(.caption.monospacedDigit()).foregroundStyle(Tone.muted)
                Spacer()
                if let word { tag(word) }
            }
            Chart {
                ForEach(days, id: \.date) { d in
                    AreaMark(x: .value("日期", d.date, unit: .day), yStart: .value("低", d.low), yEnd: .value("高", d.high))
                        .foregroundStyle(Palette.good.opacity(0.18))
                        .interpolationMethod(.monotone)
                }
                ForEach(days, id: \.date) { d in
                    LineMark(x: .value("日期", d.date, unit: .day), y: .value("负荷", d.value))
                        .foregroundStyle(Color.primary)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(days.filter { $0.kind != nil }, id: \.date) { d in
                    PointMark(x: .value("日期", d.date, unit: .day), y: .value("负荷", d.value))
                        .symbolSize(0)
                        .annotation(position: .top, spacing: 2) {
                            Image(systemName: WorkoutLog.icon("", d.kind ?? "other")).font(.system(size: 8, weight: .bold)).foregroundStyle(WorkoutLog.tint(d.kind ?? "other"))
                        }
                }
                if let pick {
                    RuleMark(x: .value("日期", pick.date, unit: .day)).foregroundStyle(Palette.muted.opacity(0.3))
                    PointMark(x: .value("日期", pick.date, unit: .day), y: .value("负荷", pick.value)).foregroundStyle(Color.primary).symbolSize(36)
                }
            }
            .chartXSelection(value: $selected)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day()).font(.caption2)
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 150)
            .mask {
                GeometryReader { g in
                    Rectangle().frame(width: shown ? g.size.width : 0).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .onAppear {
                if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.7)) { shown = true } }
            }
            HStack(spacing: 6) {
                ForEach(["dip", "steady", "spike"], id: \.self) { t in
                    tag(RhythmCard.load(t)).opacity(t == trend ? 1 : 0.3)
                }
            }
        }
    }

    private func tag(_ t: RhythmCard.Tag) -> some View {
        Text(t.text).font(.caption.weight(.bold)).foregroundStyle(t.color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(t.color.opacity(0.14)))
    }
}

/// Body weather (docs/design/39 §5.2): last night's signals against your four weeks, as weather. Clear isn't shown.
/// Each signal that sits off gets its arrow and name; two or more offer a rest right here (§5.1).
struct WeatherStrip: View {
    struct Signal: Hashable { let id: String; let delta: Double }
    let level: Int
    let signals: [Signal]
    let resting: Bool
    let rest: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: Self.icon(level))
                .font(.title3.weight(.semibold))
                .symbolRenderingMode(.multicolor)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.word(level)).font(.headline)
                HStack(spacing: 8) {
                    ForEach(signals, id: \.self) { s in
                        HStack(spacing: 2) {
                            Text(verbatim: s.delta > 0 ? "↑" : "↓")
                            Text(Self.name(s.id))
                        }
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Paper.soft)
            }
            Spacer(minLength: 0)
            if level >= 2 && !resting {
                Button(action: rest) {
                    Text("休息").font(.subheadline.weight(.bold))
                }
                .buttonStyle(LeatherButtonStyle())
            }
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }

    static func icon(_ level: Int) -> String {
        switch level {
        case 1: "cloud.fog.fill"
        case 2: "cloud.drizzle.fill"
        default: "thermometer.medium"
        }
    }
    static func word(_ level: Int) -> LocalizedStringKey {
        switch level {
        case 1: "起雾"
        case 2: "小雨"
        default: "裹毯子"
        }
    }
    static func name(_ id: String) -> LocalizedStringKey {
        switch id {
        case "hr": "心率"
        case "hrv": "HRV"
        default: "呼吸"
        }
    }
}

/// Resting (§5.1): which kind, how many days of the most, and the way back.
struct RestBanner: View {
    let why: String
    let days: Int
    let maxDays: Int
    let back: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: why == "sick" ? "🤒" : "🧳").font(.title2)
            VStack(alignment: .leading, spacing: 3) {
                Text(why == "sick" ? "养病中" : "出门中").font(.headline)
                Text("第 \(days) 天 / \(maxDays)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
            }
            Spacer(minLength: 0)
            Button(action: back) { Text("回来").font(.subheadline.weight(.bold)) }
                .buttonStyle(LeatherButtonStyle())
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}
