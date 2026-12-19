import Charts
import PulselingKit
import SwiftUI

// The journal's one way of showing a number (docs/design/52 §3): a tile with its name, the number and unit, one word
// against your usual and the last seven days over your usual band; tapped, it zooms into a detail page that is the
// same for every measure (a week, a month or three, the band, the goal line, a finger to read any day). Every measure
// keeps its own colour everywhere.

/// The measures drawn this way.
enum MetricKind: String, CaseIterable, Identifiable, Hashable {
    case steps, move, sleep

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .steps: "步数"
        case .move: "运动"
        case .sleep: "睡眠"
        }
    }

    var icon: String {
        switch self {
        case .steps: "Boot"
        case .move: "Workout"
        case .sleep: "Moon"
        }
    }

    /// Its colour, the same on every page: on the journal's paper, the paper's ink of it.
    func tint(_ inJournal: Bool) -> Color {
        switch self {
        case .steps: inJournal ? Paper.walk : Palette.good
        case .move: inJournal ? Paper.fire : Color(light: 0xD8602E, dark: 0xF08A55)
        case .sleep: inJournal ? Paper.night : Palette.accent
        }
    }

    /// What the goal line is called.
    var goalName: LocalizedStringKey {
        switch self {
        case .steps: "目标"
        case .move: "豆子"
        case .sleep: "好觉"
        }
    }

    /// A value as number–unit pairs: "8,432 步", "35 分钟", "7 小时 32 分".
    func parts(_ v: Double) -> [(number: String, unit: String)] {
        switch self {
        case .steps:
            return [(Int(v.rounded()).formatted(), String(localized: "步"))]
        case .move:
            return [("\(Int(v.rounded()))", String(localized: "分钟"))]
        case .sleep:
            let m = Int(v.rounded())
            return m >= 60 ? [("\(m / 60)", String(localized: "小时")), ("\(m % 60)", String(localized: "分"))] : [("\(m)", String(localized: "分"))]
        }
    }

    /// The value in one short string (chart readouts, the stats row).
    func short(_ v: Double) -> String {
        switch self {
        case .steps: JournalToday.short(v)
        case .move: String(localized: "\(Int(v.rounded())) 分")
        case .sleep: JournalToday.hours(v)
        }
    }

    /// The y axis's labels.
    func axis(_ v: Double) -> String {
        switch self {
        case .steps: v >= 1000 ? "\(Int(v / 1000))k" : "\(Int(v))"
        case .move: "\(Int(v))"
        case .sleep: "\(Int(v / 60))h"
        }
    }
}

/// Where a value sits against your usual (the middle half of your last 28 worn days): one word, the same everywhere.
enum MetricJudge {
    case more, usual, less

    init?(_ v: Double?, band: ClosedRange<Double>?) {
        guard let v, let band else { return nil }
        self = v > band.upperBound ? .more : v < band.lowerBound ? .less : .usual
    }

    var word: LocalizedStringKey {
        switch self {
        case .more: "比平常多"
        case .usual: "平常"
        case .less: "偏少"
        }
    }

    var arrow: String {
        switch self {
        case .more: "arrow.up"
        case .usual: "equal"
        case .less: "arrow.down"
        }
    }
}

/// One measure's days off the calendar (up to 84 settled days, oldest first), its usual band and its goal.
struct MetricSeries: Hashable {
    struct Day: Hashable, Identifiable {
        let date: Date
        let value: Double?
        var id: Date { date }
    }

    let kind: MetricKind
    let days: [Day]
    let band: ClosedRange<Double>?
    let goal: Double?

    /// The latest day that has a value (yesterday, unless the watch was off).
    var latest: Day? { days.last { $0.value != nil } }

    init(kind: MetricKind, days: [Day], band: ClosedRange<Double>?, goal: Double?) {
        self.kind = kind
        self.days = days
        self.band = band
        self.goal = goal
    }

    init(_ kind: MetricKind, view: PetView) {
        let days = view.calendar.compactMap { c -> Day? in
            guard let date = QualityCalendar.parse(c.date) else { return nil }
            let v: Int? = switch kind {
            case .steps: c.steps
            case .move: c.move
            case .sleep: c.sleep
            }
            // an unworn day is a gap, not a zero
            return Day(date: date, value: c.quality < 0 ? nil : v.map(Double.init))
        }
        let f = view.fitness
        switch kind {
        case .steps:
            self.init(kind: kind, days: days, band: JournalToday.band(f?.usualRange.steps), goal: Double(StepGoal.goal(guideline: f?.targets.stepsAt)))
        case .move:
            self.init(kind: kind, days: days, band: JournalToday.band(f?.usualRange.moveMinutes), goal: view.beanRules.map { Double($0.workoutAt) })
        case .sleep:
            self.init(kind: kind, days: days, band: JournalToday.band(f?.usualRange.sleepMinutes), goal: view.beanRules.map { Double($0.goodNightAt) })
        }
    }

