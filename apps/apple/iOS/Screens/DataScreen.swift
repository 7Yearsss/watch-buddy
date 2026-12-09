import Charts
import PulselingKit
import SwiftUI

/// 数据: exactly what leaves the phone, in plain words (docs/design/03, the three promises). The row shown is what
/// HealthKit gives for yesterday after our rules, the same row POST /v1/days sends.
struct DataScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var nights: [SleepChart.Night] = []
    /// Its one look at the week, when it has one.
    @State private var insight: String?
    /// The calendar's day being looked at (nil: the latest, yesterday).
    @State private var pickedDay: String?
    /// In the journal the growth chart is on the pet's page.
    @Environment(\.inJournal) private var inJournal

    /// Days that reached the step guideline (7,000): a little leaf on the calendar (docs/design/39 §2.3).
    private var wreathDays: Set<String> {
        let at = view.fitness?.targets.stepsAt ?? 7000
        return Set(view.calendar.filter { ($0.steps ?? 0) >= at }.map(\.date))
    }

    /// The form line's days, dated for the chart.
    private var formDays: [FormLineCard.Day] {
        guard let form = view.fitness?.form else { return [] }
        var out: [FormLineCard.Day] = []
        for d in form.days {
            guard let date = QualityCalendar.parse(d.date) else { continue }
            out.append(FormLineCard.Day(date: date, value: Double(d.value), low: Double(d.low), high: Double(d.high), kind: d.kind?.rawValue))
        }
        return out
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PageSceneSlot(h: 16, gap: 28)
                if let insight {
                    HStack(alignment: .center, spacing: 12) {
                        PetFigure(look: .init(view.display), size: 44, action: .idle)
                        Text(insight)
                            .font(.system(.subheadline, design: .serif))
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .surface()
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if view.calendar.count >= 1 {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "每天的状态", trailing: String(localized: "\(QualityCalendar.weeks(view.calendar.map { ($0.date, $0.quality) })) 周"))
                        VStack(spacing: 10) {
                            QualityCalendar(days: view.calendar.map { ($0.date, $0.quality) }, tint: Palette.type(view.display.starter.rawValue), selected: $pickedDay, wreaths: wreathDays)
                            ScaleLegend(low: "差", high: "好", tint: Palette.type(view.display.starter.rawValue))
                        }
                        .surface()
                        // The day picked (yesterday unless another is): what was measured, and what it earned.
                        if let d = view.calendar.first(where: { $0.date == pickedDay }) ?? view.calendar.last {
                            DayCard(view: view, day: .init(date: d.date, quality: d.quality, steps: d.steps, sleep: d.sleep, move: d.move, beans: d.beans, gain: d.gain),
                                    latest: d.date == view.calendar.last?.date)
                                .id(d.date)
                                .transition(.opacity)
                        }
                    }
                    .animation(Motion.base, value: pickedDay)
                }
                // Only what there is a last week for: against nothing, "上周 0" and a green arrow said nothing.
                let weeks = view.weeks.filter { $0.lastWeek > 0 }.map { WeekCompare.Row(metric: $0.metric.rawValue, now: $0.thisWeek, before: $0.lastWeek) }
                if !weeks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "这周和上周")
                        WeekStats(rows: weeks)
                        WeekCompare(rows: weeks).surface()
                    }
                }
                let trend = view.calendar.suffix(28).compactMap { d in QualityCalendar.parse(d.date).map { TrendChart.Day(date: $0, steps: d.steps, move: d.move) } }
                if trend.filter({ $0.steps != nil }).count >= 7 {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "最近四周")
                        TrendChart(days: trend, usualSteps: view.usual?.steps, usualMove: view.usual.map { $0.cardioMinutes + $0.strengthMinutes }, workoutAt: view.beanRules.map { Double($0.workoutAt) },
                                   stepsBand: JournalToday.band(view.fitness?.usualRange.steps), moveBand: JournalToday.band(view.fitness?.usualRange.moveMinutes))
                            .surface()
                    }
                }
                if let f = view.fitness {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "状态")
                        FormLineCard(days: formDays, trimp: f.form.unit.rawValue == "trimp", need: f.form.need)
                            .surface()
                    }
                }
                if let f = view.fitness, f.bedtimeSpread != nil || f.sleepMix != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "节律")
                        RhythmCard(bedtimeSpread: f.bedtimeSpread, loadWeek: nil, loadUsual: nil, loadTrend: nil, deep: f.sleepMix?.deep, rem: f.sleepMix?.rem)
                            .surface()
                    }
                }
                if let f = view.fitness, !f.workouts.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "最近两周的训练")
                        WorkoutLog(items: f.workouts.map { .init(date: $0.date, activity: $0.activity, kind: $0.kind.rawValue, minutes: $0.minutes, avgHr: $0.avgHr, trimp: $0.trimp, recovery: $0.recovery) },
                                   tiers: (view.beanRules?.loadTiers ?? []).map { BeanEarn.Tier(at: Double($0.at), beans: $0.beans) })
                            .surface()
                    }
                }
                if let f = view.fitness, !f.vo2.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "心肺适能")
                        Vo2Card(points: f.vo2.compactMap { p in QualityCalendar.parse(p.date).map { Vo2Card.Point(date: $0, value: p.value) } },
                                best: f.vo2Best, step: f.vo2Step, beans: f.vo2Beans)
                            .surface()
                    }
                }
                if !inJournal {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "最近 14 天的成长", trailing: String(localized: "合计 \(view.growth.reduce(0) { $0 + $1.gain })"))
                    GrowthChart(days: view.growth.map { .init(date: $0.date, gain: $0.gain, worn: $0.worn) })
                        .frame(height: 180)
                        .surface()
                }
                }
                if !nights.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "睡眠", trailing: SleepChart.average(nights).map(SleepChart.duration))
                        SleepChart(nights: nights, goodAt: view.beanRules.map { Double($0.goodNightAt) }, band: JournalToday.band(view.fitness?.usualRange.sleepMinutes))
                            .frame(height: 180)
                            .surface()
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .animation(Motion.base, value: nights.isEmpty)
            .animation(Motion.base, value: insight)
        }
        .background(Tone.bg)
        .navigationTitle("数据")
        .task { await loadSleep() }
        .task { insight = await model.insight() }
    }

    /// The last 14 nights straight from HealthKit (the server keeps no per-night history), read side by side. Stays
    /// empty, and the section hidden, when Health is unavailable or none of the nights has any sleep.
    private func loadSleep() async {
        if model.demo {
            nights = Self.demoNights(view.growth.map { (date: $0.date, gain: $0.gain, worn: $0.worn) })
            return
        }
        guard HealthReader.isAvailable else { return }
        let dates = (1...14).reversed().map { AppModel.dayString(Calendar.current.date(byAdding: .day, value: -$0, to: .now)!) }
        let reader = HealthReader()
        let read = await withTaskGroup(of: (String, DailyHealth?).self, returning: [String: DailyHealth].self) { group in
            for date in dates {
                group.addTask {
                    let row = try? await reader.day(date)
                    return (date, row)
                }
            }
            var out: [String: DailyHealth] = [:]
            for await pair in group {
                if let d = pair.1 { out[pair.0] = d }
            }
            return out
        }
        let loaded = dates.map { SleepChart.Night(date: $0, minutes: read[$0]?.sleepMinutes, bedtime: read[$0]?.bedtimeMinutes) }
        if loaded.contains(where: { $0.minutes != nil }) { nights = loaded }
    }

    /// Demo only: fourteen believable nights derived from the demo game's growth days, so screenshots show the chart.
    static func demoNights(_ days: [(date: String, gain: Int, worn: Bool)]) -> [SleepChart.Night] {
        days.suffix(14).enumerated().map { i, d in
            let seed = abs(d.gain * 37 + i * 11)
            return SleepChart.Night(
                date: d.date,
                minutes: d.worn ? 360 + Double(seed % 25) * 6 : nil,
                bedtime: d.worn ? Double(-75 + seed % 100) : nil
            )
        }
    }


    /// The first HealthKit fixture's expected row (Tests/PulselingKitTests/Fixtures/health-days.json).
    static let sample: DailyHealth = {
        var d = DailyHealth(date: "2026-11-24", worn: true)
        d.steps = 9876; d.standHours = 11; d.activeEnergyKcal = 513; d.flightsClimbed = 7
        d.sleepMinutes = 460; d.bedtimeMinutes = -40; d.deepSleepRatio = 0.2; d.nightHrvMs = 50; d.restingHr = 58
        d.highHrZoneMinutes = 10; d.intervalMinutes = 12; d.strengthMinutes = 25; d.highIntensityMinutes = 32; d.cardioMinutes = 30
        d.distanceKm = 7.46
        return d
    }()
}

