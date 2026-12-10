#if os(watchOS)
import AppIntents
#endif
import PulselingKit
import SwiftUI
import WidgetKit

// Shared by the watch's complications and the phone's widgets: the timeline and the accessory (watch face / Lock
// Screen) layouts. Each extension has its own @main bundle and adds what only it has (the phone's Home Screen sizes).

struct GlanceEntry: TimelineEntry {
    let date: Date
    let glance: Glance
    /// Night (23:00–6:00): the pet on the face is asleep too.
    var asleep = false
    var relevance: TimelineEntryRelevance?
    /// Just petted from the Home Screen widget: happy, with hearts, for a few seconds.
    var petted = false
    /// Pets from the widget so far.
    var pets = 0
    /// The weekly boss waits today: a bolt on the face.
    var boss: Bool { relevance?.score == 0.95 }
}

/// What the face shows comes from the glance the app saves (from the server, or on the watch from the phone over
/// WatchConnectivity) — the app reloads the timelines whenever it changes. The timeline itself only adds the pet's
/// day: one entry now, then one at the next bedtime and wake-up (and where the phone's sky changes colour), so the face
/// sleeps and wakes on time without the app.
struct GlanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlanceEntry { GlanceEntry(date: .now, glance: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        let glance = load()
        // The widget gallery: show a real-looking pet even before the first launch.
        completion(entry(at: .now, glance: glance.updatedAt == .distantPast && context.isPreview ? .preview : glance))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let glance = load()
        let cal = Calendar.current
        var dates: [Date] = [.now]
        // Back to idle a few seconds after a pet from the widget.
        let pettedAt = Date(timeIntervalSince1970: WidgetPets.defaults.double(forKey: WidgetPets.atKey))
        if pettedAt.addingTimeInterval(WidgetPets.happyFor) > .now { dates.append(pettedAt.addingTimeInterval(WidgetPets.happyFor)) }
        // Bedtime and wake-up, where the phone's sky turns (day 8:00, dusk 17:00, evening 20:00), and midnight (the
        // stimulus starts over).
        for hour in [23, 6, 8, 17, 20, 0] {
            if let next = cal.nextDate(after: .now, matching: DateComponents(hour: hour, minute: 0), matchingPolicy: .nextTime) {
                dates.append(next)
            }
        }
        let entries = dates.sorted().map { entry(at: $0, glance: glance) }
        // Ask again in a few hours anyway, in case the app hasn't run in a while.
        completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(4 * 3600))))
    }

    #if os(watchOS)
    /// When to come up in the Smart Stack (docs/design/39 §4.2): waking up, during a workout, the evening while today's
    /// training is still short of effective, and the day before evolving. Older watches keep the entries' scores.
    func relevance() async -> WidgetRelevance<Void> {
        let glance = load()
        let cal = Calendar.current
        var out: [WidgetRelevanceAttribute<Void>] = []
        if #available(watchOS 26, *) {
            out.append(WidgetRelevanceAttribute(context: .fitness(.workoutActive)))
            out.append(WidgetRelevanceAttribute(context: .sleep(.wakeup)))
        }
        let today = cal.startOfDay(for: .now)
        if glance.evolveIn == 1 || glance.evolveIn == 0 {
            out.append(WidgetRelevanceAttribute(context: .date(from: today, to: today.addingTimeInterval(86400))))
        }
        if let short = glance.stim?.first, glance.stimulus(on: Self.day.string(from: .now)) < Double(short),
           let from = cal.date(bySettingHour: 18, minute: 0, second: 0, of: .now), let to = cal.date(bySettingHour: 21, minute: 0, second: 0, of: .now) {
            out.append(WidgetRelevanceAttribute(context: .date(from: from, to: to)))
        }
        return WidgetRelevance(out)
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    #endif

    private func entry(at date: Date, glance: Glance) -> GlanceEntry {
        let hour = Calendar.current.component(.hour, from: date)
        let asleep = hour < 6 || hour >= 23
        // Smart Stack: rise to the top in the morning (there's news), and when an evolution is close.
        var score: Float = 0.2
        if (6..<10).contains(hour) { score = 0.6 }
        if glance.progress >= 0.9 && glance.stage != "adult" { score = 0.9 }
        if bossDay(glance, date) { score = 0.95 }
        if asleep { score = 0.05 }
        let pettedAt = Date(timeIntervalSince1970: WidgetPets.defaults.double(forKey: WidgetPets.atKey))
        let petted = !asleep && date >= pettedAt && date < pettedAt.addingTimeInterval(WidgetPets.happyFor)
        return GlanceEntry(date: date, glance: glance, asleep: asleep, relevance: TimelineEntryRelevance(score: score), petted: petted, pets: WidgetPets.defaults.integer(forKey: WidgetPets.countKey))
    }

    private func bossDay(_ g: Glance, _ date: Date) -> Bool {
        guard let d = g.bossDate else { return false }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date) == d
    }

    private func load() -> Glance {
        let group = Bundle.main.object(forInfoDictionaryKey: "PulselingAppGroup") as? String ?? ""
        return GlanceStore(appGroup: group).load() ?? .placeholder
    }
}

