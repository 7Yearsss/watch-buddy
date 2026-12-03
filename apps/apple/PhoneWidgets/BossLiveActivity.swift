import ActivityKit
import SwiftUI
import WidgetKit

/// The boss waiting on the Lock Screen and in the Dynamic Island: the boss facing the pet, a bolt; after the fight, a
/// crown or a little sleepy pet. Tapping opens the app on the fight (pulseling://boss).
struct BossLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BossActivityAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Palette.type(context.attributes.bossType).opacity(0.35))
                .widgetURL(URL(string: "pulseling://boss"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PetFigure(look: pet(context), size: 52, action: context.state.won == false ? .sleepy : context.state.won == true ? .happy : .idle)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    PetFigure(look: .wild(id: context.attributes.bossSpecies, caught: true), size: 52).scaleEffect(x: -1)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.bossName).font(.headline.weight(.heavy)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    status(context).font(.title3.weight(.bold))
                }
            } compactLeading: {
                PetFigure(look: pet(context), size: 22)
            } compactTrailing: {
                status(context).font(.caption.weight(.bold))
            } minimal: {
                status(context).font(.caption.weight(.bold))
            }
            .widgetURL(URL(string: "pulseling://boss"))
        }
    }

    private func pet(_ context: ActivityViewContext<BossActivityAttributes>) -> PetFigure.Look {
        .pet(starter: context.attributes.petStarter, stage: context.attributes.petStage, variant: context.attributes.petVariant, shiny: false)
    }

    @ViewBuilder
    private func status(_ context: ActivityViewContext<BossActivityAttributes>) -> some View {
        switch context.state.won {
        case nil: Image(systemName: "bolt.fill").foregroundStyle(.yellow)
        case true?: Image(systemName: "crown.fill").foregroundStyle(.yellow)
        case false?: Image(systemName: "arrow.counterclockwise").foregroundStyle(.secondary)
        }
    }

    private func lockScreen(_ context: ActivityViewContext<BossActivityAttributes>) -> some View {
        HStack(spacing: 14) {
            PetFigure(look: pet(context), size: 64, action: context.state.won == false ? .sleepy : context.state.won == true ? .happy : .idle)
            VStack(spacing: 4) {
                Text(context.attributes.bossName).font(.headline.weight(.heavy)).lineLimit(1)
                status(context).font(.title2.weight(.bold))
            }
            .frame(maxWidth: .infinity)
            PetFigure(look: .wild(id: context.attributes.bossSpecies, caught: true), size: 64)
                .scaleEffect(x: -1)
                .opacity(context.state.won == true ? 0.35 : 1)
        }
        .padding(16)
    }
}