/// The last 14 nights' sleep in hours, oldest first, against a dashed line at their average. A night without data
/// is a faint stub; touching a bar shows that night's sleep and when it began. The bars spring up on appear.
struct SleepChart: View {
    struct Night: Hashable {
        /// The day the night follows (DailyHealth's date).
        let date: String
        let minutes: Double?
        /// First sleep relative to the midnight that ends `date`.
        let bedtime: Double?
    }

    let nights: [Night]
    /// The sleep a good night needs (the rule that earns its beans); nights that reached it are drawn full.
    var goodAt: Double? = nil
    /// Your usual nights (the middle half of the last 28, minutes), shaded behind the bars.
    var band: ClosedRange<Double>? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var selected: String?

    /// Mean sleep in minutes over the nights that have any.
    static func average(_ nights: [Night]) -> Double? {
        let slept = nights.compactMap(\.minutes)
        return slept.isEmpty ? nil : slept.reduce(0, +) / Double(slept.count)
    }

    static func duration(_ minutes: Double) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private static func key(_ night: Night) -> String { String(night.date.suffix(2)) }

    /// No data: a faint stub. With the good-night line: good nights full, the rest faded. Without it: the latest full.
    private func barStyle(_ night: Night, latest: String?) -> AnyShapeStyle {
        guard let minutes = night.minutes else { return AnyShapeStyle(Palette.faint.opacity(0.35)) }
        let full = goodAt.map { minutes >= $0 } ?? (night.date == latest)
        return full ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.accent.opacity(0.4).gradient)
    }

    var body: some View {
        let average = Self.average(nights)
        let top = max(10, (nights.compactMap(\.minutes).max() ?? 0) / 60 + 1)
        let latest = nights.last?.date
        Chart {
            if let band {
                // One full-width slice per night, so the band runs edge to edge on the day axis.
                ForEach(nights, id: \.date) { night in
                    RectangleMark(x: .value("日期", Self.key(night)), yStart: .value("平常", band.lowerBound / 60), yEnd: .value("平常", band.upperBound / 60), width: .ratio(1))
                        .foregroundStyle(Palette.faint.opacity(shown ? 0.25 : 0))
                        .annotation(position: .overlay, alignment: .topTrailing, spacing: 2) {
                            if night.date == latest {
                                Text("平常").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).opacity(shown ? 1 : 0)
                            }
                        }
                        .accessibilityHidden(true)
                }
            }
            ForEach(nights, id: \.date) { night in
                BarMark(
                    x: .value("日期", Self.key(night)),
                    y: .value("睡眠", shown ? (night.minutes.map { $0 / 60 } ?? 0.3) : 0)
                )
                .cornerRadius(0)
                .foregroundStyle(barStyle(night, latest: latest))
                .opacity(selected == nil || selected == Self.key(night) ? 1 : 0.4)
                .accessibilityLabel(Text(QualityCalendar.parse(night.date) ?? .now, format: .dateTime.month(.wide).day()))
                .accessibilityValue(Text(verbatim: night.minutes.map(Self.duration) ?? "–"))
                if selected == Self.key(night) {
                    RuleMark(x: .value("日期", Self.key(night)))
                        .foregroundStyle(Palette.muted.opacity(0.3))
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            HStack(spacing: 6) {
                                if let d = QualityCalendar.parse(night.date) {
                                    Text(d, format: .dateTime.month(.defaultDigits).day())
                                        .font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                                }
                                if let minutes = night.minutes {
                                    Text(Self.duration(minutes))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                }
                                if let bedtime = night.bedtime {
                                    Label {
                                        Text(Calendar.current.startOfDay(for: .now).addingTimeInterval(bedtime * 60), format: .dateTime.hour().minute())
                                    } icon: {
                                        PixelIcon(name: "Moon", size: 12)
                                    }
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Tone.muted)
                                }
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.6), notch: 2)
                        }
                }
            }
            if let goodAt {
                RuleMark(y: .value("睡眠", goodAt / 60))
                    .foregroundStyle(Palette.good.opacity(shown ? 0.8 : 0))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("好觉").font(.caption2.weight(.semibold)).foregroundStyle(Palette.good).opacity(shown ? 1 : 0)
                    }
                    .accessibilityHidden(true)
            } else if band == nil, let average {
                RuleMark(y: .value("睡眠", average / 60))
                    .foregroundStyle(Palette.muted.opacity(shown ? 0.5 : 0))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    .annotation(position: .top, alignment: .trailing, spacing: 2) {
                        Text("平均").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).opacity(shown ? 1 : 0)
                    }
                    .accessibilityHidden(true)
            }
        }
        .chartYScale(domain: 0...top)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Palette.muted.opacity(0.15))
                AxisValueLabel { if let n = v.as(Double.self) ?? v.as(Int.self).map(Double.init) { Text(verbatim: "\(Int(n))h") } }.font(.caption2)
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks { _ in AxisValueLabel().font(.caption2) }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear {
            if reduceMotion {
                shown = true
            } else {
                withAnimation(.spring(duration: 0.7, bounce: 0.25)) { shown = true }
            }
        }
    }
}