    /// The average over days with a value.
    static func mean(_ days: some Collection<Day>) -> Double? {
        let v = days.compactMap(\.value)
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    /// The last four weeks against the eight before, as a fraction (+0.12 is 12% more); nil without enough of either.
    var trend: Double? {
        let recent = days.suffix(28), before = days.dropLast(28).suffix(56)
        guard recent.compactMap(\.value).count >= 14, before.compactMap(\.value).count >= 14,
              let a = Self.mean(recent), let b = Self.mean(before), b > 0 else { return nil }
        return a / b - 1
    }
}

/// The big number: each part's number large in the measure's colour, its unit small beside it.
struct MetricNumber: View {
    let kind: MetricKind
    let value: Double?
    var size: CGFloat = 28
    @Environment(\.inJournal) private var inJournal

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if let value {
                ForEach(Array(kind.parts(value).enumerated()), id: \.offset) { _, p in
                    Text(verbatim: p.number)
                        .font(PixelFont.font(size).monospacedDigit())
                        .foregroundStyle(kind.tint(inJournal))
                        .contentTransition(.numericText(value: value))
                    Text(verbatim: p.unit)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Tone.muted)
                }
            } else {
                Text(verbatim: "–").font(PixelFont.font(size)).foregroundStyle(Tone.muted)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// The one word against your usual, with its arrow.
struct JudgeTag: View {
    let judge: MetricJudge

    var body: some View {
        Label { Text(judge.word) } icon: { Image(systemName: judge.arrow) }
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Tone.muted)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(Tone.chip))
    }
}

/// The tiles' and the detail's bars, one look for both: the usual band shaded behind, the goal a dashed line, the
/// latest day (or the picked one) full, the rest lighter, a day without data a faint stub. The bars rise on appear.
struct MetricBars: View {
    let kind: MetricKind
    let bars: [MetricSeries.Day]
    let band: ClosedRange<Double>?
    let goal: Double?
    /// Days, or weeks (three months are drawn a bar a week).
    var unit: Calendar.Component = .day
    /// Small: no axes, no labels (the tile's).
    var compact = false
    var selected: Binding<Date?>? = nil
    @Environment(\.inJournal) private var inJournal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var top: Double {
        let most = max(bars.compactMap(\.value).max() ?? 0, goal ?? 0, band?.upperBound ?? 0)
        return max(most * 1.12, kind == .sleep ? 60 : 1)
    }

    private func picked(_ d: MetricSeries.Day) -> Bool {
        guard let s = selected?.wrappedValue else { return false }
        return Calendar.current.isDate(d.date, equalTo: s, toGranularity: unit)
    }

