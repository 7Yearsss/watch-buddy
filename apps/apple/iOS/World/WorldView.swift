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
    /// On a friend's real island (their things on the home map): nothing of yours is touched, the stage just is.
    var guest = false
    /// The pet reached the sign.
    var onSign: (() -> Void)? = nil
    /// One of the four places to set things out for visitors was tapped.
    var onSpot: ((String) -> Void)? = nil
    /// False while another island is on top: frames stop, the pet waits where it is.
    var active = true
    /// The notice board was tapped (docs/design/19).
    var onBoard: (() -> Void)? = nil
    /// The tent was tapped: the room inside (Room.swift).
    var onTent: (() -> Void)? = nil
    /// Today's training, last night's growth and the days to evolving, for its reactions (WorldEngine.Body).
    var health = WorldEngine.Body()
    /// Landmarks built, and whether each is lit today.
    var landmarks: [String: Bool] = [:]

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

    private var islandView: some View {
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
        // Over the whole screen like the world itself: inside the safe area its origin sat a status bar lower than the
        // world's, and the bubble landed on the pet's face instead of over its head.
        .overlay { if let engine { SpeechOverlay(engine: engine, running: scenePhase == .active && active).ignoresSafeArea() } }
        .onAppear {
            if engine == nil {
                let e = WorldEngine(petSheet: Self.sheetBase(look), island: island, host: host)
                e.density = 2
                e.guest = guest
                if let eggs { e.showEggs(eggs) }
                engine = e
                onEngine?(e)
            }
            engine?.reduceMotion = reduceMotion
            engine?.setBody(health)
            engine?.landmarks = landmarks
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
            engine?.onTent = onTent
            engine?.onStageSeen = guest ? nil : { seenStage = $0 }
            engine?.quiet = host != nil
            let voice = Self.sheetBase(look)
            engine?.onSpeak = { text in Babble.speak(text, seed: voice) }
            engine?.onHush = { Babble.hush() }
            engine?.onVisitorSpeak = { text, species in Babble.speak(text, seed: "wild-\(species)", volume: 0.4) }
            apply(things)
        }
    }

    var body: some View {
        islandView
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
        .onChange(of: health) { _, b in engine?.setBody(b) }
        .onChange(of: landmarks) { _, l in engine?.landmarks = l }
        .onChange(of: snacks) { _, n in engine?.snacks = n }
        .onChange(of: feedsLeft) { _, n in engine?.feedsLeft = n }
        .onChange(of: reduceMotion) { _, on in engine?.reduceMotion = on }
        .onChange(of: bloom) { _, b in engine?.bloom = b }
        .onChange(of: goalMet) { _, g in engine?.goalMet = g }
        .onChange(of: look) { _, l in engine?.pet.sheet = Self.sheetBase(l) }
        // Only leaving the app stops the sound; an alert, Control Center or a page over the world doesn't (it used to,
        // and the journal's tune never came back).
        .onChange(of: scenePhase) { _, p in
            if p == .background { engine?.pause() } else if p == .active { engine?.resumeSound() }
        }
        .onChange(of: active) { _, on in if !on { engine?.rest() } }
        .onDisappear { engine?.rest() }
        // Back from a full-screen page: the journal's tune again if the book is open.
        .onAppear { engine?.resumeSound() }
        .task(id: scenePhase) { await followWeather() }
    }

    private func followWeather() async {
            // the real weather, now and every 20 minutes while it's open
            while scenePhase == .active && !Task.isCancelled {
                if let kind = await SkyReader.shared.kind() {
                    guard !Task.isCancelled else { return }
                    let rain: Double = kind == "storm" ? 1 : kind == "rain" ? 0.4 : 0
                    engine?.rainTarget = rain
                    engine?.snowing = kind == "snow"
                    engine?.overcast = kind != "clear"
                }
                do { try await Task.sleep(for: .seconds(1200)) } catch { return }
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
        engine.setGrowth(guest ? w.grown : grownSteps(w, today: todaySteps), stageSteps: w.stageSteps, seen: guest || seenStage < 0 ? nil : seenStage)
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
    /// How long a frame's own work takes, smoothed (seconds), and when the camera last moved.
    private var cost = 0.004
    private var movedAt: CFTimeInterval = -10

    /// Evenly spaced frames look smoother than more of them that arrive unevenly, so each range is a single rate:
    /// 60 normally, 120 only while the camera moves and only while a frame's work fits well inside its 8 ms.
    /// (A wide 60–120 range with work that didn't fit made the display switch between the two while you walked.)
    private static let calm = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
    private static let quick = CAFrameRateRange(minimum: 120, maximum: 120, preferred: 120)
    /// Going to 120 needs the work under 3.8 ms; coming back needs it over 5.8 ms (so it doesn't flap between them).
    private static let toQuick = 0.0038, toCalm = 0.0058
    /// The camera still counts as moving this long after it eases to a stop (its tail is too slow to see but real).
    private static let hold = 0.6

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
        lastStamp = 0
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    // MARK: DIAGNOSTIC — frame readout for finding the home page's dropped frames. Remove before launch: everything
    // from this MARK to `record`'s closing brace, the `lastStamp = 0` line in `relink` and the `record` call in `step`.
    // Set `diagnose` to false to hide it without removing anything.

    private static let diagnose = false

    /// One second of frames: how many, how many arrived late (more than half a frame after they were due), the
    /// work each took (drawing and handing the picture over; seconds) and the worst of them.
    private struct Window { var n = 0, late = 0; var sum = 0.0, peak = 0.0 }
    private var walking = Window(), resting = Window()
    private var lastStamp: CFTimeInterval = 0
    private var windowStart: CFTimeInterval = 0
    private let readout = UILabel()

    private func record(_ l: CADisplayLink, spent: Double, moving: Bool) {
        let due = l.targetTimestamp - l.timestamp
        let gap = lastStamp > 0 ? l.timestamp - lastStamp : 0
        lastStamp = l.timestamp
        var w = moving ? walking : resting
        w.n += 1
        if gap > due * 1.5 && gap < 0.5 { w.late += 1 }
        w.sum += spent
        w.peak = max(w.peak, spent)
        if moving { walking = w } else { resting = w }

        if windowStart == 0 { windowStart = l.timestamp }
        guard l.timestamp - windowStart >= 1 else { return }
        windowStart = l.timestamp
        func line(_ name: String, _ w: Window) -> String {
            guard w.n > 0 else { return "\(name)  -" }
            return String(format: "%@ %3d fps  work avg %.1f max %.1f ms  late %d", name, w.n, w.sum / Double(w.n) * 1000, w.peak * 1000, w.late)
        }
        if readout.superview == nil {
            readout.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
            readout.textColor = .white
            readout.backgroundColor = UIColor.black.withAlphaComponent(0.55)
            readout.numberOfLines = 3
            addSubview(readout)
        }
        readout.text = "\(fast ? 120 : 60) Hz  cost \(Int(cost * 10000) / 10) ms\n" + line("walk", walking) + "\n" + line("rest", resting)
        readout.frame = CGRect(x: 8, y: (window?.safeAreaInsets.top ?? 50) + 72, width: 300, height: 38)
        walking = Window()
        resting = Window()
    }

    fileprivate func step(_ l: CADisplayLink) {
        guard let engine, let render, bounds.width > 0, bounds.height > 0 else { return }
        // The time this frame will be shown, so motion is spaced by the display, not by when the work got done.
        let began = CACurrentMediaTime()
        let date = Date(timeIntervalSinceNow: l.targetTimestamp - began)
        guard let img = render(engine, date, bounds.size) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = img
        picture.frame = CGRect(x: -engine.shift.width, y: -engine.shift.height,
                               width: CGFloat(img.width) * WorldEngine.scale / engine.density, height: CGFloat(img.height) * WorldEngine.scale / engine.density)
        CATransaction.commit()

        // the frame rate: one steady rate at a time (see `calm`), chosen from the camera and what a frame costs
        let spent = CACurrentMediaTime() - began
        cost += (spent - cost) * 0.1
        if Self.diagnose { record(l, spent: spent, moving: engine.camMoving) }
        if engine.camMoving { movedAt = began }
        let wantFast = began - movedAt < Self.hold && cost < (fast ? Self.toCalm : Self.toQuick)
        if wantFast != fast {
            fast = wantFast
            l.preferredFrameRateRange = fast ? Self.quick : Self.calm
        }
    }
}

/// The display link holds its target strongly: this holds the view weakly, so the view can go.
@MainActor
private final class Tick: NSObject {
    weak var view: WorldLayerView?
    init(_ view: WorldLayerView) { self.view = view }
    @objc func fire(_ l: CADisplayLink) { view?.step(l) }
}

/// What it says to itself, as a small paper bubble over its head that follows it about: it pops in, stays while the
/// words are read, and fades. A tap on its own bubble moves on (the next part of a long answer, or away); everywhere
/// else the world underneath still gets every touch.
private struct SpeechOverlay: View {
    let engine: WorldEngine
    /// Frames only while the world is in front (the bubble moves with the pet, so it is redrawn every frame).
    let running: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: !running)) { _ in
                if let s = engine.speech {
                    bubble(s.text, anchor: engine.speechAnchor, from: s.from, until: s.until, in: geo.size, tap: s.text == "···" ? nil : { engine.skipSpeech() })
                }
                if let s = engine.visitorSpeech, let anchor = engine.visitorSpeechAnchor {
                    bubble(s.text, anchor: anchor, from: s.from, until: s.until, in: geo.size)
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func bubble(_ text: String, anchor: CGPoint, from: Double, until: Double, in size: CGSize, tap: (() -> Void)? = nil) -> some View {
        let age = engine.t - from
        let fade = max(0, min(1, (until - engine.t) / 0.35))
        let pop = reduceMotion ? 1 : 0.8 + 0.2 * min(1, max(0, age / 0.18))
        // kept on screen: a long (wrapped, wider) bubble needs more room from the edge than a short one
        let edge = min(text.count > 12 ? 122 : 70, size.width / 2)
        let x = min(max(anchor.x, edge), size.width - edge)
        // a whole answer wraps into a few lines inside the paper, a short one keeps the paper small
        Hug(maxWidth: min(220, size.width - 60)) {
            Text(text)
                .font(.system(.footnote, design: .rounded).weight(.semibold))
                .foregroundStyle(Paper.ink)
                .multilineTextAlignment(.center)
        }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Paper.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 1.5))
            .overlay(alignment: .bottom) {
                Triangle().fill(Paper.card).frame(width: 10, height: 6).offset(x: min(max(anchor.x - x, text.count > 12 ? -90 : -16), text.count > 12 ? 90 : 16), y: 5.5)
            }
            .fixedSize()
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .onTapGesture { tap?() }
            .allowsHitTesting(tap != nil && fade > 0.99)
            .scaleEffect(pop * (reduceMotion ? 1 : 0.94 + 0.06 * fade), anchor: .bottom)
            .opacity(min(fade, min(1, age / 0.12)))
            // Its bottom edge (and the tail) sits a little above the top of the head, whatever the height.
            .frame(width: size.width, height: 160, alignment: .bottom)
            .offset(x: x - size.width / 2)
            .position(x: size.width / 2, y: anchor.y - 80 - 8)
    }

    private struct Triangle: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}

/// Text that is as wide as it needs up to `maxWidth`, then wraps, and is exactly as tall as its lines: what a bubble
/// round words wants. (A frame's maxWidth alone either fills the width or, under fixedSize, lets one long line run
/// past the bubble.)
struct Hug: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let s = subviews.first else { return .zero }
        let one = s.sizeThatFits(.unspecified)
        let width = min(one.width, maxWidth, proposal.width ?? .infinity)
        return s.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
