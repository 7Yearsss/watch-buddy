import Charts
import PulselingKit
import SwiftUI

/// 数据: exactly what leaves the phone, in plain words (docs/design/03, the three promises). The row shown is what
/// HealthKit gives for yesterday after our rules, the same row POST /v1/days sends.
struct DataScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var day: DailyHealth?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if view.calendar.count >= 7 {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "\(QualityCalendar.weeks(view.calendar.map { ($0.date, $0.quality) })) 周")
                        QualityCalendar(days: view.calendar.map { ($0.date, $0.quality) }, tint: Palette.type(view.display.starter.rawValue))
                            .surface()
                    }
                }
                let weeks = view.weeks.filter { $0.thisWeek > 0 || $0.lastWeek > 0 }.map { WeekCompare.Row(metric: $0.metric.rawValue, now: $0.thisWeek, before: $0.lastWeek) }
                if !weeks.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "这周 · 上周")
                        WeekCompare(rows: weeks).surface()
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "最近 14 天的成长", trailing: String(localized: "合计 \(view.growth.reduce(0) { $0 + $1.gain })"))
                    GrowthChart(days: view.growth.map { .init(date: $0.date, gain: $0.gain, worn: $0.worn) })
                        .frame(height: 180)
                        .surface()
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "昨天上传的一行", trailing: day?.date)
                    VStack(alignment: .leading, spacing: 12) {
                    if let day {
                        ForEach(rows(day), id: \.label) { row in
                            LabeledContent {
                                Text(row.value).monospacedDigit()
                            } label: {
                                Label(row.label, systemImage: row.icon)
                            }
                            .font(.subheadline)
                        }
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("还没有数据").foregroundStyle(Palette.muted)
                    }
                    }
                    .surface()
                    .animation(Motion.base, value: day)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(Palette.bg)
        .navigationTitle("数据")
        .task { await load() }
    }

    private func load() async {
        if model.demo {
            day = Self.sample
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
                y: .value("成长", shown ? max(day.gain, day.worn ? 0 : 1) : 0)
            )
            .cornerRadius(6)
            .foregroundStyle(
                !day.worn ? AnyShapeStyle(Palette.faint.opacity(0.35))
                : day.date == latest ? AnyShapeStyle(Palette.accent.gradient)
                : AnyShapeStyle(Palette.good.opacity(0.55).gradient)
            )
            .opacity(selected == nil || selected == String(day.date.suffix(2)) ? 1 : 0.4)
            .annotation(position: .top, spacing: 4) {
                if !day.worn {
                    Image(systemName: "applewatch.slash").font(.caption2).foregroundStyle(Palette.faint)
                } else if day.date == best, selected == nil {
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow).opacity(shown ? 1 : 0)
                }
            }
            if selected == String(day.date.suffix(2)) {
                RuleMark(x: .value("日期", String(day.date.suffix(2))))
                    .foregroundStyle(Palette.muted.opacity(0.3))
                    .annotation(position: .top) {
                        Text("+\(day.gain)").font(.caption.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .glassCapsule()
                    }
            }
        }
        .chartYAxis(.hidden)
        .chartXSelection(value: $selected)
        .chartXAxis {
            AxisMarks { _ in AxisValueLabel().font(.caption2) }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .onAppear { withAnimation(.smooth(duration: 0.9)) { shown = true } }
    }
}

/// Twelve weeks as a grid, a column per week, Monday on top: the deeper the colour, the better the day went against
/// its own usual; a day without the watch is an outline; today's square has a ring. The squares fill in column by
/// column when the page opens.
struct QualityCalendar: View {
    let days: [(date: String, quality: Int)]
    let tint: Color
    @State private var shown = false

    private struct Cell: Identifiable { let id: Int; let quality: Int?; let last: Bool; var date: String? = nil }
    /// The day tapped: its date and score pop up over it.
    @State private var picked: Int?

