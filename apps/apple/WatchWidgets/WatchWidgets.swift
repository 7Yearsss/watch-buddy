import SwiftUI
import WidgetKit

@main
struct PulselingWidgets: WidgetBundle {
    var body: some Widget {
        PetWidget()
        StimulusWidget()
        NextFormWidget()
        WeaknessWidget()
        LevelWidget()
    }
}

/// The watch face and the Smart Stack (rectangular).
struct PetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pet", provider: GlanceProvider()) { entry in
            AccessoryGlanceView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Pulseling")
        .description("你的宠物今天怎么样")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
