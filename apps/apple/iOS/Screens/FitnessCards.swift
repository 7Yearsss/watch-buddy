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
            ForEach(parts, id: \.key) { p in row(p) }
        }
        .paperCard(padding: 12)
        .accessibilityElement(children: .combine)
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(Motion.slow) { shown = true } }
        }
    }

    private func row(_ p: Part) -> some View {
        HStack(spacing: 8) {
            Image(systemName: Self.icon(p.key)).font(.caption.weight(.semibold)).foregroundStyle(Paper.soft).frame(width: 18)
            Text(Self.name(p.key)).font(.caption.weight(.semibold)).frame(width: 64, alignment: .leading)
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var allMet: Bool { rings.allSatisfy { $0.done >= $0.target } }

    var body: some View {
        VStack(spacing: 10) {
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
        default: Tag(text: "平稳", color: Palette.good)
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
    struct Item: Hashable { let date: String; let activity: String; let kind: String; let minutes: Double; let avgHr: Double?; let trimp: Double? }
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
