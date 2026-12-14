import PulselingKit
import SwiftUI
import WidgetKit

/// Its level on the face (docs/design/51 W5): the number in a ring that fills through this level, so a glance says
/// how close the next one is. Same timeline as the pet (GlanceProvider).
struct LevelWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "level", provider: GlanceProvider()) { entry in
            LevelView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("等级")
        .description("离下一级还有多远")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline])
    }
}

struct LevelView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: GlanceEntry

    private var g: Glance { entry.glance }
    private var tint: Color { renderingMode == .fullColor ? Palette.good : .primary }

    var body: some View {
        switch family {
        case .accessoryCorner:
            Text(verbatim: "\(g.level ?? 1)")
                .font(.system(.title3, design: .rounded).weight(.heavy).monospacedDigit())
                .widgetAccentable()
                .widgetLabel {
                    Gauge(value: g.levelProgress) {
                        EmptyView()
                    } currentValueLabel: {
                        Text(verbatim: "Lv")
                    } minimumValueLabel: {
                        Text(verbatim: "")
                    } maximumValueLabel: {
                        Text(verbatim: "\((g.level ?? 1) + 1)")
                    }
                    .tint(tint)
                }
        case .accessoryInline:
            Text(verbatim: "Lv \(g.level ?? 1)")
        default:
            Gauge(value: g.levelProgress) {
                Text(verbatim: "Lv")
            } currentValueLabel: {
                Text(verbatim: "\(g.level ?? 1)").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tint)
            .widgetAccentable()
        }
    }
}
