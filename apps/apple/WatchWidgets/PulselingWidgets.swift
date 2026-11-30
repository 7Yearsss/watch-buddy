import PulselingKit
import SwiftUI
import WidgetKit

@main
struct PulselingWidgets: WidgetBundle {
    var body: some Widget {
        PetWidget()
    }
}

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance
    /// Night (23:00–6:00): the pet on the face is asleep too.
    var asleep = false
    var relevance: TimelineEntryRelevance?
}

/// What the face shows comes from the glance the watch app saves (from the server, or from the phone over
/// WatchConnectivity) — the app reloads the timelines whenever it changes. The timeline itself only adds the pet's
/// day: one entry now, then one at the next bedtime and wake-up, so the face sleeps and wakes on time without the app.
struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: .now, glance: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(entry(at: .now, glance: load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let glance = load()
        let cal = Calendar.current
        var dates: [Date] = [.now]
        for hour in [23, 6] {
            if let next = cal.nextDate(after: .now, matching: DateComponents(hour: hour, minute: 0), matchingPolicy: .nextTime) {
                dates.append(next)
            }
        }
        let entries = dates.sorted().map { entry(at: $0, glance: glance) }
        // Ask again in a few hours anyway, in case the app hasn't run in a while.
        completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(4 * 3600))))
    }

    private func entry(at date: Date, glance: Glance) -> GlanceEntry {
        let hour = Calendar.current.component(.hour, from: date)
        let asleep = hour < 6 || hour >= 23
        // Smart Stack: rise to the top in the morning (there's news), and when an evolution is close.
        var score: Float = 0.2
        if (6..<10).contains(hour) { score = 0.6 }
        if glance.progress >= 0.9 && glance.stage != "adult" { score = 0.9 }
        if asleep { score = 0.05 }
        return GlanceEntry(date: date, glance: glance, asleep: asleep, relevance: TimelineEntryRelevance(score: score))
    }

    private func load() -> Glance {
        let group = Bundle.main.object(forInfoDictionaryKey: "PulselingAppGroup") as? String ?? ""
        return GlanceStore(appGroup: group).load() ?? .placeholder
    }
}

struct PetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pet", provider: GlanceProvider()) { entry in
            PetWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Pulseling")
        .description("你的宠物今天怎么样")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct PetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    private var look: PetFigure.Look {
        let g = entry.glance
        return .pet(starter: g.starter, stage: g.stage, variant: g.variant, shiny: false)
    }

    private var action: PetFigure.Action { entry.asleep ? .sleep : .idle }

    /// The line under the pet: what it says, or that it's asleep.
    private var line: String {
        entry.asleep ? String(localized: "睡着了") : entry.glance.short ?? "Pulseling"
    }

    var body: some View {
        let g = entry.glance
        switch family {
        case .accessoryRectangular:
            HStack(spacing: 6) {
                PetFigure(look: look, size: 40, action: action)
                VStack(alignment: .leading, spacing: 1) {
                    Text("第 \(g.dayNumber) 天").font(.headline).widgetAccentable()
                    Text(line).font(.caption).lineLimit(2)
                    ProgressView(value: g.progress).tint(Palette.good).widgetAccentable()
                }
            }
        case .accessoryInline:
            Text(line)
        case .accessoryCorner:
            PetFigure(look: look, size: 34, action: action)
                .widgetLabel {
                    Gauge(value: g.progress) { Text(verbatim: "Pulseling") }
                }
        default:
            Gauge(value: g.progress) {
                EmptyView()
            } currentValueLabel: {
                PetFigure(look: look, size: 34, action: action)
            }
            .gaugeStyle(.accessoryCircularCapacity)
        }
    }
}
