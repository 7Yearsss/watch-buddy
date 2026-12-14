import PulselingKit
import SwiftUI
import WidgetKit

/// The week's weakness on the face (docs/design/32): a ring of the gauge around the habit's pixel icon. The ring is
/// the gauge's ten blocks; the corner adds what it's worth. Same timeline as the pet (GlanceProvider).
struct WeaknessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "weakness", provider: GlanceProvider()) { entry in
            WeaknessView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("弱点")
        .description("这周 Boss 怕什么")
        .supportedFamilies([.accessoryCircular, .accessoryCorner])
    }
}

struct WeaknessView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: GlanceEntry

    private var g: Glance { entry.glance }
    private var fill: Double { Double(min(max(g.weakBlocks ?? 0, 0), 10)) / 10 }
    private var tint: Color { renderingMode == .fullColor ? Color(red: 1, green: 0.84, blue: 0.42) : .primary }

    private static let icons = ["grass": "Boot", "water": "Moon", "shadow": "OrbDarkness", "fire": "Fireball", "fighting": "Punch", "flying": "BookWind", "electric": "BookThunder", "ground": "RockSpike"]

    @ViewBuilder
    private var icon: some View {
        if let ui = UIImage(named: "pi-\(Self.icons[g.weakEcho ?? ""] ?? "BookWind")") {
            Image(uiImage: ui).interpolation(.none).resizable().widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(systemName: "bolt.fill").resizable().scaledToFit().padding(3)
        }
    }

    var body: some View {
        switch family {
        case .accessoryCorner:
            icon.frame(width: 26, height: 26)
                .widgetLabel {
                    Gauge(value: fill) {
                        EmptyView()
                    } currentValueLabel: {
                        Text(verbatim: "+\(g.weakBonus ?? 0)%")
                    } minimumValueLabel: {
                        Text(verbatim: "")
                    } maximumValueLabel: {
                        Text(verbatim: "+\(g.weakBonus ?? 0)%")
                    }
                    .tint(tint)
                }
        default:
            ZStack {
                Gauge(value: fill) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(tint)
                .widgetAccentable()
                icon.frame(width: 26, height: 26)
            }
        }
    }
}
