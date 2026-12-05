import PulselingKit
import SwiftUI

/// The small world (docs/design/14), full screen: tap the ground and the pet walks there, tap it and it hops, drag
/// to look around. The light follows the clock, the rain follows the real weather (when Settings allows it). Frames
/// and sound stop while the app isn't in front.
struct WorldView: View {
    let look: PetFigure.Look
    /// 0…1: how far up the path today's flowers have opened.
    var bloom: Double = 0
    /// Today's walking goal is met.
    var goalMet = false
    /// Friends' gifts in the mailbox, snacks in the basket and how many it may still eat today.
    var giftsWaiting = 0
    var snacks = 0
    var feedsLeft = 0
    /// The pet opened the mailbox / took a snack (the engine has already played it).
    var onMailbox: (() -> Void)? = nil
    var onSnack: (() -> Void)? = nil
    /// The server's world: mounds, things put down, the garden, the pocket (nil: none yet). Plus today's steps.
    var things: WorldThings? = nil
    var todaySteps = 0.0
    var onDeed: ((WorldEngine.Deed) -> Void)? = nil
    /// First launch: three eggs instead of the pet (see WorldOnboarding).
    var eggs: [String]? = nil
    var onEngine: ((WorldEngine) -> Void)? = nil
    /// A friend's island (with their pet as `host`) instead of your own.
    var island: WorldMap.Island = .home
    var host: String? = nil
    /// The pet reached the sign.
    var onSign: (() -> Void)? = nil
    /// False while another island is on top: frames stop, the pet waits where it is.
    var active = true

    @State private var engine: WorldEngine?
    /// The world's stage already seen opening (-1: never), so each opening plays once.
    @AppStorage("worldStage") private var seenStage = -1
    @State private var dragging = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: scenePhase != .active || !active)) { context in
                if let engine, let img = render(engine, context.date, geo.size) {
                    Image(decorative: img, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: CGFloat(img.width) * WorldEngine.scale, height: CGFloat(img.height) * WorldEngine.scale)
                        .offset(x: -engine.shift.width, y: -engine.shift.height)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                        .clipped()
                } else {
                    Color(cgColor: WorldMap.Theme(island).grass)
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
            if engine == nil {
                let e = WorldEngine(petSheet: Self.sheetBase(look), island: island, host: host)
                if let eggs { e.showEggs(eggs) }
                engine = e
                onEngine?(e)
            }
            engine?.reduceMotion = reduceMotion
            engine?.bloom = bloom
            engine?.goalMet = goalMet
            engine?.giftsWaiting = giftsWaiting
            engine?.snacks = snacks
            engine?.feedsLeft = feedsLeft
            engine?.onMailbox = onMailbox
            engine?.onSnack = onSnack
            engine?.onDeed = onDeed
            engine?.onSign = onSign
            engine?.onStageSeen = { seenStage = $0 }
            apply(things)
        }
        .onChange(of: things) { _, w in apply(w) }
        .onChange(of: todaySteps) { _, n in
            guard let w = things else { return }
            engine?.walked = w.walked + n
            engine?.setGrowth(w.grown + Self.growth(n), stageSteps: w.stageSteps, seen: seenStage < 0 ? nil : seenStage)
        }
        .onChange(of: giftsWaiting) { _, n in engine?.giftsWaiting = n }
        .onChange(of: snacks) { _, n in engine?.snacks = n }
        .onChange(of: feedsLeft) { _, n in engine?.feedsLeft = n }
        .onChange(of: reduceMotion) { _, on in engine?.reduceMotion = on }
        .onChange(of: bloom) { _, b in engine?.bloom = b }
        .onChange(of: goalMet) { _, g in engine?.goalMet = g }
        .onChange(of: look) { _, l in engine?.pet.sheet = Self.sheetBase(l) }
        .onChange(of: scenePhase) { _, p in if p != .active { engine?.pause() } }
        .onChange(of: active) { _, on in if !on { engine?.pause() } }
        .onDisappear { engine?.pause() }
        .task(id: scenePhase) {
            // the real weather, now and every 20 minutes while it's open
            while scenePhase == .active && !Task.isCancelled {
                if let kind = await SkyReader.shared.kind() {
                    engine?.rainTarget = kind == "storm" ? 1 : kind == "rain" ? 0.4 : 0
                }
                try? await Task.sleep(for: .seconds(20 * 60))
            }
        }
    }

    private func apply(_ w: WorldThings?) {
        guard let engine, let w else { return }
        engine.growSteps = w.growSteps
        engine.pocket = w.pocket
        engine.setThings(digs: w.digs.map { (spot: $0.spot, u: $0.u, side: $0.side, item: $0.item) }, placed: w.placed, beds: w.beds)
        engine.walked = w.walked + todaySteps
        engine.setGrowth(w.grown + Self.growth(todaySteps), stageSteps: w.stageSteps, seen: seenStage < 0 ? nil : seenStage)
    }

    /// A day's steps past 15,000 count half toward the world's growth (as on the server).
    static func growth(_ steps: Double) -> Double { steps <= 15_000 ? max(0, steps) : 15_000 + (steps - 15_000) / 2 }

    private func render(_ engine: WorldEngine, _ date: Date, _ size: CGSize) -> CGImage? {
        engine.time = Self.timeOfDay(date)
        return engine.frame(at: date, size: size)
    }

    /// Morning 5–8, day until 19, night after.
    static func timeOfDay(_ date: Date) -> WorldEngine.TimeOfDay {
        let h = Calendar.current.component(.hour, from: date)
        return h >= 5 && h < 8 ? .dawn : h >= 8 && h < 19 ? .day : .night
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

/// The server's world things, as the engine takes them (built from `PetView.world`).
struct WorldThings: Equatable {
    struct Dig: Equatable { let spot: Int; let u: Double; let side: Int; let item: String }
    var digs: [Dig]
    var placed: [WorldEngine.Placed]
    var beds: [WorldEngine.Bed]
    var pocket: [String: Int]
    /// Steps since hatching, before today.
    var walked: Double
    var growSteps: Double
    /// Growth steps before today (past 15,000 a day count half), and where each stage opens.
    var grown: Double
    var stageSteps: [Double]
}
