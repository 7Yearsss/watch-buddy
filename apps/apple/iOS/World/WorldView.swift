import PulselingKit
import SwiftUI
import UIKit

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
    /// One of the four places to set things out for visitors was tapped.
    var onSpot: ((String) -> Void)? = nil
    /// False while another island is on top: frames stop, the pet waits where it is.
    var active = true
    /// The notice board was tapped (docs/design/19).
    var onBoard: (() -> Void)? = nil

    @State private var engine: WorldEngine?
    /// The world's stage already seen opening (-1: never), so each opening plays once.
    @AppStorage("worldStage") private var seenStage = -1
    /// Settings, held on the version: look at the island as it will be at a stage far off (-1: as it really is).
    @AppStorage("debug.stage") private var previewStage = -1
    @State private var dragging = false
    /// The server's things have come in once: from then on, going out and coming home are walked, not jumped.
    @State private var primed = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(cgColor: WorldMap.Theme(island, season: WorldEngine.season(.now)).grass)
            if let engine {
                WorldLayer(engine: engine, running: scenePhase == .active && active, render: Self.render)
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
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel("小世界")
        .onAppear {
            if engine == nil {
                let e = WorldEngine(petSheet: Self.sheetBase(look), island: island, host: host)
                e.density = 2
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
            engine?.onSpot = onSpot
            engine?.onBoard = onBoard
            engine?.onStageSeen = { seenStage = $0 }
            apply(things)
        }
        .onChange(of: things) { _, w in apply(w) }
        .onChange(of: todaySteps) { _, n in
            guard let w = things else { return }
            engine?.walked = w.walked + n
            engine?.setGrowth(grownSteps(w, today: n), stageSteps: w.stageSteps, seen: seenStage < 0 ? nil : seenStage)
        }
        .onChange(of: previewStage) { _, _ in
            guard let w = things else { return }
            engine?.setGrowth(grownSteps(w, today: todaySteps), stageSteps: w.stageSteps, seen: seenStage < 0 ? nil : seenStage)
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
                    engine?.snowing = kind == "snow"
                    engine?.overcast = kind != "clear"
                }
                try? await Task.sleep(for: .seconds(20 * 60))
            }
        }
    }

    private func apply(_ w: WorldThings?) {
        guard let engine, let w else { return }
        engine.needs = (w.full, w.clean, w.mood)
        if !primed {
            primed = true
            engine.setAway(w.out)
        } else if w.out != engine.away && !engine.onTheWay {
            if w.out { engine.leave() } else { engine.comeBack() }
        }
        engine.growSteps = w.growSteps
        engine.lure = w.lure
        engine.lureOpen = w.lureOpen
        engine.visitors = w.visitors
        engine.pocket = w.pocket
        engine.setThings(digs: w.digs.map { (spot: $0.spot, u: $0.u, side: $0.side, item: $0.item) }, placed: w.placed, beds: w.beds)
        engine.walked = w.walked + todaySteps
        engine.setGrowth(grownSteps(w, today: todaySteps), stageSteps: w.stageSteps, seen: seenStage < 0 ? nil : seenStage)
    }

    /// How far it has grown, or the start of the stage being looked at.
    private func grownSteps(_ w: WorldThings, today: Double) -> Double {
        if previewStage >= 0, w.stageSteps.indices.contains(previewStage) { return w.stageSteps[previewStage] }
        return w.grown + Self.growth(today)
    }

    static func growth(_ steps: Double) -> Double { WorldEngine.growth(steps) }

    private static func render(_ engine: WorldEngine, _ date: Date, _ size: CGSize) -> CGImage? {
        engine.time = engine.forcedTime ?? timeOfDay(date)
        return engine.frame(at: date, size: size)
    }

    static func timeOfDay(_ date: Date) -> WorldEngine.TimeOfDay { WorldEngine.timeOfDay(date) }
    static func sheetBase(_ look: PetFigure.Look) -> String { WorldEngine.sheetBase(look) }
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
    /// What's set out at each open place for visitors, and today's visitors so far.
    var lure: [String: [String]] = [:]
    var lureOpen: Set<String> = []
    var visitors: [WorldEngine.Visitor] = []
    /// Out working or at class; how full, clean and happy it is now (docs/design/19).
    var out = false
    var full = 80.0, clean = 80.0, mood = 80.0
}

/// The world's picture on a layer, driven by the display: each refresh draws the frame for the moment it will be on
/// screen and slides it by the part of a pixel the camera is past. SwiftUI isn't in the loop, so frames come evenly;
/// while the camera moves it asks for the display's fastest rate, at rest 60 a second.
private struct WorldLayer: UIViewRepresentable {
    let engine: WorldEngine
    let running: Bool
    let render: @MainActor (WorldEngine, Date, CGSize) -> CGImage?

    func makeUIView(context: Context) -> WorldLayerView {
        let v = WorldLayerView()
        v.engine = engine
        v.render = render
        v.running = running
        return v
    }

    func updateUIView(_ v: WorldLayerView, context: Context) {
        v.engine = engine
        v.render = render
        v.running = running
    }

    static func dismantleUIView(_ v: WorldLayerView, coordinator: ()) { v.stop() }
}

private final class WorldLayerView: UIView {
    var engine: WorldEngine?
    var render: (@MainActor (WorldEngine, Date, CGSize) -> CGImage?)?
    var running = false { didSet { if running != oldValue { relink() } } }
    private var link: CADisplayLink?
    private let picture = CALayer()
    private var fast = false

    private static let calm = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
    private static let quick = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        picture.magnificationFilter = .nearest
        picture.anchorPoint = .zero
        layer.addSublayer(picture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        relink()
    }

    private func relink() {
        let on = running && window != nil
        if on, link == nil {
            let l = CADisplayLink(target: Tick(self), selector: #selector(Tick.fire(_:)))
            l.preferredFrameRateRange = Self.calm
            fast = false
            l.add(to: .main, forMode: .common)
            link = l
        } else if !on {
            stop()
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    fileprivate func step(_ l: CADisplayLink) {
        guard let engine, let render, bounds.width > 0, bounds.height > 0 else { return }
        // The time this frame will be shown, so motion is spaced by the display, not by when the work got done.
        let date = Date(timeIntervalSinceNow: l.targetTimestamp - CACurrentMediaTime())
        guard let img = render(engine, date, bounds.size) else { return }
        if engine.camMoving != fast {
            fast = engine.camMoving
            l.preferredFrameRateRange = fast ? Self.quick : Self.calm
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = img
        picture.frame = CGRect(x: -engine.shift.width, y: -engine.shift.height,
                               width: CGFloat(img.width) * WorldEngine.scale / engine.density, height: CGFloat(img.height) * WorldEngine.scale / engine.density)
        CATransaction.commit()
    }
}

/// The display link holds its target strongly: this holds the view weakly, so the view can go.
@MainActor
private final class Tick: NSObject {
    weak var view: WorldLayerView?
    init(_ view: WorldLayerView) { self.view = view }
    @objc func fire(_ l: CADisplayLink) { view?.step(l) }
}