/// Growth per day as rounded bars that rise in on appear; unworn days are a faint stub, never a gap.
struct GrowthChart: View {
    struct Day: Hashable {
        let date: String
        let gain: Int
        let worn: Bool
    }

    let days: [Day]
    @State private var shown = false
    @State private var selected: String?

    var body: some View {
        let best = days.max { $0.gain < $1.gain }?.date
        let latest = days.last?.date
        Chart(days, id: \.date) { day in
            // The latest day stands out, the best day wears a star, a day without the watch is a flat ghost bar.
            BarMark(
                x: .value("日期", String(day.date.suffix(2))),
                y: .value("成长", shown ? max(day.gain, day.worn ? 0 : 1) : 0),
                // a few days don't become a few slabs: a bar keeps a bar's width
                width: days.count < 8 ? .fixed(22) : .automatic
            )
            .cornerRadius(0)
            .foregroundStyle(
                !day.worn ? AnyShapeStyle(Palette.faint.opacity(0.35))
                : day.date == latest ? AnyShapeStyle(Palette.accent.gradient)
                : AnyShapeStyle(Palette.good.opacity(0.55).gradient)
            )
            .opacity(selected == nil || selected == String(day.date.suffix(2)) ? 1 : 0.4)
            .annotation(position: .top, spacing: 4) {
                if !day.worn {
                    PixelGlyph(kind: .question, color: Palette.faint, size: 10)
                        .accessibilityHidden(true)
                } else if day.date == best, selected == nil {
                    PixelGlyph(kind: .star, color: ItemLook.gold, size: 12).opacity(shown ? 1 : 0)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(Text(QualityCalendar.parse(day.date) ?? .now, format: .dateTime.month(.wide).day()))
            .accessibilityValue(day.worn ? Text(verbatim: "+\(day.gain)") : Text("没戴手表"))
            if selected == String(day.date.suffix(2)) {
                RuleMark(x: .value("日期", String(day.date.suffix(2))))
                    .foregroundStyle(Palette.muted.opacity(0.3))
                    .annotation(position: .top) {
                        Text("+\(day.gain)").font(.caption.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.6), notch: 2)
                    }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                AxisGridLine().foregroundStyle(Palette.muted.opacity(0.15))
                AxisValueLabel { if let n = v.as(Double.self) ?? v.as(Int.self).map(Double.init) { Text(verbatim: "\(Int(n))") } }.font(.caption2)
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks { _ in AxisValueLabel().font(.caption2) }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear { withAnimation(.smooth(duration: 0.9)) { shown = true } }
    }
}

/// The calendar's days averaged per week (Monday first), a bar per week, oldest first: the worn days' score against
/// a dashed line at 50, an ordinary day. A week without the watch is a faint stub. The bars spring up on appear.
struct WeeklyQuality: View {
    struct Week: Hashable {
        let label: String
        let start: Date
        let average: Int?
        let worn: Int
        let days: Int
    }

    let days: [(date: String, quality: Int)]
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var selected: String?

    /// Up to the last twelve weeks, Monday-first like the calendar; the latest may be partial.
    static func weeks(_ days: [(date: String, quality: Int)]) -> [Week] {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        var order: [Date] = []
        var groups: [Date: [Int]] = [:]
        for day in days {
            guard let d = QualityCalendar.parse(day.date), let start = cal.dateInterval(of: .weekOfYear, for: d)?.start else { continue }
            if groups[start] == nil { order.append(start) }
            groups[start, default: []].append(day.quality)
        }
        return order.suffix(12).map { start in
            let all = groups[start] ?? []
            let worn = all.filter { $0 >= 0 }
            let c = cal.dateComponents([.month, .day], from: start)
            let average = worn.isEmpty ? nil : Int((Double(worn.reduce(0, +)) / Double(worn.count)).rounded())
            return Week(label: "\(c.month ?? 0)/\(c.day ?? 0)", start: start, average: average, worn: worn.count, days: all.count)
        }
    }

    /// The week's average, or how many of its days had the watch on when none did.
    static func score(_ week: Week) -> String {
        if let average = week.average { return String(average) }
        return "\(week.worn)/\(week.days)"
    }

    var body: some View {
        let weeks = Self.weeks(days)
        let latest = weeks.last?.label
        // Every other week labelled, counting back from the latest so it always has one.
        let labelled = weeks.indices.filter { (weeks.count - 1 - $0) % 2 == 0 }.map { weeks[$0].label }
        Chart {
            ForEach(weeks, id: \.label) { week in
                BarMark(
                    x: .value("日期", week.label),
                    y: .value("状态", shown ? (week.average ?? 2) : 0)
                )
                .cornerRadius(0)
                .foregroundStyle(
                    week.average == nil ? AnyShapeStyle(Palette.faint.opacity(0.35))
                    : week.label == latest ? AnyShapeStyle(tint.gradient)
                    : AnyShapeStyle(tint.opacity(0.45).gradient)
                )
                .opacity(selected == nil || selected == week.label ? 1 : 0.4)
                .annotation(position: .top, spacing: 4) {
                    if week.average == nil {
                        PixelGlyph(kind: .question, color: Palette.faint, size: 10)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(Text(week.start, format: .dateTime.month(.wide).day()))
                .accessibilityValue(Text(Self.score(week)))
                if selected == week.label {
                    RuleMark(x: .value("日期", week.label))
                        .foregroundStyle(Palette.muted.opacity(0.3))
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            HStack(spacing: 6) {
                                Text(week.start, format: .dateTime.month(.defaultDigits).day())
                                    .font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                                Text(Self.score(week))
                                    .font(.caption.weight(.bold).monospacedDigit())
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.6), notch: 2)
                        }
                }
            }
            RuleMark(y: .value("状态", 50))
                .foregroundStyle(Palette.muted.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .annotation(position: .top, alignment: .trailing, spacing: 2) {
                    Text("平常").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                }
                .accessibilityHidden(true)
        }
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { _ in
                AxisGridLine().foregroundStyle(Palette.muted.opacity(0.15))
                AxisValueLabel().font(.caption2)
            }
        }
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks(values: labelled) { _ in AxisValueLabel().font(.caption2) }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear {
            if reduceMotion {
                shown = true
            } else {
                withAnimation(.spring(duration: 0.7, bounce: 0.25)) { shown = true }
            }
        }
    }
}

/// Up to eight weeks as a calendar, a row per week, Monday first: the deeper the colour, the better the day went against
/// its own usual; a day without the watch is an outline; today's square has a ring. The squares fill in column by
/// column when the page opens.
struct QualityCalendar: View {
    let days: [(date: String, quality: Int)]
    let tint: Color
    /// The day looked at (nil: the latest); a tap picks another.
    @Binding var selected: String?
    /// Days with a leaf in the corner (7,000 steps).
    var wreaths: Set<String> = []
    @State private var shown = false

    private struct Cell: Identifiable { let id: Int; let quality: Int?; let last: Bool; var date: String? = nil }
    /// The day tapped: its date and score pop up over it.
    @State private var picked: Int?

    /// Weeks of seven (Monday first), the last holding the latest day: as many weeks as there are days (at least two,
    /// at most eight), so a new player doesn't look at a wall of empty squares.
    static func weeks(_ days: [(date: String, quality: Int)]) -> Int {
        guard let lastDay = days.last?.date, let d = parse(lastDay) else { return 4 }
        let weekday = (Calendar(identifier: .gregorian).component(.weekday, from: d) + 5) % 7
        let span = days.count + (6 - weekday)
        return min(8, max(2, Int((Double(span) / 7).rounded(.up))))
    }

    private var columns: [[Cell]] {
        guard let lastDay = days.last?.date, let d = Self.parse(lastDay) else { return [] }
        let weekday = (Calendar(identifier: .gregorian).component(.weekday, from: d) + 5) % 7 // Monday = 0
        let total = Self.weeks(days) * 7
        let after = 6 - weekday // the rest of the latest day's week
        let shown = Array(days.suffix(total - after))
        let before = total - after - shown.count // empty squares ahead of the first day
        var cells: [Cell] = (0..<max(0, before)).map { Cell(id: -1000 - $0, quality: nil, last: false) }
        for (i, day) in shown.enumerated() { cells.append(Cell(id: i, quality: day.quality, last: i == shown.count - 1, date: day.date)) }
        while cells.count < total { cells.append(Cell(id: -2000 - cells.count, quality: nil, last: false)) }
        return stride(from: 0, to: total, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    var body: some View {
        let rows = columns
        // Read like a calendar: a row per week (the latest at the bottom), Monday to Sunday across, the weekday
        // initials on top. Only the weeks there are days for, so a new player sees a short calendar, not a wall.
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    Text(Self.weekdays[i]).font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                        .frame(maxWidth: 34)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { r, week in
                HStack(spacing: 5) {
                    ForEach(week) { cell in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(fill(cell))
                            .overlay {
                                if cell.quality == -1 { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.faint, lineWidth: 1) }
                                if cell.date != nil, cell.date == (selected ?? days.last?.date) { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.ink, lineWidth: 2.5) }
                            }
                            .overlay(alignment: .topTrailing) {
                                if let d = cell.date, wreaths.contains(d) {
                                    Image(systemName: "leaf.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(Paper.walk)
                                        .padding(1).background(Circle().fill(.white.opacity(0.85)))
                                        .offset(x: 3, y: -3)
                                        .accessibilityHidden(true)
                                }
                            }
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: 34)
                            .scaleEffect(picked == cell.id ? 1.2 : 1)
                            .animation(.spring(duration: 0.25, bounce: 0.4), value: picked)
                            .contentShape(.rect)
                            .onTapGesture {
                                guard cell.quality != nil, let date = cell.date else { return }
                                picked = cell.id
                                selected = date
                            }
                            .scaleEffect(shown ? 1 : 0.4)
                            .opacity(shown ? 1 : 0)
                            .animation(.spring(duration: 0.4, bounce: 0.3).delay(Double(r) * 0.04), value: shown)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { shown = true }
        .sensoryFeedback(.selection, trigger: picked) { _, new in new != nil }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(days.filter { $0.quality >= 0 }.count)/\(days.count)"))
    }

    private func fill(_ cell: Cell) -> Color {
        guard let q = cell.quality else { return Palette.faint.opacity(0.18) }
        guard q >= 0 else { return .clear }
        // Most days land in the middle: stretch that band so a good day and an ordinary one look different.
        let t = min(1, max(0, (Double(q) - 15) / 55))
        return tint.opacity(0.2 + 0.8 * t)
    }

    /// Monday-first very short weekday names, in the user's language.
    static let weekdays: [String] = {
        let s = Calendar.current.veryShortStandaloneWeekdaySymbols
        return Array(s[1...] + s[..<1])
    }()

    /// yyyy-MM-dd for a date (the server's day keys).
    static func key(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func parse(_ s: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}

/// This week against last, one row per measure: an icon, two bars (this week bold, last week faint) and the change as
/// an arrow. Up is green except nothing here goes the wrong way when it rises.
/// The week at a glance: up to four numbers, this week's big, last week's under it, and the change.
struct WeekStats: View {
    let rows: [WeekCompare.Row]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(rows.prefix(4), id: \.self) { r in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        PixelIcon(name: WeekCompare.icon(r.metric), size: 20)
                        WeekCompare.name(r.metric).font(.caption.weight(.bold))
                        Spacer(minLength: 0)
                        change(r)
                    }
                    Text(verbatim: WeekCompare.value(r.metric, r.now))
                        .font(PixelFont.font(22).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 4) {
                        Text("上周")
                        Text(verbatim: WeekCompare.value(r.metric, r.before)).monospacedDigit()
                    }
                    .font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface()
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func change(_ r: WeekCompare.Row) -> some View {
        if r.before > 0 {
            let p = Int(((r.now - r.before) / r.before * 100).rounded())
            HStack(spacing: 2) {
                PixelGlyph(kind: p > 0 ? .up : p < 0 ? .down : .level, color: p > 0 ? Paper.good : p < 0 ? Paper.fire : Paper.soft, size: 9)
                Text(verbatim: "\(abs(p))%").font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(p > 0 ? Paper.good : p < 0 ? Paper.fire : Paper.soft)
            }
        }
    }
}

struct WeekCompare: View {
    struct Row: Hashable {
        let metric: String
        let now: Double
        let before: Double
    }

    let rows: [Row]
    @State private var shown = false

    static func icon(_ m: String) -> String {
        ["steps": "Boot", "sleep": "Moon", "workouts": "Workout", "stand": "Helmet"][m] ?? "OrbLight"
    }

    /// The measure in words, for VoiceOver (on screen it's only the icon).
    static func name(_ m: String) -> Text {
        switch m {
        case "steps": Text("步数")
        case "sleep": Text("睡眠")
        case "workouts": Text("运动")
        case "stand": Text("站立")
        default: Text(verbatim: m)
        }
    }

    static func value(_ m: String, _ v: Double) -> String {
        switch m {
        case "sleep": String(format: "%d:%02d", Int(v) / 60, Int(v) % 60)
        case "steps": Int(v).formatted()
        default: "\(Int(v))"
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            // Which bar is which: the bold one is this week, the faint one last week.
            HStack(spacing: 14) {
                Spacer()
                legend(strong: true, Text("这周"))
                legend(strong: false, Text("上周"))
            }
            ForEach(rows, id: \.self) { r in
                let top = max(r.now, r.before, 1)
                HStack(spacing: 12) {
                    VStack(spacing: 2) {
                        PixelIcon(name: Self.icon(r.metric), size: 24)
                        Self.name(r.metric).font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                    }
                    .frame(width: 36)
                    VStack(alignment: .leading, spacing: 4) {
                        bar(r.now / top, strong: true)
                        bar(r.before / top, strong: false)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Self.value(r.metric, r.now)).font(.subheadline.weight(.bold).monospacedDigit())
                        Text(Self.value(r.metric, r.before)).font(.caption.monospacedDigit()).foregroundStyle(Tone.muted)
                    }
                    .frame(width: 64, alignment: .trailing)
                    PixelGlyph(kind: r.now > r.before ? .up : r.now < r.before ? .down : .level,
                               color: r.now > r.before ? Paper.good : r.now < r.before ? Paper.fire : Paper.soft, size: 12)
                        .frame(width: 18)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.name(r.metric))
                .accessibilityValue(Text("这周 \(Self.value(r.metric, r.now))，上周 \(Self.value(r.metric, r.before))"))
            }
        }
        .onAppear { withAnimation(.smooth(duration: 0.8).delay(0.1)) { shown = true } }
    }

    private func legend(strong: Bool, _ label: Text) -> some View {
        HStack(spacing: 5) {
            Rectangle().fill(strong ? Paper.good : Paper.well)
                .frame(width: 16, height: strong ? 8 : 5)
            label.font(.caption.weight(.semibold)).foregroundStyle(Tone.muted)
        }
        .accessibilityHidden(true)
    }

    private func bar(_ p: Double, strong: Bool) -> some View {
        PixelBar(value: shown ? p : 0, color: strong ? Paper.good : Paper.well, segments: 20, height: strong ? 9 : 6)
    }
}

/// What the calendar's shades mean, as a ramp: the lightest square is a rough day, the darkest a good one.
struct ScaleLegend: View {
    let low: LocalizedStringKey
    let high: LocalizedStringKey
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Spacer()
            Text(low).font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
            ForEach(0..<5, id: \.self) { i in
                Rectangle()
                    .fill(tint.opacity(0.2 + 0.8 * Double(i) / 4))
                    .frame(width: 14, height: 14)
            }
            Text(high).font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
        }
        .accessibilityHidden(true)
    }
}

/// One day off the calendar (yesterday unless another is picked): what the watch measured against your usual, then
/// what it earned in the game, so the numbers are seen to do something.
struct DayCard: View {
    let view: PetView
    struct Day { let date: String; let quality: Int; let steps: Int?; let sleep: Int?; let move: Int?; let beans: Int?; let gain: Int? }
    let day: Day
    /// The latest settled day: its visitors and last night's fish belong to it too.
    let latest: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(latest ? "昨天" : "那天").font(.subheadline.weight(.bold))
                if let d = QualityCalendar.parse(day.date) {
                    Text(d, format: .dateTime.month().day().weekday(.abbreviated)).font(.caption.weight(.semibold)).foregroundStyle(Tone.muted)
                }
                Spacer()
            }
            if day.quality < 0 {
                Text("没戴表").font(.subheadline).foregroundStyle(Tone.muted)
            } else {
                HStack(spacing: 8) {
                    measure("shoeprints.fill", "步数", day.steps.map { "\($0)" }, usual: view.usual?.steps, value: day.steps.map(Double.init))
                    measure("moon.fill", "睡眠", day.sleep.map(Self.hm), usual: view.usual?.sleepMinutes, value: day.sleep.map(Double.init))
                    measure("figure.run", "运动", day.move.map { String(localized: "\($0) 分") }, usual: view.usual.map { $0.cardioMinutes + $0.strengthMinutes }, value: day.move.map(Double.init))
                }
                Divider().overlay(Palette.faint.opacity(0.5))
                HStack(spacing: 14) {
                    Text("换来").font(.caption.weight(.bold)).foregroundStyle(Tone.muted)
                    reward("+\(day.beans ?? 0)") { BeanIcon(size: 16) }
                    reward("+\(day.gain ?? 0)") { Image(systemName: "arrow.up.circle.fill").foregroundStyle(Palette.type(view.display.starter.rawValue)) }
                    if latest, let n = view.world?.visits?.count, n > 0 {
                        reward("\(n)") { Image(systemName: "pawprint.fill").foregroundStyle(Tone.muted) }
                    }
                    if latest, let rod = view.world?.rod, rod.reeled, let fish = rod.fish, let ui = Fish.image(fish) {
                        reward("") { Image(uiImage: ui).interpolation(.none).resizable().frame(width: 18, height: 18) }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .surface()
    }

    private struct Trend { let icon: String; let color: Color; let name: LocalizedStringKey }

    /// Above, below or about your usual (within 10%); nil when there's nothing to compare.
    private static func trend(_ value: Double?, _ usual: Double?) -> Trend? {
        guard let value, let usual, usual > 0 else { return nil }
        let r = value / usual
        if r >= 1.1 { return Trend(icon: "arrow.up", color: Palette.good, name: "比平时多") }
        if r <= 0.9 { return Trend(icon: "arrow.down", color: Palette.bad, name: "比平时少") }
        return Trend(icon: "equal", color: Palette.muted, name: "和平时差不多")
    }

    /// A measure: its icon and name, the number, and how it sat against your usual.
    private func measure(_ icon: String, _ name: LocalizedStringKey, _ text: String?, usual: Double?, value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label { Text(name) } icon: { Image(systemName: icon) }
                .font(.caption.weight(.semibold)).foregroundStyle(Tone.muted)
            HStack(spacing: 4) {
                Text(verbatim: text ?? "—").font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                if let trend = Self.trend(value, usual) {
                    Image(systemName: trend.icon)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(trend.color)
                        .accessibilityLabel(Text(trend.name))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func reward<I: View>(_ value: String, @ViewBuilder icon: () -> I) -> some View {
        HStack(spacing: 4) {
            icon()
            if !value.isEmpty { Text(verbatim: value).font(.subheadline.monospacedDigit().weight(.bold)) }
        }
        .accessibilityElement(children: .combine)
    }

    static func hm(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }
}

/// The last four weeks, a bar a day, of steps or workout minutes, against your usual day (a dashed line): enough
/// to see a habit forming or slipping, which one week can't show.
struct TrendChart: View {
    struct Day: Hashable { let date: Date; let steps: Int?; let move: Int? }
    let days: [Day]
    let usualSteps: Double?
    let usualMove: Double?
    /// Workout minutes that earn the day's workout beans: a line on the workout chart.
    var workoutAt: Double? = nil
    /// Your usual range (the middle half of the last 28 days), shaded behind the bars in place of the usual line.
    var stepsBand: ClosedRange<Double>? = nil
    var moveBand: ClosedRange<Double>? = nil

    private enum Metric: Hashable { case steps, move }
    @State private var metric = Metric.steps
    @State private var shown = false
    @State private var selected: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func value(_ d: Day) -> Int? { metric == .steps ? d.steps : d.move }
    private var usual: Double? { metric == .steps ? usualSteps : usualMove }
    private var band: ClosedRange<Double>? { metric == .steps ? stepsBand : moveBand }
    /// The best of the last seven days wears a crown (docs/design/39 §2.3).
    private var crown: Date? {
        days.suffix(7).filter { (value($0) ?? 0) > 0 }.max { (value($0) ?? 0) < (value($1) ?? 0) }?.date
    }
    private func text(_ n: Double) -> String {
        metric == .steps ? n.formatted(.number.precision(.fractionLength(0))) : String(localized: "\(Int(n.rounded())) 分")
    }

    var body: some View {
        let latest = days.last?.date
        let pick = selected.flatMap { s in days.first { Calendar.current.isDate($0.date, inSameDayAs: s) } }
        VStack(alignment: .leading, spacing: 12) {
            Picker(selection: $metric.animation(Motion.base)) {
                Text("步数").tag(Metric.steps)
                Text("运动").tag(Metric.move)
            } label: { EmptyView() }
            .pickerStyle(.segmented)
            Chart {
                if let band, let first = days.first?.date, let last = days.last?.date {
                    RectangleMark(xStart: .value("日期", first, unit: .day), xEnd: .value("日期", Calendar.current.date(byAdding: .day, value: 1, to: last) ?? last, unit: .day),
                                  yStart: .value("平常", band.lowerBound), yEnd: .value("平常", band.upperBound))
                        .foregroundStyle(Palette.faint.opacity(shown ? 0.25 : 0))
                        .annotation(position: .overlay, alignment: .topTrailing, spacing: 2) {
                            Text("平常").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).opacity(shown ? 1 : 0)
                        }
                        .accessibilityHidden(true)
                }
                ForEach(days, id: \.date) { d in
                    let v = value(d)
                    BarMark(x: .value("日期", d.date, unit: .day), y: .value("数值", shown ? Double(v ?? 0) : 0))
                        .cornerRadius(0)
                        .foregroundStyle(
                            v == nil ? AnyShapeStyle(Palette.faint.opacity(0.35))
                            : d.date == latest ? AnyShapeStyle(Palette.accent.gradient)
                            : AnyShapeStyle(Palette.accent.opacity(0.45).gradient)
                        )
                        .opacity(pick == nil || pick == d ? 1 : 0.4)
                        .annotation(position: .top, spacing: 2) {
                            if d.date == crown {
                                Image(systemName: "crown.fill").font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color(red: 0.92, green: 0.68, blue: 0.12))
                                    .opacity(shown ? 1 : 0)
                            }
                        }
                        .accessibilityLabel(Text(d.date, format: .dateTime.month(.wide).day()))
                        .accessibilityValue(Text(verbatim: v.map { text(Double($0)) } ?? "–"))
                }
                if band == nil, let usual, usual > 0 {
                    RuleMark(y: .value("平常", usual))
                        .foregroundStyle(Palette.muted.opacity(shown ? 0.6 : 0))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .annotation(position: .top, alignment: .trailing, spacing: 2) {
                            Text("平常").font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted).opacity(shown ? 1 : 0)
                        }
                        .accessibilityHidden(true)
                }
                if metric == .move, let workoutAt {
                    RuleMark(y: .value("豆子", workoutAt))
                        .foregroundStyle(Palette.good.opacity(shown ? 0.8 : 0))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            BeanIcon(size: 12).opacity(shown ? 1 : 0)
                        }
                        .accessibilityHidden(true)
                }
                if let pick {
                    RuleMark(x: .value("日期", pick.date, unit: .day))
                        .foregroundStyle(Palette.muted.opacity(0.3))
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            HStack(spacing: 6) {
                                Text(pick.date, format: .dateTime.month(.defaultDigits).day())
                                    .font(.caption2.weight(.semibold)).foregroundStyle(Tone.muted)
                                Text(verbatim: value(pick).map { text(Double($0)) } ?? "–")
                                    .font(.caption.weight(.bold).monospacedDigit())
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .pixelBox(fill: Paper.card, border: Paper.soft.opacity(0.6), notch: 2)
                        }
                }
            }
            .chartXSelection(value: $selected)
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear)) { _ in
                    AxisValueLabel(format: .dateTime.month(.defaultDigits).day()).font(.caption2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Palette.muted.opacity(0.15))
                    AxisValueLabel().font(.caption2)
                }
            }
            .frame(height: 170)
            .sensoryFeedback(.selection, trigger: pick)
        }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.spring(duration: 0.7, bounce: 0.25)) { shown = true } }
        }
    }
}