    var body: some View {
        let tint = kind.tint(inJournal)
        let latest = bars.last { $0.value != nil }?.date
        let anyPicked = bars.contains(where: picked)
        Chart {
            if let band, let first = bars.first?.date, let last = bars.last?.date {
                RectangleMark(xStart: .value("日期", first, unit: unit),
                              xEnd: .value("日期", Calendar.current.date(byAdding: unit, value: 1, to: last) ?? last, unit: unit),
                              yStart: .value("平常", band.lowerBound), yEnd: .value("平常", band.upperBound))
                    .foregroundStyle(Tone.muted.opacity(shown ? 0.13 : 0))
                    .annotation(position: .overlay, alignment: .topLeading, spacing: 2) {
                        if !compact { Text("平常").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).opacity(shown ? 1 : 0) }
                    }
                    .accessibilityHidden(true)
            }
            ForEach(bars) { d in
                BarMark(x: .value("日期", d.date, unit: unit), y: .value("数值", shown ? (d.value ?? top * 0.03) : 0))
                    .cornerRadius(0)
                    .foregroundStyle(
                        d.value == nil ? AnyShapeStyle(Tone.muted.opacity(0.18))
                        : (anyPicked ? picked(d) : d.date == latest) ? AnyShapeStyle(tint)
                        : AnyShapeStyle(tint.opacity(0.42))
                    )
                    .accessibilityLabel(Text(d.date, format: .dateTime.month(.wide).day()))
                    .accessibilityValue(Text(verbatim: d.value.map(kind.short) ?? "–"))
            }
            if let goal {
                RuleMark(y: .value("目标", goal))
                    .foregroundStyle(tint.opacity(shown ? 0.7 : 0))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        if !compact { Text(kind.goalName).font(.caption2.weight(.semibold)).foregroundStyle(tint).opacity(shown ? 1 : 0) }
                    }
                    .accessibilityHidden(true)
            }
            if let d = bars.first(where: picked) {
                RuleMark(x: .value("日期", d.date, unit: unit))
                    .foregroundStyle(Tone.muted.opacity(0.25))
                    .accessibilityHidden(true)
            }
        }
        .chartYScale(domain: 0...top)
        .modifier(Axes(kind: kind, unit: unit, few: bars.count <= 7, compact: compact))
        .modifier(Selecting(selected: selected))
        .onAppear {
            guard !shown else { return }
            if reduceMotion { shown = true } else { withAnimation(.spring(duration: 0.6, bounce: 0.2)) { shown = true } }
        }
    }

    /// No axes on a tile; on a page, the days of a week by name, longer spans by date, the values on the right.
    private struct Axes: ViewModifier {
        let kind: MetricKind
        let unit: Calendar.Component
        let few: Bool
        let compact: Bool

        func body(content: Content) -> some View {
            if compact {
                content.chartXAxis(.hidden).chartYAxis(.hidden)
            } else if unit == .day, few {
                content
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true).font(.caption2)
                        }
                    }
                    .chartYAxis { values }
            } else {
                content
                    .chartXAxis {
                        AxisMarks(values: .stride(by: unit == .day ? .weekOfYear : .month)) { _ in
                            AxisValueLabel(format: .dateTime.month(.defaultDigits).day()).font(.caption2)
                        }
                    }
                    .chartYAxis { values }
            }
        }

        private var values: some AxisContent {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Tone.muted.opacity(0.15))
                AxisValueLabel { if let n = v.as(Double.self) { Text(verbatim: kind.axis(n)) } }.font(.caption2)
            }
        }
    }

    /// A finger on the chart picks a day (only where there is one to pick).
    private struct Selecting: ViewModifier {
        let selected: Binding<Date?>?
        func body(content: Content) -> some View {
            if let selected { content.chartXSelection(value: selected) } else { content }
        }
    }
}

/// One measure as a tile: the name, the latest number, one word against your usual, the week as small bars.
/// Tapping it opens the measure's page (the caller wraps it in the link).
struct MetricTile: View {
    let series: MetricSeries

    var body: some View {
        let latest = series.latest
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    PixelIcon(name: series.kind.icon, size: 16)
                    Text(series.kind.name).font(.subheadline.weight(.bold)).foregroundStyle(Tone.ink)
                    if let latest {
                        Text(latest.date, format: .dateTime.month(.defaultDigits).day())
                            .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(Tone.muted)
                    }
                }
                MetricNumber(kind: series.kind, value: latest?.value, size: 26)
                if let judge = MetricJudge(latest?.value, band: series.band) {
                    JudgeTag(judge: judge)
                }
            }
            Spacer(minLength: 8)
            MetricBars(kind: series.kind, bars: Array(series.days.suffix(7)), band: series.band, goal: series.goal, compact: true)
                .frame(width: 96, height: 52)
                .accessibilityHidden(true)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Tone.muted.opacity(0.6))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("查看详情"))
    }
}

/// One measure's page: a week, a month or three months as bars (three months a bar a week) over your usual band,
/// with the goal line; the number on top is the span's daily average, or, while a finger is on the chart, that day.
/// Under it: the average, the best day, the days that reached the goal, and the last four weeks against the eight
/// before.
struct MetricDetail: View {
    let series: MetricSeries
    /// For the Plus line: free shows the week, Plus the month, three months and the trend (docs/design/06, "全部历史和
    /// 趋势"). Without a model (previews) everything is open.
    var model: AppModel? = nil

    enum Span: Int, CaseIterable, Identifiable {
        case week = 7, month = 28, quarter = 84
        var id: Int { rawValue }
        var name: LocalizedStringKey {
            switch self {
            case .week: "周"
            case .month: "月"
            case .quarter: "3 个月"
            }
        }
    }

    @State private var span = Span.week
    @State private var selected: Date?
    @State private var plusShown = false
    @Environment(\.inJournal) private var inJournal
    @Environment(\.colorScheme) private var colorScheme

    private var open: Bool { model.map { $0.account?.plus == true || $0.demo } ?? true }
    /// A span beyond the week, without Plus: drawn blurred under a Plus button.
    private var locked: Bool { !open && span != .week }

    private var days: [MetricSeries.Day] { Array(series.days.suffix(span.rawValue)) }
    private var unit: Calendar.Component { span == .quarter ? .weekOfYear : .day }

