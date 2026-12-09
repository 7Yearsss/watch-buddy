import ActivityKit
import SwiftUI
import WidgetKit

/// The pet in the Dynamic Island with today's steps (CompanionAttributes): its face, and the steps with a ring to the
/// walking wish, on either side of the camera; the ring round its face when another activity shares the island; pet,
/// steps (named), the wish and a bar when pressed. Green on the way, gold once there.
struct CompanionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CompanionAttributes.self) { context in
            lockScreen(context)
                .activityBackgroundTint(Color.black.opacity(0.25))
                .widgetURL(URL(string: "pulseling://today"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    face(context, size: 64)
                        .frame(width: 56, height: 56)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ring(context, width: 5)
                        .frame(width: 40, height: 40)
                        .overlay {
                            Text(verbatim: "\(Int((progress(context) * 100).rounded()))%")
                                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        }
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(verbatim: context.state.steps.formatted())
                                .font(.system(.title, design: .rounded).weight(.heavy).monospacedDigit())
                                .contentTransition(.numericText(value: Double(context.state.steps)))
                            Text("步").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        Text("目标 \(context.state.goal.formatted())")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    bar(context).frame(height: 8).padding(.horizontal, 8).padding(.top, 4)
                }
            } compactLeading: {
                // the sprite's cell has room round the pet: drawn larger, so the pet itself fills the space
                face(context, size: 34)
                    .frame(width: 24, height: 24)
            } compactTrailing: {
                HStack(spacing: 5) {
                    Text(verbatim: short(context.state.steps))
                        .font(.system(.caption, design: .rounded).weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                    ring(context, width: 2.5).frame(width: 14, height: 14)
                }
            } minimal: {
                ring(context, width: 2.5)
                    .overlay { face(context, size: 22).frame(width: 14, height: 14) }
            }
            .keylineTint(tint(context))
            .widgetURL(URL(string: "pulseling://today"))
        }
    }

    private func face(_ context: ActivityViewContext<CompanionAttributes>, size: CGFloat) -> some View {
        PetFigure(look: pet(context), size: size, action: done(context) ? .happy : .idle)
    }

    /// Today's steps towards the walking wish, as a ring: green on the way, gold once there.
    private func ring(_ context: ActivityViewContext<CompanionAttributes>, width: CGFloat) -> some View {
        ZStack {
            Circle().stroke(tint(context).opacity(0.25), lineWidth: width)
            Circle().trim(from: 0, to: max(0.02, progress(context)))
                .stroke(tint(context), style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private func bar(_ context: ActivityViewContext<CompanionAttributes>) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(tint(context).opacity(0.22))
                Capsule().fill(tint(context).gradient)
                    .frame(width: max(8, geo.size.width * progress(context)))
            }
        }
    }

    private func tint(_ context: ActivityViewContext<CompanionAttributes>) -> Color {
        done(context) ? Color(red: 1, green: 0.8, blue: 0.25) : Color(red: 0.35, green: 0.85, blue: 0.45)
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
                    Text(verbatim: context.state.steps.formatted()).font(.system(.title2, design: .rounded).weight(.heavy).monospacedDigit())
                    Text("步").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("目标 \(context.state.goal.formatted())").font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.secondary)
                }
                bar(context).frame(height: 8)
            }
        }
        .padding(16)
    }
}
