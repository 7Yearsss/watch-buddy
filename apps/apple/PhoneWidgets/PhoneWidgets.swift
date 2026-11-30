import PulselingKit
import SwiftUI
import WidgetKit

@main
struct PulselingPhoneWidgets: WidgetBundle {
    var body: some Widget {
        PhonePetWidget()
    }
}

/// The pet on the Home Screen (small, medium) and the Lock Screen (the same accessory layouts as the watch face).
/// Tapping opens the app on 今天.
struct PhonePetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pet", provider: GlanceProvider()) { entry in
            PhoneGlanceView(entry: entry)
        }
        .configurationDisplayName("Pulseling")
        .description("你的宠物今天怎么样")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PhoneGlanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlanceEntry

    private var tint: Color { Palette.type(entry.glance.starter) }

    var body: some View {
        switch family {
        case .systemSmall: small.containerBackground(for: .widget) { background }
        case .systemMedium: medium.containerBackground(for: .widget) { background }
        default: AccessoryGlanceView(entry: entry).containerBackground(.clear, for: .widget)
        }
    }

    /// The pet's own colour by day; a deep night sky while it sleeps.
    private var background: some View {
        LinearGradient(
            colors: entry.asleep
                ? [Color(red: 0.1, green: 0.12, blue: 0.26), Color(red: 0.04, green: 0.05, blue: 0.12)]
                : [tint.opacity(0.55), tint.opacity(0.18)],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var small: some View {
        VStack(spacing: 4) {
            HStack {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy))
                Spacer()
            }
            PetFigure(look: entry.look, size: 72, action: entry.action)
                .frame(maxHeight: .infinity)
            ProgressView(value: entry.glance.progress).tint(Palette.good)
        }
        .foregroundStyle(entry.asleep ? .white : .primary)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            PetFigure(look: entry.look, size: 104, action: entry.action)
            VStack(alignment: .leading, spacing: 6) {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy)).opacity(0.7)
                Text(entry.line).font(.headline).lineLimit(3).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.glance.stage == "adult" ? String(localized: "已经长大") : String(localized: "离进化还差 \(Int(((1 - entry.glance.progress) * 100).rounded()))%"))
                        .font(.caption2.weight(.semibold)).opacity(0.7)
                    ProgressView(value: entry.glance.progress).tint(Palette.good)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(entry.asleep ? .white : .primary)
    }
}
