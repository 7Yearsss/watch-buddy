import PulselingKit
import SwiftUI

/// The small world (docs/design/14), full screen: tap the ground and the pet walks there, tap it and it hops, drag
/// to look around. Frames stop while the app isn't in front.
struct WorldView: View {
    let look: PetFigure.Look
    /// 0…1: how far up the path today's flowers have opened.
    var bloom: Double = 0

    @State private var engine: WorldEngine?
    @State private var dragging = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: scenePhase != .active)) { context in
                if let engine, let img = engine.frame(at: context.date, size: geo.size) {
                    Image(decorative: img, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: CGFloat(img.width) * WorldEngine.scale, height: CGFloat(img.height) * WorldEngine.scale)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                        .clipped()
                } else {
                    Color(cgColor: WorldMap.Theme().grass)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if !dragging && hypot(v.translation.width, v.translation.height) <= 8 { engine?.touchDown(); return }
                        dragging = true
                        engine?.drag(v.translation)
                    }
                    .onEnded { v in
                        if dragging { engine?.endDrag(velocity: v.velocity) } else { engine?.tap(at: v.location) }
                        dragging = false
                    }
            )
        }
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel("小世界")
        .onAppear {
            if engine == nil { engine = WorldEngine(petSheet: Self.sheetBase(look)) }
            engine?.reduceMotion = reduceMotion
            engine?.bloom = bloom
        }
        .onChange(of: reduceMotion) { _, on in engine?.reduceMotion = on }
        .onChange(of: bloom) { _, b in engine?.bloom = b }
        .onChange(of: look) { _, l in engine?.pet.sheet = Self.sheetBase(l) }
    }

    /// The pet's sheets without the action: "pet-water-juvenile", "pet-fire-adult-dragon".
    static func sheetBase(_ look: PetFigure.Look) -> String {
        switch look {
        case .pet(let starter, let stage, let variant, _):
            stage == "adult" ? "pet-\(starter)-adult-\(variant ?? "pure")" : "pet-\(starter)-\(stage)"
        case .egg(let type): "pet-\(type)-baby"
        case .wild: "pet-water-juvenile"
        }
    }
}
