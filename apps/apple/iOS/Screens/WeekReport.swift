import PulselingKit
import SwiftUI

/// Last week, revealed once on the first journal open of a new week (docs/design/52 §5.2, after Pokémon GO's Monday
/// Adventure Sync): the week's steps adding up past stamps at 35k, 50k, 70k and 100k (5k, about 7k, 10k and 14k a
/// day), the three measures' daily averages against your usual, and what the pet got out of it. Tap to close.
struct WeekReport: Identifiable {
    /// The week's Monday ("yyyy-MM-dd"): shown once per week.
    let id: String
    let start: Date
    let end: Date
    let steps: Int
    let rows: [Row]
    let gain: Int
    let beans: Int

    struct Row: Identifiable {
        let kind: MetricKind
        let average: Double?
        let band: ClosedRange<Double>?
        var id: MetricKind { kind }
    }

    /// The step stamps, smallest first.
    static let stamps = [35_000, 50_000, 70_000, 100_000]

    /// The stamps the week reached.
    var reached: Int { Self.stamps.filter { steps >= $0 }.count }

    /// The week before this one, if the watch was worn on at least three of its days.
    static func last(_ view: PetView) -> WeekReport? {
        guard let today = QualityCalendar.parse(view.today) else { return nil }
        let cal = Calendar(identifier: .iso8601)
        guard let monday = cal.dateInterval(of: .weekOfYear, for: today)?.start,
              let start = cal.date(byAdding: .day, value: -7, to: monday),
              let end = cal.date(byAdding: .day, value: -1, to: monday) else { return nil }
        let from = QualityCalendar.key(start), to = QualityCalendar.key(end)
        let days = view.calendar.filter { $0.date >= from && $0.date <= to && $0.quality >= 0 }
        guard days.count >= 3 else { return nil }
        let rows = MetricKind.allCases.map { kind in
            let series = MetricSeries(kind, view: view)
            let week = series.days.filter { $0.date >= start && $0.date <= end }
            return Row(kind: kind, average: MetricSeries.mean(week), band: series.band)
        }
        return WeekReport(id: from, start: start, end: end,
                          steps: days.reduce(0) { $0 + ($1.steps ?? 0) },
                          rows: rows,
                          gain: days.reduce(0) { $0 + ($1.gain ?? 0) },
                          beans: days.reduce(0) { $0 + ($1.beans ?? 0) })
    }
}

/// The report itself: a page of the journal's paper.
struct WeekReportView: View {
    let report: WeekReport
    let look: PetFigure.Look
    let close: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// The steps counting up, and how many stamps have landed so far.
    @State private var count = 0
    @State private var landed = 0

    var body: some View {
        ZStack {
            Paper.sheet.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    header
                    steps
                    measures
                    pet
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 28)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .topTrailing) {
            Button(action: close) {
                Image(systemName: "xmark").font(.body.weight(.bold)).foregroundStyle(Paper.soft)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("关闭"))
            .padding(.trailing, 6)
        }
        .foregroundStyle(Paper.ink)
        .environment(\.inJournal, true)
        .environment(\.colorScheme, .light)
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .task { await play() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("上周").font(PixelFont.font(28)).accessibilityAddTraits(.isHeader)
            Text("\(report.start.formatted(.dateTime.month(.defaultDigits).day())) – \(report.end.formatted(.dateTime.month(.defaultDigits).day()))")
                .font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
        }
        .frame(maxWidth: .infinity)
        .opacity(shown ? 1 : 0)
    }

    /// The week's steps, counting up past each stamp; a stamp lands as the count reaches it.
    private var steps: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                PixelIcon(name: MetricKind.steps.icon, size: 22)
                Text(verbatim: count.formatted())
                    .font(PixelFont.font(40).monospacedDigit())
                    .foregroundStyle(MetricKind.steps.tint(true))
                    .contentTransition(.numericText(value: Double(count)))
                Text("步").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
            }
            HStack(spacing: 10) {
                ForEach(Array(WeekReport.stamps.enumerated()), id: \.offset) { i, at in
                    Stamp(at: at, on: i < landed, reduceMotion: reduceMotion)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6).fill(Paper.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("步数"))
        .accessibilityValue(Text(verbatim: "\(report.steps.formatted()) · \(report.reached)/\(WeekReport.stamps.count)"))
    }

    /// Each measure's daily average, with its word against your usual.
    private var measures: some View {
        VStack(spacing: 12) {
            ForEach(report.rows) { r in
                HStack(spacing: 10) {
                    PixelIcon(name: r.kind.icon, size: 20)
                    Text(r.kind.name).font(.subheadline.weight(.bold))
                    Spacer(minLength: 6)
                    if let judge = MetricJudge(r.average, band: r.band) { JudgeTag(judge: judge) }
                    MetricNumber(kind: r.kind, value: r.average, size: 20)
                        .frame(minWidth: 86, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            Text("日均").font(.caption2.weight(.bold)).foregroundStyle(Paper.soft)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6).fill(Paper.card))
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : 12)
    }

    /// What it grew from the week.
    private var pet: some View {
        HStack(spacing: 14) {
            PetFigure(look: look, size: 72, action: .happy)
            VStack(alignment: .leading, spacing: 8) {
                reward(name: "成长", n: report.gain) { PixelIcon(name: "Upgrade", size: 18) }
                reward(name: "心跳豆", n: report.beans) { BeanIcon(size: 18) }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 6).fill(Paper.card))
        .opacity(shown ? 1 : 0)
        .offset(y: shown || reduceMotion ? 0 : 12)
    }

    private func reward<I: View>(name: LocalizedStringKey, n: Int, @ViewBuilder icon: () -> I) -> some View {
        HStack(spacing: 6) {
            icon()
            Text(name).font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
            Text(verbatim: "+\(n)").font(PixelFont.font(18).monospacedDigit()).foregroundStyle(Paper.good)
        }
        .accessibilityElement(children: .combine)
    }

    /// The header and cards come in, then the steps count up in about a second and a half, each stamp landing as the
    /// count passes it. With reduced motion everything is simply there.
    private func play() async {
        if reduceMotion {
            shown = true
            count = report.steps
            landed = report.reached
            return
        }
        withAnimation(.spring(duration: 0.6, bounce: 0.2)) { shown = true }
        try? await Task.sleep(for: .milliseconds(450))
        let ticks = 30
        for k in 1...ticks {
            guard !Task.isCancelled else { return }
            // ease out: fast at first, settling on the total
            let p = 1 - pow(1 - Double(k) / Double(ticks), 3)
            let v = Int(Double(report.steps) * p)
            withAnimation(.snappy(duration: 0.12)) { count = v }
            let now = WeekReport.stamps.filter { v >= $0 }.count
            if now > landed { withAnimation(.spring(duration: 0.4, bounce: 0.45)) { landed = now } }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

/// A step stamp: an outline until the week reaches it, then pressed in with a little overshoot.
private struct Stamp: View {
    let at: Int
    let on: Bool
    let reduceMotion: Bool

    var body: some View {
        let tint = MetricKind.steps.tint(true)
        Text(verbatim: JournalToday.short(Double(at)))
            .font(PixelFont.font(12).monospacedDigit())
            .foregroundStyle(on ? Paper.card : Paper.soft.opacity(0.7))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 58, height: 34)
            .background(RoundedRectangle(cornerRadius: 4).fill(on ? tint : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(on ? tint : Paper.soft.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: on ? [] : [3, 3])))
            .rotationEffect(.degrees(on ? -4 : 0))
            .scaleEffect(on || reduceMotion ? 1 : 0.92)
    }
}
