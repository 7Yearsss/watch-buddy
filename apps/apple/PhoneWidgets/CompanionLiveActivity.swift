import ActivityKit
import SwiftUI
import WidgetKit

/// The pet in the Dynamic Island with today's steps (CompanionAttributes): its face and the steps on either side of
/// the camera, a ring when another activity shares the island, and pet, steps and bar when pressed.
struct CompanionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CompanionAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Color.black.opacity(0.25))
                .widgetURL(URL(string: "pulseling://today"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PetFigure(look: pet(context), size: 52, action: done(context) ? .happy : .idle)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(verbatim: "\(context.state.goal.formatted())")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(verbatim: context.state.steps.formatted()).font(.title2.weight(.heavy).monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ProgressView(value: progress(context)).tint(done(context) ? .yellow : .green)
                }
            } compactLeading: {
                PetFigure(look: pet(context), size: 22, action: done(context) ? .happy : .idle)
            } compactTrailing: {
                Text(verbatim: short(context.state.steps)).font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(done(context) ? .yellow : .green)
            } minimal: {
                ProgressView(value: progress(context)).progressViewStyle(.circular).tint(done(context) ? .yellow : .green)
            }
            .widgetURL(URL(string: "pulseling://today"))
        }
    }

    private func pet(_ context: ActivityViewContext<CompanionAttributes>) -> PetFigure.Look {
        .pet(starter: context.attributes.petStarter, stage: context.attributes.petStage, variant: context.attributes.petVariant, shiny: false)
    }

    private func done(_ context: ActivityViewContext<CompanionAttributes>) -> Bool { context.state.steps >= context.state.goal }

    private func progress(_ context: ActivityViewContext<CompanionAttributes>) -> Double {
        min(1, Double(context.state.steps) / Double(max(1, context.state.goal)))
    }

    /// 4,210 → "4.2k"; the compact side has room for four characters.
    private func short(_ n: Int) -> String { n.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))) }

    private func lockScreen(_ context: ActivityViewContext<CompanionAttributes>) -> some View {
        HStack(spacing: 14) {
            PetFigure(look: pet(context), size: 56, action: done(context) ? .happy : .idle)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: context.state.steps.formatted()).font(.title2.weight(.heavy).monospacedDigit())
                    Text(verbatim: "/ \(context.state.goal.formatted())").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: progress(context)).tint(done(context) ? .yellow : .green)
            }
        }
        .padding(16)
    }
}
