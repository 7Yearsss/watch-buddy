import PulselingKit
import SwiftUI
import WidgetKit

/// Today's training stimulus on the watch face, the Smart Stack and the Lock Screen (docs/design/39 §4.1): the gauge
/// from nothing to the over line, the zone it's in, and how far to enough. Same lines and colours as 今天's card.
struct StimulusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "stimulus", provider: GlanceProvider()) { entry in
            StimulusGlanceView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("刺激")
        .description("刺激")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

struct StimulusGlanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    enum Zone: Int { case warm, effective, enough, over }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var lines: (effective: Double, enough: Double, over: Double) {
        let l = entry.glance.stim ?? [60, 135, 270]
        return (Double(l[0]), Double(l.count > 1 ? l[1] : l[0] * 2), Double(l.count > 2 ? l[2] : l[0] * 4))
    }
    private var load: Double { entry.glance.stimulus(on: Self.day.string(from: entry.date)) }
    private var zone: Zone {
        let l = lines
        return load >= l.over ? .over : load >= l.enough ? .enough : load >= l.effective ? .effective : .warm
    }

    static func tint(_ z: Zone) -> Color {
        switch z {
        case .warm: Palette.muted
        case .effective: Color(red: 0.86, green: 0.62, blue: 0.12)
        case .enough: Palette.good
        case .over: Palette.bad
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
    static func short(_ z: Zone) -> LocalizedStringKey {
        switch z {
        case .warm: "热"
        case .effective: "效"
        case .enough: "够"
        case .over: "过"
        }
    }

    /// Minutes of moderate effort to the next mark, rounded up to five.
    private func minutes(to mark: Double) -> Int {
        let per = entry.glance.stimTrimp == true ? 3.0 : Double(entry.glance.stimPerMinute ?? 3)
        let m = max(0, mark - load) / max(1, per)
        return max(5, Int((m / 5).rounded(.up)) * 5)
    }

    var body: some View {
        let l = lines
        switch family {
        case .accessoryRectangular:
            HStack(spacing: 6) {
                PetFigure(look: entry.look, size: 36, action: entry.action)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill").font(.caption2).foregroundStyle(Self.tint(zone)).widgetAccentable()
                        Text("刺激").font(.headline)
                        Text(Self.name(zone)).font(.caption.weight(.bold)).foregroundStyle(Self.tint(zone))
                    }
                    bar(l)
                    Group {
                        switch zone {
                        case .warm: Text("再 ≈ \(minutes(to: l.effective)) 分 有效")
                        case .effective: Text("再 ≈ \(minutes(to: l.enough)) 分 足够")
                        case .enough, .over: Text("足够 ✓")
                        }
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
        default:
            Gauge(value: min(load, l.over), in: 0...l.over) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                Text(Self.short(zone)).font(.system(.title3, design: .rounded).weight(.heavy))
            }
            .gaugeStyle(.accessoryCircular)
            .tint(Self.tint(zone))
            .widgetAccentable()
        }
    }

    /// The gauge as a bar, with a tick at each line.
    private func bar(_ l: (effective: Double, enough: Double, over: Double)) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.3))
                Capsule().fill(Self.tint(zone)).frame(width: max(4, w * min(1, load / l.over)))
                    .widgetAccentable()
                ForEach([l.effective, l.enough], id: \.self) { mark in
                    Rectangle().fill(.primary.opacity(0.7)).frame(width: 1.5, height: 8)
                        .offset(x: w * min(1, mark / l.over) - 0.75)
                }
            }
        }
        .frame(height: 6)
    }
}