    /// Columns of seven (Monday on top), the last column holding the latest day: as many weeks as there are days
    /// (at least four, at most twelve), so a new player doesn't look at a wall of empty squares.
    static func weeks(_ days: [(date: String, quality: Int)]) -> Int {
        guard let lastDay = days.last?.date, let d = parse(lastDay) else { return 4 }
        let weekday = (Calendar(identifier: .gregorian).component(.weekday, from: d) + 5) % 7
        let span = days.count + (6 - weekday)
        return min(12, max(4, Int((Double(span) / 7).rounded(.up))))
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
        let cols = columns
        HStack(alignment: .top, spacing: 4) {
            // Weekday initials down the side (Monday on top), every other one, so a row reads as a day.
            // Same squares as a week, so the labels line up with the rows at any size.
            VStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            if i % 2 == 0 {
                                Text(Self.weekdays[i]).font(.caption2.weight(.semibold)).foregroundStyle(Palette.muted)
                            }
                        }
                }
            }
            .frame(maxWidth: 26)
            ForEach(Array(cols.enumerated()), id: \.offset) { c, column in
                VStack(spacing: 4) {
                    ForEach(column) { cell in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(fill(cell))
                            .overlay {
                                if cell.quality == -1 { RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.faint, lineWidth: 1) }
                                if cell.last { RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.ink, lineWidth: 1.5) }
                            }
                            .aspectRatio(1, contentMode: .fit)
                            .scaleEffect(picked == cell.id ? 1.25 : 1)
                            .animation(.spring(duration: 0.25, bounce: 0.4), value: picked)
                            .contentShape(.rect)
                            .onTapGesture { if let q = cell.quality, q >= 0 { picked = cell.id } }
                            .popover(isPresented: Binding(get: { picked == cell.id }, set: { if !$0 { picked = nil } })) {
                                VStack(spacing: 2) {
                                    if let d = cell.date.flatMap(Self.parse) {
                                        Text(d, format: .dateTime.month().day().weekday(.abbreviated)).font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                                    }
                                    Text("\(cell.quality ?? 0)").font(.title2.weight(.heavy)).monospacedDigit().foregroundStyle(tint)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .presentationCompactAdaptation(.popover)
                            }
                            .scaleEffect(shown ? 1 : 0.4)
                            .opacity(shown ? 1 : 0)
                            .animation(.spring(duration: 0.4, bounce: 0.3).delay(Double(c) * 0.03), value: shown)
                    }
                }
                .frame(maxWidth: 26)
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
        let t = min(1, max(0, (Double(q) - 30) / 60))
        return tint.opacity(0.12 + 0.88 * t)
    }

    /// Monday-first very short weekday names, in the user's language.
    static let weekdays: [String] = {
        let s = Calendar.current.veryShortStandaloneWeekdaySymbols
        return Array(s[1...] + s[..<1])
    }()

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
struct WeekCompare: View {
    struct Row: Hashable {
        let metric: String
        let now: Double
        let before: Double
    }

    let rows: [Row]
    @State private var shown = false

    private func icon(_ m: String) -> String {
        ["steps": "figure.walk", "sleep": "bed.double.fill", "workouts": "flame.fill", "stand": "figure.stand"][m] ?? "circle"
    }

    private func value(_ m: String, _ v: Double) -> String {
        switch m {
        case "sleep": String(format: "%d:%02d", Int(v) / 60, Int(v) % 60)
        case "steps": Int(v).formatted()
        default: "\(Int(v))"
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            ForEach(rows, id: \.self) { r in
                let top = max(r.now, r.before, 1)
                HStack(spacing: 12) {
                    Image(systemName: icon(r.metric)).font(.body.weight(.semibold)).foregroundStyle(Palette.accent).frame(width: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        bar(r.now / top, strong: true)
                        bar(r.before / top, strong: false)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(value(r.metric, r.now)).font(.subheadline.weight(.bold).monospacedDigit())
                        Text(value(r.metric, r.before)).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    .frame(width: 64, alignment: .trailing)
                    Image(systemName: r.now > r.before ? "arrow.up.right" : r.now < r.before ? "arrow.down.right" : "equal")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(r.now > r.before ? Palette.good : r.now < r.before ? Palette.bad : Palette.muted)
                        .frame(width: 18)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear { withAnimation(.smooth(duration: 0.8).delay(0.1)) { shown = true } }
    }

    private func bar(_ p: Double, strong: Bool) -> some View {
        GeometryReader { g in
            Capsule().fill(strong ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.faint.opacity(0.6)))
                .frame(width: max(6, g.size.width * (shown ? p : 0)))
        }
        .frame(height: strong ? 8 : 5)
    }
}