    /// Three months as weekly averages (weeks start on Monday); otherwise the days themselves.
    private var bars: [MetricSeries.Day] {
        guard span == .quarter else { return days }
        var cal = Calendar.current
        cal.firstWeekday = 2
        let weeks = Dictionary(grouping: days) { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        return weeks.keys.sorted().map { MetricSeries.Day(date: $0, value: MetricSeries.mean(weeks[$0] ?? [])) }
    }

    private var picked: MetricSeries.Day? {
        guard let s = selected else { return nil }
        return bars.first { Calendar.current.isDate($0.date, equalTo: s, toGranularity: unit) }
    }

    var body: some View {
        let kind = series.kind
        let mean = MetricSeries.mean(days)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker(selection: $span.animation(Motion.base)) {
                    ForEach(Span.allCases) { Text($0.name).tag($0) }
                } label: { EmptyView() }
                .pickerStyle(.segmented)
                .onChange(of: span) { _, _ in selected = nil }

                VStack(alignment: .leading, spacing: 12) {
                    // the average, or the day under the finger: the same place, so the eye stays on it
                    VStack(alignment: .leading, spacing: 2) {
                        Group {
                            if picked != nil { Text(span == .quarter ? LocalizedStringKey("周均") : "当天") } else { Text("日均") }
                        }
                        .font(.caption.weight(.bold)).foregroundStyle(Tone.muted)
                        MetricNumber(kind: kind, value: locked ? nil : picked == nil ? mean : picked?.value, size: 34)
                        Group {
                            if let p = picked {
                                Text(p.date, format: .dateTime.year().month(.defaultDigits).day())
                            } else if let a = days.first?.date, let b = days.last?.date {
                                Text("\(a.formatted(.dateTime.month(.defaultDigits).day())) – \(b.formatted(.dateTime.month(.defaultDigits).day()))")
                            }
                        }
                        .font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Tone.muted)
                    }
                    .animation(Motion.fast, value: picked)
                    MetricBars(kind: kind, bars: bars, band: series.band, goal: series.goal, unit: unit, selected: $selected)
                        .frame(height: 220)
                        .sensoryFeedback(.selection, trigger: picked)
                        .blur(radius: locked ? 10 : 0)
                        .allowsHitTesting(!locked)
                        .overlay {
                            if locked {
                                Button { plusShown = true } label: {
                                    Label("Plus", systemImage: "lock.fill")
                                        .font(.subheadline.weight(.bold))
                                        .padding(.horizontal, 16).padding(.vertical, 10)
                                        .background(Capsule().fill(series.kind.tint(inJournal)))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(PressScale())
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                            }
                        }
                }
                .surface()

                stats(mean: mean)
                    .blur(radius: locked ? 6 : 0)
                    .accessibilityHidden(locked)
                    .surface()

                if let band = series.band {
                    HStack {
                        Text("平常").font(.subheadline.weight(.bold)).foregroundStyle(Tone.ink)
                        Spacer()
                        Text(verbatim: "\(kind.short(band.lowerBound)) – \(kind.short(band.upperBound))")
                            .font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Tone.muted)
                    }
                    .surface()
                }

                HStack(spacing: 6) {
                    Image(systemName: "heart.fill").foregroundStyle(Palette.bad)
                    Text("来源 Apple 健康")
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Tone.muted)
                .frame(maxWidth: .infinity)
            }
            .padding(16)
            .animation(Motion.base, value: span)
        }
        // the journal's page is paper, in its light inks whatever the phone's mode
        .background(inJournal ? Paper.sheet : Palette.bg)
        .foregroundStyle(Tone.ink)
        .environment(\.colorScheme, inJournal ? .light : colorScheme)
        .sheet(isPresented: $plusShown) { if let model { PlusSheet(model: model) } }
        .navigationTitle(Text(kind.name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if inJournal {
                ToolbarItem(placement: .principal) {
                    Text(kind.name).font(PixelFont.font(24)).foregroundStyle(Paper.ink).accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    /// Average · best · days at the goal · the trend, as four cells.
    private func stats(mean: Double?) -> some View {
        let kind = series.kind
        let values = days.compactMap(\.value)
        let best = values.max()
        let met = series.goal.map { g in values.filter { $0 >= g }.count }
        return HStack(alignment: .top, spacing: 0) {
            cell("平均", mean.map(kind.short) ?? "–")
            cell("最好", best.map(kind.short) ?? "–")
            if let met {
                cell(kind.goalName, String(localized: "\(met)/\(values.count) 天"))
            }
            if open, let t = series.trend {
                cell("近 4 周", "\(t >= 0 ? "↑" : "↓") \(Int((abs(t) * 100).rounded()))%")
            }
        }
    }

    private func cell(_ name: LocalizedStringKey, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value)
                .font(PixelFont.font(16).monospacedDigit())
                .foregroundStyle(Tone.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(name).font(.caption2.weight(.bold)).foregroundStyle(Tone.muted)
        }
        .frame(maxWidth: .infinity)
    }
}
