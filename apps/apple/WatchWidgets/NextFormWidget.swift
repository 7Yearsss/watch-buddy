import PulselingKit
import SwiftUI
import WidgetKit

/// The watch face's second complication: how close the pet is to its next form. Same timeline as the pet widget
/// (GlanceProvider), so it sleeps, wakes and rises in the Smart Stack with it.
struct NextFormWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "nextForm", provider: GlanceProvider()) { entry in
            NextFormView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("下一形态")
        .description("离下一形态还有多远")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct NextFormView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: GlanceEntry

    private var g: Glance { entry.glance }
    private var progress: Double { min(max(g.progress, 0), 1) }
    /// Baby → juvenile → adult; nil once grown.
    private var nextStage: String? { ["baby": "juvenile", "juvenile": "adult"][g.stage] }
    private var grown: Bool { nextStage == nil }
    private var ready: Bool { !grown && progress >= 1 }
    /// The pet's own colour in full colour; the system's tint everywhere else.
    private var tint: Color { renderingMode == .fullColor ? Palette.type(g.starter) : .primary }

    private var title: LocalizedStringKey { grown ? "最终形态" : ready ? "可以进化了" : "下一形态" }
    private var markSymbol: String { grown ? "crown.fill" : "sparkles" }

    var body: some View {
        switch family {
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .accessoryCorner: corner
        default: circular
        }
    }

    /// An open ring filling toward a sparkle (a crown once grown), the pet in the middle.
    private var circular: some View {
        ZStack {
            Gauge(value: progress) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            } minimumValueLabel: {
                Text(verbatim: "")
            } maximumValueLabel: {
                Text(Image(systemName: markSymbol))
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tint)
            .widgetAccentable()
            PetFigure(look: entry.look, size: 26, action: entry.action)
                .topper(g.topper, size: 26, drop: 0.3)
                .offset(y: -2)
        }
    }

    /// The pet in the corner, the curved bar running from today's percent to the sparkle.
    private var corner: some View {
        PetFigure(look: entry.look, size: 32, action: entry.action)
            .topper(g.topper, size: 32, drop: 0.3)
            .widgetLabel {
                Gauge(value: progress) {
                    Text(title)
                } currentValueLabel: {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                } minimumValueLabel: {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                } maximumValueLabel: {
                    Text(Image(systemName: markSymbol))
                }
                .tint(tint)
            }
    }

    /// The pet, the bar with its next form's shadow waiting at the end, and what it says.
    private var rectangular: some View {
        HStack(spacing: 6) {
            PetFigure(look: entry.look, size: 40, action: entry.action)
                .topper(g.topper, size: 40, drop: 0.3)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title).font(.headline).lineLimit(1).widgetAccentable()
                    Spacer(minLength: 0)
                    if !grown {
                        Text(progress, format: .percent.precision(.fractionLength(0)))
                            .font(.caption.monospacedDigit())
                            .widgetAccentable()
                    }
                }
                HStack(spacing: 4) {
                    ProgressView(value: progress).tint(tint).widgetAccentable()
                    if let nextStage {
                        // A form not reached yet: a light shadow (the app's dark one would vanish on a black face).
                        PetFigure(look: .pet(starter: g.starter, stage: nextStage, variant: nextStage == "adult" ? "pure" : nil, shiny: false), size: 18)
                            .colorMultiply(.black)
                            .colorInvert()
                            .opacity(ready ? 0.9 : 0.4)
                    } else {
                        Image(systemName: markSymbol).font(.caption2).widgetAccentable()
                    }
                }
                Text(entry.line).font(.caption2).lineLimit(1).foregroundStyle(.secondary)
            }
        }
    }

    private var inline: some View {
        Label {
            if grown || ready {
                Text(title)
            } else {
                Text("离进化还差 \(Int(((1 - progress) * 100).rounded()))%")
            }
        } icon: {
            Image(systemName: markSymbol)
        }
    }
}