/// Yesterday's row exactly as it's uploaded, for checking the HealthKit read (Settings, 开发).
struct UploadedRow: View {
    @Bindable var model: AppModel
    @State private var day: DailyHealth?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let day {
                    ForEach(rows(day), id: \.label) { row in
                        LedgerRow(label: row.label, icon: row.icon, value: row.value)
                    }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    Text("还没有数据").foregroundStyle(Tone.muted)
                }
            }
            .surface()
            .padding(16)
            .animation(Motion.base, value: day)
        }
        .background(Tone.bg)
        .navigationTitle(day?.date ?? "")
        .task { await load() }
    }

    private func load() async {
        if model.demo {
            day = DataScreen.sample
            return
        }
        guard HealthReader.isAvailable else { return }
        loading = true
        defer { loading = false }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        day = try? await HealthReader().day(AppModel.dayString(yesterday))
    }

    private struct Row { let icon: String; let label: String; let value: String }

    private func rows(_ d: DailyHealth) -> [Row] {
        var out: [Row] = []
        let n = { (x: Double) in x.formatted(.number.precision(.fractionLength(0))) }
        out.append(Row(icon: "applewatch", label: String(localized: "戴了手表"), value: d.worn ? String(localized: "是") : String(localized: "否")))
        if let v = d.steps { out.append(Row(icon: "figure.walk", label: String(localized: "步数"), value: n(v))) }
        if let v = d.standHours { out.append(Row(icon: "figure.stand", label: String(localized: "站立"), value: String(localized: "\(n(v)) 小时"))) }
        if let v = d.activeEnergyKcal { out.append(Row(icon: "flame", label: String(localized: "活动能量"), value: "\(n(v)) kcal")) }
        if let v = d.sleepMinutes {
            out.append(Row(icon: "bed.double", label: String(localized: "睡眠"), value: Duration.seconds(v * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))))
        }
        if let v = d.restingHr { out.append(Row(icon: "heart", label: String(localized: "静息心率"), value: "\(n(v)) bpm")) }
        if let v = d.nightHrvMs { out.append(Row(icon: "waveform.path.ecg", label: String(localized: "夜间 HRV"), value: "\(n(v)) ms")) }
        let workout = (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.intervalMinutes ?? 0)
        out.append(Row(icon: "dumbbell", label: String(localized: "运动"), value: String(localized: "\(n(workout)) 分钟")))
        if let v = d.distanceKm { out.append(Row(icon: "map", label: String(localized: "距离"), value: "\(v.formatted(.number.precision(.fractionLength(1)))) km")) }
        return out
    }
}