/// Petting from the Home Screen: when and how often, kept in the app group so the app can see it too.
enum WidgetPets {
    static let atKey = "widget.pettedAt"
    static let countKey = "widget.pets"
    static let happyFor: TimeInterval = 6
    static var defaults: UserDefaults {
        UserDefaults(suiteName: Bundle.main.object(forInfoDictionaryKey: "PulselingAppGroup") as? String ?? "") ?? .standard
    }
}

extension Glance {
    /// For the widget gallery before there's a pet.
    static let preview: Glance = {
        var g = Glance(dayNumber: 12, short: String(localized: "今天想多走走"), progress: 0.62, starter: "water", stage: "juvenile", updatedAt: .now, weakEcho: "flying", weakBlocks: 6, weakBonus: 24)
        g.level = 9
        g.levelInto = 40
        g.levelNeed = 70
        return g
    }()
}

extension GlanceEntry {
    var look: PetFigure.Look { .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false) }
    var action: PetFigure.Action { asleep ? .sleep : petted ? .happy : .idle }
    /// The line under the pet: what it says, or that it's asleep.
    var line: String { asleep ? String(localized: "睡着了") : glance.short ?? "Pulseling" }
}

/// Watch faces and the Lock Screen: circular (pet in its evolution ring), rectangular, inline, corner.
struct AccessoryGlanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    var body: some View {
        let g = entry.glance
        switch family {
        case .accessoryRectangular:
            HStack(spacing: 6) {
                PetFigure(look: entry.look, size: 40, action: entry.action)
                    .topper(g.topper, size: 40, drop: 0.3)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        // its level once it has one, else the day count
                        Group { if let lv = g.level { Text(verbatim: "Lv \(lv)") } else { Text("第 \(g.dayNumber) 天") } }
                            .font(.headline).widgetAccentable()
                        if entry.boss { Image(systemName: "bolt.shield.fill").font(.caption).widgetAccentable() }
                        if let sky = g.sky, let icon = ["clear": "sun.max.fill", "cloudy": "cloud.fill", "rain": "cloud.rain.fill", "snow": "cloud.snow.fill", "storm": "cloud.bolt.rain.fill"][sky] {
                            Image(systemName: icon).font(.caption)
                        }
                    }
                    Text(entry.line).font(.caption).lineLimit(2)
                    HStack(spacing: 4) {
                        ProgressView(value: g.progress).tint(Palette.good).widgetAccentable()
                        if let n = g.evolveIn {
                            Group { if n <= 0 { Text("可以进化") } else { Text("≈ \(n) 天") } }
                                .font(.caption2.monospacedDigit()).fixedSize()
                        }
                    }
                }
            }
        case .accessoryInline:
            Text(entry.line)
        #if os(watchOS)
        case .accessoryCorner:
            PetFigure(look: entry.look, size: 34, action: entry.action)
                .topper(g.topper, size: 34, drop: 0.3)
                .widgetLabel {
                    Gauge(value: g.progress) { Text(verbatim: "Pulseling") }
                }
        #endif
        default:
            Gauge(value: g.progress) {
                EmptyView()
            } currentValueLabel: {
                PetFigure(look: entry.look, size: 34, action: entry.action)
                    .topper(g.topper, size: 34, drop: 0.3)
            }
            .gaugeStyle(.accessoryCircularCapacity)
        }
    }
}
