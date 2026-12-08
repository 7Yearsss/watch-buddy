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
        default: "moon.fill"
        }
    }
    static func name(_ key: String) -> LocalizedStringKey {
        switch key {
        case "hrv": "心率变异"
        case "rhr": "静息心率"
        default: "睡眠"
        }
    }
    static func text(_ key: String, _ v: Double) -> String {
        switch key {
        case "hrv": "\(Int(v.rounded())) ms"
        case "rhr": "\(Int(v.rounded()))"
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

/// The Data page's rhythm: how regular bedtimes were this week, and this week's load against the four before.
struct RhythmCard: View {
    let bedtimeSpread: Int?
    let loadWeek: Int?
    let loadUsual: Int?
    let loadTrend: String?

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
                    Text("运动量").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(verbatim: "\(week)").font(.headline.monospacedDigit())
                    Text("平常").font(.caption).foregroundStyle(Tone.muted)
                    Text(verbatim: "\(usual)").font(.caption.monospacedDigit()).foregroundStyle(Tone.muted)
                    tag(Self.load(trend))
                }
                .accessibilityElement(children: .combine)
            }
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
