import CoreGraphics
import Foundation
import PulselingKit

/// Runs the small world frame by frame (docs/design/14), a port of design/mockups/world/index.html: the pet walks
/// where you tap and gets on with its own life when left alone (chases butterflies, watches the fish, naps, dances,
/// sleeps in the tent at night); a frog, a hen, butterflies and three wild ones share the island; morning, day and
/// night and the real weather change the light; today's steps open the flowers and, once the walking goal is met,
/// light the fire. On first launch three eggs wait at the camp instead of the pet. Everything is drawn into a bitmap
/// of world pixels, the way the prototype draws into its canvas; the view shows it 2 points per pixel.
@MainActor
final class WorldEngine {
    static let scale = 2.0
    enum TimeOfDay { case dawn, day, night }

    struct Emote { let kind: String; let at: Double; let until: Double }

    struct Pet {
        enum Mode { case idle, walk, sleep, nap }
        var sheet: String
        var x = 0.0, y = 0.0
        var target: (x: Double, y: Double)?
        var mode = Mode.idle
        var face = 1.0
        var t = 0.0
        var hop = 0.0, hopMax = 1.0, land = 0.0
        var idle = 0.0, busy = 0.0, wake = 0.0, nap = 0.0, dance = 0.0
        var taps: [Double] = []
        var emote: Emote?
        var lastPrint = (x: 0.0, y: 0.0), side = 1.0, lastStep = 0.0
        var unborn = false
    }

    struct Critter {
        let name: String
        var x, y, hx, hy, tx, ty: Double
        var face = 1.0, hop = 0.0, t = 0.0, react = -9.0
        var emote: Emote?
    }

    struct Frog {
        var x, y: Double
        var z = 0.0, face = -1.0, t = 0.0, next = 3.0
        var jump: (x0: Double, y0: Double, x1: Double, y1: Double, t: Double, d: Double, dive: Bool)?
        var hidden = false, wet = false
    }

    struct Hen {
        var x, y, tx, ty: Double
        var face = 1.0, t = 0.0, next = 2.0, peck = 0.0, flee = 0.0
    }

    struct Fly {
        var x, y, tx, ty: Double
        var z = 12.0, t: Double
        let colors: (CGColor, CGColor)
        var flee = 0.0
    }

    struct Egg {
        let type: String
        var x, y: Double
        let home: Double
        var hop = 0.0, wob = 0.0, cracks = 0, alpha = 1.0, t: Double
        var leaving = false, shaking = false
    }

    private struct Effect {
        enum Kind { case dust, ring, smallRing, drop, heart, note, spark, leaf, smoke, fish, shell, flight, rise, fall, dirt, steam, up }
        let kind: Kind
        var x: Double, y: Double
        var vx = 0.0, vy = 0.0
        var x1 = 0.0, y1 = 0.0
        var t = 0.0
        let d: Double
        /// `.flight`, `.rise`, `.fall`: the picture (arcs from (x, y) to (x1, y1); jumps out of the ground; drops in).
        var item: String?
        var started = false
        var start: (() -> Void)?
        var then: (() -> Void)?
    }

    /// A mound to dig, a thing put down, a vegetable bed (docs/design/14, "捡和摆", "菜园").
    struct Mound: Equatable { let spot: Int; let x: Double; let y: Double; let u: Double; let item: String }
    struct Placed: Equatable { let id: Int; let item: String; let x: Double; let y: Double }
    /// `seed`: picking it brings a seed too (docs/design/46).
    struct Bed: Equatable { var crop: String?; var at: Double; var seed = false }
    /// Something done in the world that the server keeps.
    enum Deed: Equatable {
        case dig(spot: Int), pickup(id: Int), plant(bed: Int), harvest(bed: Int)
        case place(item: String, x: Double, y: Double), eat(item: String)
        /// Stroked, or splashed about in the pond (docs/design/19): sent at most every so often.
        case stroke, bathe
    }

    // MARK: what's set from outside

    /// Someone did something the server keeps (the engine has played it already).
    var onDeed: ((Deed) -> Void)?
    /// What's in the pocket (item → count): what it can plant and put down.
    var pocket: [String: Int] = [:]
    /// Steps since hatching, today's included: the beds grow with them.
    var walked = 0.0 { didSet { updateBeds(pop: true) } }
    var growSteps = 1500.0
    private(set) var mounds: [Mound] = []
    private(set) var placed: [Placed] = []
    private(set) var beds: [Bed] = []
    private var bedStage: [Int] = []
    private var bedShake: [Double] = []
    private var bedPop: [Double] = []
    private var placedBorn: [Int: Double] = [:]

    // MARK: growing (docs/design/14, "世界怎么长大")

    private struct Extra {
        enum Kind { case overgrowth, lamp, bloom, fruitTree, line, lily, boat }
        let kind: Kind
        let x: Double, y: Double
        /// overgrowth: which bush; bloom: the nature tile column (-1: the swaying daisy).
        var v = 0.0
        var phase = 0.0
        /// overgrowth: the stage that clears it.
        var until = 0
        var shake = 0.0
        /// When it popped in (a pop when the stage opens).
        var pop = -9.0
    }

    private var extras: [Extra] = []
    /// The stage the world shows; it moves up through the openings.
    private(set) var stage = 0
    private var stageSteps: [Double] = [0, 20_000, 50_000, 95_000, 160_000, 260_000, 410_000, 640_000]
    private var builtStage: Int?
    /// When the dock's planks started going down (stage 7), and how long the line stays in the water.
    private var dockPop = -9.0
    private var fishUntil = 0.0
    private var opening: (queue: [WorldMap.Opening], target: Int)?
    private var camTween: (fx: Double, fy: Double, tx: Double, ty: Double, t: Double, d: Double)?
    private var tentPop = -9.0
    /// A stage has opened in front of the player (keep it, so it isn't played again).
    var onStageSeen: ((Int) -> Void)?

    /// Growth so far (today's included) and the stage already seen (nil the first time: no opening, just show it).
    func setGrowth(_ grown: Double, stageSteps steps: [Double], seen: Int?) {
        if !steps.isEmpty { stageSteps = steps }
        let target = stageSteps.lastIndex { grown >= $0 } ?? 0
        if builtStage == nil {
            stage = min(seen ?? target, target)
            rebuildExtras()
            if seen == nil { onStageSeen?(target) }
        }
        if target > stage && opening == nil && !pet.unborn && eggPhase == .none { open(upTo: target) }
    }

    private func rebuildExtras(popping: Int? = nil) {
        builtStage = stage
        map.apply(stage: stage)
        if popping == 7 { dockPop = t }
        var out: [Extra] = []
        var r = Seeded(4 * 977 + 13 + 99)
        for o in WorldMap.openings {
            if stage >= o.stage {
                out += build(o.stage, popAt: o.stage == popping ? t : nil, focus: o.focus)
            } else if let rc = o.rect {
                // still overgrown
                for j in 0..<3 {
                    for i in 0..<3 {
                        let x = rc.x + 10 + Double(i) * (rc.w - 20) / 2 + Double(Int(r.next() * 6 - 3))
                        let y = rc.y + 12 + Double(j) * (rc.h - 18) / 2 + Double(Int(r.next() * 4))
                        out.append(Extra(kind: .overgrowth, x: x, y: y, v: 0.3 + r.next() * 0.4, until: o.stage))
                    }
                }
            }
        }
        extras = out
    }

    private func build(_ n: Int, popAt: Double?, focus: (x: Double, y: Double)) -> [Extra] {
        var out: [Extra] = []
        switch n {
        case 2:
            for (i, u) in [0.18, 0.4, 0.62].enumerated() {
                let p = map.pathAt(u)
                out.append(Extra(kind: .lamp, x: (p.x + (i % 2 == 1 ? -19 : 19)).rounded(), y: (p.y + 6).rounded(), phase: Double(i) * 0.25))
            }
        case 5:
            var r = Seeded(55)
            for j in 0..<4 {
                for i in 0..<6 {
                    let x = 176 + Double(i * 14 + (j % 2) * 7) + Double(Int(r.next() * 4 - 2)), y = 392 + Double(j * 13) + Double(Int(r.next() * 3))
                    let k = Int(r.next() * 5)
                    out.append(Extra(kind: .bloom, x: x, y: y, v: Double([0, 1, 3, 6, -1][k]), phase: r.next() * 4))
                }
            }
        case 4:
            for (i, p) in [(24.0, 340.0), (40.0, 352.0), (78.0, 346.0)].enumerated() { out.append(Extra(kind: .lily, x: p.0, y: p.1, phase: Double(i) * 1.7)) }
        case 7:
            out.append(Extra(kind: .boat, x: 24, y: 322))
        case 6:
            out.append(Extra(kind: .fruitTree, x: 24, y: 258))
            out.append(Extra(kind: .fruitTree, x: 78, y: 246))
            out.append(Extra(kind: .line, x: 52, y: 284))
        default: break
        }
        if let popAt {
            for i in out.indices {
                out[i].pop = popAt + (out[i].kind == .lamp ? out[i].phase : 0) + (out[i].kind == .bloom ? hypot(out[i].x - focus.x, out[i].y - focus.y) / 140 : 0)
            }
        }
        return out
    }

    /// Each stage between here and `target` opens in turn: the camera goes there, the bushes shiver and scatter, the
    /// new things pop in, the pet runs over and twirls. Then the camera goes back to following it.
    private func open(upTo target: Int) {
        opening = (WorldMap.openings.filter { $0.stage > stage && $0.stage <= target }, target)
        pet.target = nil
        if pet.mode == .sleep || pet.mode == .nap { pet.mode = .idle; pet.emote = nil }
        pet.busy = 99
        glide = nil
        after(0.6) { [weak self] in self?.openNext() }
    }

    private func openNext() {
        guard var o = opening else { return }
        guard let next = o.queue.first else {
            stage = o.target
            if builtStage != stage { rebuildExtras() }
            opening = nil
            pet.busy = 0
            follow = true
            onStageSeen?(stage)
            return
        }
        o.queue.removeFirst()
        opening = o
        let f = next.focus
        follow = false
        camTween = (cam.x, cam.y, clampX(f.x - Double(viewW) / 2), clampY(f.y - Double(viewH) * 0.55), 0, reduceMotion ? 0.01 : 0.9)
        after(1.0) { [weak self] in
            guard let self else { return }
            let blocking = self.extras.indices.filter { self.extras[$0].kind == .overgrowth && self.extras[$0].until == next.stage }
            if !blocking.isEmpty {
                for i in blocking { self.extras[i].shake = 1 }
                self.sound.play("rustle", volume: 0.5)
            }
            self.after(blocking.isEmpty ? 0 : 0.55) { [weak self] in
                guard let self else { return }
                for i in blocking {
                    let e = self.extras[i]
                    self.leaves(e.x, e.y - 8)
                    if i % 2 == 0 { for q in 0..<4 { self.effects.append(Effect(kind: .dirt, x: e.x, y: e.y - 4, vx: (Double(q) - 1.5) * 18, vy: -30 - Double(q) * 6, d: 0.5)) } }
                }
                if !blocking.isEmpty { self.sound.play("pop", volume: 0.4) }
                if next.stage == 3 {
                    self.effects.append(Effect(kind: .smoke, x: self.map.tent.x, y: self.map.tent.y - 6, d: 0.6))
                    self.sound.play("swoosh", volume: 0.4)
                }
                self.after(next.stage == 3 ? 0.3 : 0.25) { [weak self] in
                    guard let self else { return }
                    self.stage = next.stage
                    self.rebuildExtras(popping: next.stage)
                    if next.stage == 3 { self.tentPop = self.t }
                    if next.stage == 1 { for i in self.bedPop.indices { self.bedPop[i] = self.t + hypot(self.map.beds[i].x - f.x, self.map.beds[i].y - f.y) / 140 } }
                    self.burst(f.x, f.y - 20, 4, .spark)
                    self.sound.play("reveal", volume: 0.5)
                    if next.stage == 4 {
                        // the water has come in: rings spread across it
                        let P = self.map.pond
                        for k in 0..<5 { self.effects.append(Effect(kind: .ring, x: P.cx + Double(k - 2) * 16, y: P.cy + (k % 2 == 0 ? -8 : 9), t: -Double(k) * 0.12, d: 0.9)) }
                        self.sound.play("splash", volume: 0.35)
                    }
                    self.after(0.7) { [weak self] in
                        guard let self else { return }
                        self.pet.busy = 0
                        self.walk(to: f.x + (self.pet.x < f.x ? -22 : 22), f.y + (next.stage == 3 ? 26 : 18)) { [weak self] in
                            guard let self else { return }
                            self.pet.busy = 99
                            self.hop(1.2)
                            self.emote("star", 1.2)
                            self.sound.play("yay", volume: 0.4)
                            for k in 1...4 { self.after(0.14 * Double(k)) { [weak self] in self?.pet.face *= -1 } }
                            self.after(1.2) { [weak self] in self?.openNext() }
                        }
                        self.follow = false
                    }
                }
            }
        }
    }

    /// The server's world: today's undug mounds (where along the path, which side), what's put down, the beds.
    func setThings(digs: [(spot: Int, u: Double, side: Int, item: String)], placed: [Placed], beds: [Bed]) {
        mounds = digs.map { d in
            let p = map.pathAt(d.u)
            var x = p.x + Double(d.side) * 19
            if map.pond.contains(x, p.y + 4) { x = p.x - Double(d.side) * 19 }
            return Mound(spot: d.spot, x: max(10, min(map.width - 10, x)).rounded(), y: (p.y + 4).rounded(), u: d.u, item: d.item)
        }
        for p in placed where !self.placed.contains(where: { $0.id == p.id }) && self.placed.contains(where: { $0.id < 0 && $0.item == p.item }) {
            placedBorn[p.id] = placedBorn[-1] ?? t  // the one just put down keeps its bounce
        }
        self.placed = placed
        let wasEmpty = self.beds.isEmpty
        self.beds = beds
        if bedShake.count != beds.count { bedShake = Array(repeating: 0, count: beds.count); bedPop = Array(repeating: -9, count: beds.count) }
        updateBeds(pop: !wasEmpty)
    }

    /// Mounds show up along the stretch of path today's steps have opened (and a little way in, first thing).
    private var openMounds: [Mound] { mounds.filter { $0.u <= max(bloom, 0.12) + 0.02 } }

    private func stage(_ b: Bed) -> Int {
        guard b.crop != nil else { return -1 }
        let g = (walked - b.at) / max(1, growSteps)
        return g >= 1 ? 3 : g >= 2.0 / 3 ? 2 : g >= 1.0 / 3 ? 1 : 0
    }

    /// Crops move on to their next look as the steps come in; a ripe one twinkles.
    private func updateBeds(pop: Bool) {
        let now = beds.map(stage)
        defer { bedStage = now }
        guard pop, bedStage.count == now.count else { return }
        for i in now.indices where now[i] > bedStage[i] && bedStage[i] >= 0 {
            bedPop[i] = t
            if now[i] == 3 { burst(map.beds[i].x, map.beds[i].y - 16, 2, .spark); sound.play("pop", volume: 0.3) }
        }
    }

    /// Friends' gifts waiting: the mailbox flag is up and a letter bobs over it.
    var giftsWaiting = 0
    /// Snacks saved from the watch game sit on the picnic cloth; `feedsLeft` is how many it may still eat today.
    var snacks = 0
    var feedsLeft = 0
    /// The pet has opened the mailbox: unwrap the gifts.
    var onMailbox: (() -> Void)?
    /// The pet has taken a snack from the basket.
    var onSnack: (() -> Void)?
    /// The watch's window: things put down and the garden are looked at, not handled (that stays on the phone).
    var lookOnly = false
    var pondLanding: String?
    var companion: CompanionDay?
    private var strokeSequence = 0
    private var greetedDay = ""
    /// The pet has reached the sign: at home it leads to a friend's island, on a visit back home.
    var onSign: (() -> Void)?
    /// The notice board was tapped (the pet has walked up to it).
    var onBoard: (() -> Void)?
    /// The tent was tapped (the pet has walked up to its door): the room inside opens (docs/design/28).
    var onTent: (() -> Void)?
    /// The first day (docs/design/20): what it's showing you next. A twinkle over it now and then, and it trots over
    /// once and looks (or, for itself, hops and wants a stroke).
    enum Guide: Equatable { case pet, pond, board }
    var guide: Guide? {
        didSet { if guide != oldValue { nextGuide = t + 0.8; guideWalked = false } }
    }
    private var nextGuide = 0.0, guideWalked = false
    /// Full, clean and happy, 0–100 (docs/design/19): they only change how it looks.
    var needs: (full: Double, clean: Double, mood: Double) = (80, 80, 80)

    /// Landmarks built (docs/design/39 §3) and whether the body lit each today. Home island only.
    var landmarks: [String: Bool] = [:]

    /// The body today (docs/design/39 §1.1, §1.6): the training stimulus zone (0 warm-up, 1 effective, 2 enough,
    /// 3 over), whether last night made it stronger (shown once), and days until it can evolve.
    struct Body: Equatable {
        var zone = 0; var grew = false; var evolveIn: Int? = nil
        /// Body weather (§5.2): 0 clear, 1 mist, 2 drizzle, 3 blanket; drawn as its own little cloud, not the sky's.
        var weather = 0
        /// After strength yesterday (§5.3): a plaster on it till the evening.
        var plaster = false
        /// After a day over the line: the hot spring is out, and in the evening it soaks.
        var spring = false
        /// Resting (§5.1): a sign on the tent, and it naps there now and then.
        var resting = false
        /// This winter's snowman (§6.1): 0 none, 1 a snowman, 2 with a scarf, 3 with a little one.
        var snow = 0
        /// The shared lighthouse this week (§6.3): how far to its target (0–1), and whether everyone lit it.
        var beacon = 0.0
        var beaconLit = false
        /// Yesterday's strongest echo when it stood out (docs/design/49 §C1): motes of its colour rise round it all day.
        var aura: String? = nil
    }
    private(set) var body = Body()
    private var bodyPrimed = false
    private var grewShown = false
    private var nextBodyFx = 4.0
    /// When it last went in to rest after too much training.
    private var restedAt = -9999.0

    /// Crossing into a zone gets one reaction, all glad: a hop and sparks at effective, a stretch at enough. Over
    /// earns nothing more, and in the evening it goes in to rest. The first value only sets the scene.
    func setBody(_ b: Body) {
        let old = body
        body = b
        defer { bodyPrimed = true }
        guard !pet.unborn, !away else { return }
        if bodyPrimed && b.zone > old.zone && pet.mode != .sleep {
            if pet.mode == .nap { pet.mode = .idle }
            switch b.zone {
            case 1:
                hop(0.7)
                emote("star", 1.2)
                burst(pet.x, pet.y - 40, 3, .spark)
            case 2:
                pet.dance = 0.84
                emote("heart", 1.4)
                burst(pet.x, pet.y - 40, 5, .spark)
                sound.play("yay", volume: 0.3)
            default: break
            }
        }
        if b.grew && !grewShown {
            grewShown = true
            after(1.2) { [weak self] in
                guard let self, !self.away, self.pet.mode != .sleep else { return }
                self.hop(1.0)
                self.effects.append(Effect(kind: .up, x: self.pet.x, y: self.pet.y - 44, vy: -14, d: 1.6))
                self.burst(self.pet.x, self.pet.y - 40, 4, .spark)
                self.sound.play("yay", volume: 0.35)
            }
        }
    }

    /// Now and then: steam off it once the training counts; a glint when evolving is three days off or less (in the
    /// tent at night, the tent glints); after too much, in the evening, it walks in to rest (a tap brings it out).
    private func updateBody(_ dt: Double) {
        nextBodyFx -= dt
        guard nextBodyFx <= 0 else { return }
        nextBodyFx = 3 + Double.random(in: 0..<3)
        if !reduceMotion, body.zone >= 1, pet.mode == .idle || pet.mode == .walk {
            effects.append(Effect(kind: .steam, x: pet.x + Double.random(in: -6...6), y: pet.y - 30, vy: -10, d: 1.4))
        }
        if !reduceMotion, let d = body.evolveIn, d > 0, d <= 3 {
            if pet.mode == .sleep {
                for i in 0..<(d == 1 ? 2 : 1) {
                    effects.append(Effect(kind: .spark, x: map.tent.x + Double.random(in: -14...14), y: map.tent.y - Double.random(in: 4...20), vy: -6, t: -Double(i) * 0.4, d: 0.9))
                }
            } else if Double.random(in: 0..<1) < (d == 1 ? 0.8 : 0.4) {
                effects.append(Effect(kind: .spark, x: pet.x + Double.random(in: -10...10), y: pet.y - Double.random(in: 10...36), vy: -6, d: 0.9))
            }
        }
        let hour = Calendar.current.component(.hour, from: .now)
        if !reduceMotion, body.spring, map.island == .home, !guest {
            effects.append(Effect(kind: .steam, x: WorldMap.springSpot.x + Double.random(in: -10...10), y: WorldMap.springSpot.y - 6, vy: -8, d: 1.6))
        }
        // The evening soak after a day over the line, in place of the nap in the tent.
        if body.spring, map.island == .home, hour >= 18, pet.mode == .idle, pet.target == nil, route.isEmpty, opening == nil, t - restedAt > 900 {
            restedAt = t
            walk(to: WorldMap.springSpot.x, WorldMap.springSpot.y) { [weak self] in
                guard let self else { return }
                self.pet.mode = .nap
                self.pet.nap = 240
                self.emote("heart", 1.4)
            }
            return
        }
        // Resting: in the tent for a lie-down every so often, any time of day.
        if body.resting, pet.mode == .idle, pet.target == nil, route.isEmpty, opening == nil, t - restedAt > 600 {
            restedAt = t
            walk(to: map.tent.x, map.tent.y + 12) { [weak self] in
                guard let self else { return }
                self.pet.mode = .nap
                self.pet.nap = 180
            }
            return
        }
        if body.zone >= 3, hour >= 18, pet.mode == .idle, pet.target == nil, route.isEmpty, opening == nil, t - restedAt > 900 {
            restedAt = t
            walk(to: map.tent.x, map.tent.y + 12) { [weak self] in
                guard let self else { return }
                self.pet.mode = .nap
                self.pet.nap = 240
            }
        }
    }
    /// Out working or at class: not on the island.
    private(set) var away = false
    private var route: [(x: Double, y: Double)] = []
    private var lastStroke = -999.0, lastBath = -999.0, nextNeed = 6.0
    /// What it says to itself (docs/design/28): the words, when they came and when they fade. `onSpeak` lets the phone
    /// give them a voice; `quiet` keeps a visited island's pet from muttering.
    private(set) var speech: (text: String, from: Double, until: Double)?
    /// The rest of a long answer, a bubble at a time after the one showing.
    private var speechQueue: [String] = []
    var onSpeak: ((String) -> Void)?
    /// Its bubble was waved away: the voice stops too.
    var onHush: (() -> Void)?
    /// A visitor's line: the words, where its head is (world points), and when it came and fades. `onVisitorSpeak`
    /// gets the words and the visitor's species, for its own voice.
    private(set) var visitorSpeech: (text: String, x: Double, y: Double, from: Double, until: Double)?
    var onVisitorSpeak: ((String, String) -> Void)?
    /// Where, in points on the screen, a visitor's bubble hangs from.
    var visitorSpeechAnchor: CGPoint? {
        guard let s = visitorSpeech else { return nil }
        return CGPoint(x: (s.x - cam.x) * Self.scale, y: (s.y - cam.y) * Self.scale)
    }
    var quiet = false
    private var nextMurmur = 40.0
    /// One of the four places to set things out was tapped (fire, pond, garden, rock).
    var onSpot: ((String) -> Void)?
    /// What's set out at each open place, and today's visitors so far (worked out on the phone by the rules engine).
    var lure: [String: [String]] = [:]
    var lureOpen: Set<String> = []
    var visitors: [Visitor] = [] {
        didSet { for v in visitors where visitorBorn[v.key] == nil { visitorBorn[v.key] = t } }
    }
    struct Visitor: Equatable {
        let species: String, spot: String, shiny: Bool, index: Int
        var key: String { "\(spot)-\(index)-\(species)" }
    }
    private var visitorBorn: [String: Double] = [:]
    /// On a friend's island: their mailbox takes a letter from your pet instead of opening (`giftsWaiting` 1: today's letter not sent yet).
    var visiting: Bool { map.island != .home || guest }
    /// A friend's own island, drawn from their things on the home map: everything as on a visit.
    var guest = false

    private(set) var map: WorldMap
    var pet: Pet
    /// 0…1: how far up the path today's flowers have opened.
    var bloom = 0.0
    /// Today's walking goal is met: the fire burns, the tent glows warmer at night.
    var goalMet = false
    var reduceMotion = false
    /// How hard it's raining (0 dry, 0.4 drizzle, 1 downpour), from the real weather.
    var rainTarget = 0.0 {
        didSet {
            let was = oldValue > 0, now = rainTarget > 0
            guard was != now, pet.mode != .sleep, !pet.unborn else { return }
            if now { pet.target = nil; hop(0.8); emote("star", 1.4) } else { emote("q", 1.2) }
            if !now && rain > 0.25 { rainbow = 1 }
        }
    }
    /// First launch: the camp at night until the egg hatches, whatever the clock says (then the real time comes back
    /// as a sunrise).
    var forcedTime: TimeOfDay?
    /// 0…1: how dark it is. Follows `time`, easing, so night turning to day is a sunrise rather than a cut.
    private var dark = 0.0
    var time = TimeOfDay.day {
        didSet {
            if time == .night { moon = Self.moon(.now) }
            guard time != oldValue, !pet.unborn else { return }
            if time == .night { goToBed() } else if pet.mode == .sleep { wakeUp() }
        }
    }
    /// The real weather says it's snowing: flakes drift down over the island, in any season.
    var snowing = false
    /// The real sky is covered (cloud, rain, snow): no moon in the pond.
    var overcast = false
    let sound = WorldSound()
    /// First launch: an egg was picked (its type).
    var onEggPicked: ((String) -> Void)?
    /// First launch: the pet is out.
    var onHatched: (() -> Void)?

    // MARK: inside

    private(set) var t = 0.0
    private var cam = (x: 0.0, y: 0.0)
    /// The camera moved this frame (the view asks the display for more frames while it does).
    private(set) var camMoving = false
    private var camWas = (x: 0.0, y: 0.0)
    private var follow = true
    private var glide: (vx: Double, vy: Double)?
    private var pan: (x: Double, y: Double)?
    private var marker: (x: Double, y: Double, t: Double)?
    private var prints: [(x: Double, y: Double, t: Double)] = []
    private var effects: [Effect] = []
    private var shake: [Int: Double] = [:]
    private var onArrive: (() -> Void)?
    private var timers: [(at: Double, run: () -> Void)] = []
    private var wilds: [Critter]
    private var frog: Frog
    private var hen: Hen
    private var flies: [Fly]
    private var eggs: [Egg] = []
    private var eggPhase = EggPhase.none
    private enum EggPhase { case none, pick, settle, wait, crack, hatching }
    /// The pet's sheets once the egg is ready to open (set when the server has hatched it).
    private var hatchSheet: String?
    private var eggKnock = 0.0
    private var flash = 0.0
    private var rain = 0.0, rainLevel = 0.0, rainRun = 0.0, rainbow = 0.0
    private var snow = 0.0
    /// Tonight's moon (phase 0…7, how lit), for its reflection in the pond and how light the night is.
    private var moon = WorldEngine.moon(.now)
    private var nextDrift = 3.0
    private var nextBird = 6.0
    private var soundClock = 0.0
    private var last: Date?
    private var canvas: PixelCanvas?
    private var viewW = 0, viewH = 0
    private var cloudShadow: CGImage?

    /// `host` is the friend's pet sheet when visiting their island.
    init(petSheet: String, island: WorldMap.Island = .home, host: String? = nil) {
        let map = WorldMap(island, season: Self.season(.now))
        self.map = map
        pet = Pet(sheet: petSheet)
        pet.x = map.entry.x
        pet.y = map.entry.y
        wilds = map.wilds.map { Critter(name: $0.name, x: $0.x, y: $0.y, hx: $0.x, hy: $0.y, tx: $0.x, ty: $0.y, t: Double.random(in: 0..<5)) }
        if let host {
            let h = map.hostHome
            wilds.append(Critter(name: "\(host)-idle", x: h.x, y: h.y, hx: h.x, hy: h.y, tx: h.x, ty: h.y, face: -1))
        }
        let spot = map.frogSpots[0]
        frog = Frog(x: spot.x, y: spot.y)
        let henAt = map.henHome ?? (-99, -99)
        hen = Hen(x: henAt.x - 10, y: henAt.y - 6, tx: henAt.x - 10, ty: henAt.y - 6)
        let colors: [(String, String)] = [("#ffd166", "#ffb23a"), ("#ffffff", "#c9d6ff"), ("#ff8fb1", "#e0577a")]
        flies = (0..<3).map { i in
            let x = 40 + Double.random(in: 0..<180), y = 220 + Double.random(in: 0..<280)
            return Fly(x: x, y: y, tx: x, ty: y, t: Double.random(in: 0..<9), colors: (.hex(colors[i].0), .hex(colors[i].1)))
        }
    }

    // MARK: size and camera

    private func resize(_ size: CGSize) {
        let w = Int((size.width / Self.scale).rounded(.up)), h = Int((size.height / Self.scale).rounded(.up))
        guard w > 0, h > 0, w != viewW || h != viewH else { return }
        let first = viewW == 0
        viewW = w
        viewH = h
        // one pixel to spare on each axis, so the picture can slide by part of a pixel (see `shift`)
        canvas = PixelCanvas(width: w + 1, height: h + 1, density: density)
        if first { snapCamera() }
    }

    private func clampX(_ x: Double) -> Double { max(0, min(map.width - Double(viewW), x)) }
    private func clampY(_ y: Double) -> Double { max(0, min(map.height - Double(viewH), y)) }
    /// The camera's whole pixel: the picture is drawn from here.
    private var camPixel: (x: Double, y: Double) { ((cam.x * density).rounded(.down) / density, (cam.y * density).rounded(.down) / density) }
    /// Bitmap pixels per world pixel (PixelCanvas): the phone draws at 2, so what moves glides a point at a time.
    var density = 1.0

    /// How far, in points, to slide the picture up and left: the part of a pixel the camera is past `camPixel`.
    /// Drawing at whole pixels and sliding the result keeps the view gliding instead of stepping 2 pt at a time.
    var shift: CGSize {
        CGSize(width: (cam.x - camPixel.x) * Self.scale, height: (cam.y - camPixel.y) * Self.scale)
    }

    private func snapCamera() { cam = (clampX(pet.x - Double(viewW) / 2), clampY(pet.y - Double(viewH) * 0.58)) }

    // MARK: touch

    func touchDown() { glide = nil }

    /// Back to following the pet (the watch's crown let go): the camera eases back to it.
    func recenter() {
        pan = nil
        glide = nil
        follow = true
    }

    /// A drag of `translation` points so far.
    func drag(_ translation: CGSize) {
        if pan == nil { pan = (cam.x, cam.y); follow = false }
        guard let p = pan else { return }
        cam = (clampX(p.x - translation.width / Self.scale), clampY(p.y - translation.height / Self.scale))
    }

    /// The drag let go at `velocity` points per second: the view keeps sliding and slows down.
    func endDrag(velocity: CGSize) {
        pan = nil
        if !reduceMotion { glide = (-velocity.width / Self.scale, -velocity.height / Self.scale) }
    }

    func tap(at point: CGPoint) {
        let x = point.x / Self.scale + cam.x, y = point.y / Self.scale + cam.y
        if eggPhase != .none { tapEgg(x, y); return }
        if opening != nil { return }
        if pet.mode == .sleep { wakeUp(); return }
        if pet.mode == .nap && hitsPet(x, y) { pet.mode = .idle; emote("bang", 0.8); hop(0.7); return }
        for spot in lureOpen.sorted() {
            guard let p = map.lureSpot(spot), abs(x - p.x) < 18, y > p.y - 24, y < p.y + 8 else { continue }
            sound.play("pop", volume: 0.25)
            onSpot?(spot)
            return
        }
        // Out: only the board answers (to see how long it'll be, or to call it back).
        if away || !route.isEmpty {
            if let i = thing(at: x, y), map.things[i].kind == .board { touchThing(i) }
            return
        }
        if !frog.hidden && abs(x - frog.x) < 12 && y > frog.y - 18 && y < frog.y + 5 { spookFrog(tapped: true); faceToward(frog.x); emote("bang", 0.8); return }
        if map.henHome != nil && abs(x - hen.x) < 12 && y > hen.y - 18 && y < hen.y + 5 { spookHen(); faceToward(hen.x); emote("bang", 0.8); return }
        if let i = flies.firstIndex(where: { abs(x - $0.x) < 9 && abs(y - ($0.y - $0.z)) < 9 }) {
            flies[i].flee = 1.4
            flies[i].tx = flies[i].x + (flies[i].x < pet.x ? -60 : 60)
            flies[i].ty = flies[i].y - 30
            emote("bang", 0.9); faceToward(flies[i].x); sound.play("chirp", volume: 0.4, rate: 1.15)
            return
        }
        if let i = wilds.firstIndex(where: { abs(x - $0.x) < 15 && y > $0.y - 30 && y < $0.y + 4 }) {
            let m = wilds[i]
            walk(to: m.x + (pet.x < m.x ? -26 : 26), m.y + 2) { [weak self] in
                guard let self else { return }
                self.faceToward(self.wilds[i].x)
                self.wilds[i].face = -self.pet.face
                self.wilds[i].hop = 1
                self.wilds[i].emote = Emote(kind: ["note", "heart", "star"].randomElement()!, at: self.t, until: self.t + 1.3)
                self.hop(0.8)
                self.sound.play("chirp", volume: 0.4, rate: 1.15)
            }
            return
        }
        if hitsPet(x, y) { faceToward(x); petPet(); return }
        if let m = openMounds.first(where: { abs(x - $0.x) < 13 && abs(y - $0.y + 3) < 12 }) {
            walk(to: m.x + (pet.x < m.x ? -14 : 14), m.y + 2) { [weak self] in self?.faceToward(m.x); self?.dig(m) }
            return
        }
        if !lookOnly, let p = placed.first(where: { abs(x - $0.x) < 11 && y > $0.y - 18 && y < $0.y + 5 }) {
            walk(to: p.x + (pet.x < p.x ? -14 : 14), p.y + 2) { [weak self] in self?.faceToward(p.x); self?.pickUp(p) }
            return
        }
        if let i = extras.indices.reversed().first(where: { extraHit(extras[$0], x, y) }) {
            extras[i].shake = 1
            let e = extras[i]
            switch e.kind {
            case .overgrowth, .fruitTree: leaves(e.x, e.y - (e.kind == .fruitTree ? 36 : 10)); sound.play("rustle", volume: 0.45)
            case .lamp, .line: sound.play("tap", volume: 0.35)
            case .bloom: walk(to: e.x, e.y + 4)
            case .lily, .boat: break  // flat on the water: a tap on it is a tap on the ground (never gets here)
            }
            return
        }
        if !lookOnly, stage >= 1, !beds.isEmpty, let i = map.beds.indices.first(where: { abs(x - map.beds[$0].x) < 9 && y > map.beds[$0].y - 16 && y < map.beds[$0].y + 6 }), i < beds.count {
            let b = map.beds[i]
            walk(to: b.x + (pet.x < b.x ? -14 : 14), b.y + 4) { [weak self] in self?.faceToward(b.x); self?.tend(i) }
            return
        }
        if let i = thing(at: x, y) { touchThing(i); return }
        if away { return }
        walk(to: x, y)
        marker = (x, y, 0)
        sound.play("tap", volume: 0.35)
    }

    private func hitsPet(_ x: Double, _ y: Double) -> Bool { !pet.unborn && !away && abs(x - pet.x) < 16 && y > pet.y - 34 && y < pet.y + 4 }

    private func thing(at x: Double, _ y: Double) -> Int? {
        let order = map.things.indices.sorted { map.things[$0].y > map.things[$1].y }
        for i in order {
            let e = map.things[i]
            let b: (Double, Double, Double) = switch e.kind {
            case .bush: (9, 14, 3)
            case .rock: (8, 13, 3)
            case .mush: (6, 13, 2)
            case .tent: (24, 44, 4)
            case .mailbox: (8, 30, 3)
            case .basket: (16, 20, 8)
            case .sign: (8, 30, 4)
            case .board: (24, 36, 4)
            case .tree: e.big ? (20, 46, 3) : (14, 30, 3)
            case .fire: (14, 14, 6)
            }
            // at least a 44 pt target
            if abs(x - e.x) < max(12, b.0 + 3), y > e.y - b.1 - 6, y < e.y + b.2 + 6 { return i }
        }
        return nil
    }

    private func touchThing(_ i: Int) {
        let e = map.things[i]
        shake[i] = 1
        switch e.kind {
        case .tree: leaves(e.x, e.y - (e.big ? 36 : 22)); sound.play("rustle", volume: 0.45)
        case .bush: leaves(e.x, e.y - 10); sound.play("rustle", volume: 0.45)
        case .rock, .mush: sound.play("boop", volume: 0.35)
        case .mailbox: walk(to: e.x - 18, e.y + 6) { [weak self] in self?.openMailbox(i) }
        case .basket: walk(to: e.x + 20, e.y + 4) { [weak self] in self?.eatFromBasket(i) }
        case .sign:
            sound.play("swoosh", volume: 0.35)
            walk(to: e.x + (e.back ? 14 : -14), e.y + 6) { [weak self] in
                guard let self else { return }
                self.faceToward(e.x)
                self.hop(0.6)
                self.after(0.35) { [weak self] in self?.onSign?() }
            }
        case .board:
            sound.play("swoosh", volume: 0.35)
            if away { after(0.1) { [weak self] in self?.onBoard?() }; return }
            walk(to: e.x + 30, e.y + 6) { [weak self] in
                guard let self else { return }
                self.faceToward(e.x)
                self.hop(0.6)
                self.after(0.3) { [weak self] in self?.onBoard?() }
            }
        case .fire: hop(0.6)
        case .tent:
            // Asleep in it, or out and about: just go in. Otherwise it walks to the door, hops, and the room opens (at
            // night an awake pet goes to bed first).
            if away || pet.mode == .sleep { after(0.15) { [weak self] in self?.onTent?() }; return }
            if time == .night { goToBed(); return }
            walk(to: map.tent.x - 2, map.tent.y + 14) { [weak self] in
                self?.hop(0.7)
                self?.after(0.4) { [weak self] in self?.onTent?() }
            }
        }
    }

    private func extraHit(_ e: Extra, _ x: Double, _ y: Double) -> Bool {
        let b: (Double, Double, Double) = switch e.kind {
        case .overgrowth: (9, 14, 3)
        case .lamp: (6, 30, 3)
        case .fruitTree: (20, 46, 3)
        case .line: (24, 28, 3)
        case .bloom, .lily, .boat: (0, 0, 0)
        }
        return b.0 > 0 && abs(x - e.x) < max(12, b.0 + 3) && y > e.y - b.1 - 6 && y < e.y + b.2 + 6
    }

    // MARK: digging, putting down, the garden

    private func dig(_ m: Mound) {
        guard mounds.contains(m) else { return }
        mounds.removeAll { $0 == m }
        pet.busy = 1.2
        sound.play("dig", volume: 0.45)
        effects.append(Effect(kind: .smoke, x: m.x, y: m.y + 2, t: -0.5, d: 0.5))
        effects.append(Effect(kind: .rise, x: m.x, y: m.y, t: -0.9, d: reduceMotion ? 0.2 : 0.55, item: "world-i-\(m.item)", start: { [weak self] in
            self?.sound.play("pop", volume: 0.4)
            self?.burst(m.x, m.y - 6, 2, .spark)
        }, then: { [weak self] in
            guard let self else { return }
            self.emote("star", 1)
            self.hop(0.9)
            self.sound.play("coin", volume: 0.35)
            self.pocket[m.item, default: 0] += 1
            self.onDeed?(.dig(spot: m.spot))
        }))
    }

    private func pickUp(_ p: Placed) {
        guard p.id >= 0, placed.contains(p) else { return }
        placed.removeAll { $0 == p }
        hop(0.6)
        sound.play("tap", volume: 0.4)
        effects.append(Effect(kind: .rise, x: p.x, y: p.y, d: reduceMotion ? 0.2 : 0.4, item: "world-i-\(p.item)"))
        pocket[p.item, default: 0] += 1
        onDeed?(.pickup(id: p.id))
    }

    private func tend(_ i: Int) {
        let b = map.beds[i]
        switch stage(beds[i]) {
        case -1:
            if pocket["seed", default: 0] > 0 { plant(i) } else { emote("q", 1); sound.play("boop", volume: 0.35) }
        case 3:
            let crop = beds[i].crop ?? "", seed = beds[i].seed
            beds[i].crop = nil
            beds[i].seed = false
            bedStage[i] = -1
            hop(0.8)
            emote("star", 1)
            burst(b.x, b.y - 20, 2, .spark)
            sound.play("coin", volume: 0.35)
            // the crop jumps out of the ground, and the seed it gave back a beat after (docs/design/46)
            if !crop.isEmpty {
                effects.append(Effect(kind: .rise, x: b.x, y: b.y - 2, d: reduceMotion ? 0.2 : 0.45, item: "world-i-\(crop)"))
                pocket[crop, default: 0] += 1
            }
            if seed {
                effects.append(Effect(kind: .rise, x: b.x + 7, y: b.y - 2, t: -0.15, d: reduceMotion ? 0.2 : 0.45, item: "world-i-seed",
                                      start: { [weak self] in self?.sound.play("pop", volume: 0.3) }))
                pocket["seed", default: 0] += 1
            }
            onDeed?(.harvest(bed: i))
        default:
            bedShake[i] = 1
            leaves(b.x, b.y - 8)
            sound.play("rustle", volume: 0.4)
            emote("note", 0.9)
        }
    }

    private func plant(_ i: Int) {
        let b = map.beds[i]
        pocket["seed", default: 1] -= 1
        pet.busy = 0.9
        sound.play("dig", volume: 0.45)
        for q in 0..<5 { effects.append(Effect(kind: .dirt, x: b.x, y: b.y - 2, vx: Double(q - 2) * 16, vy: -26 - Double(q) * 5, d: 0.45)) }
        beds[i] = Bed(crop: "", at: walked)
        bedStage[i] = 0
        bedPop[i] = t + 0.35
        after(0.35) { [weak self] in self?.emote("heart", 0.9); self?.sound.play("pop", volume: 0.35) }
        onDeed?(.plant(bed: i))
    }

    /// From the pocket: a seed goes into the first empty bed (it walks over).
    @discardableResult
    func plantFromPocket() -> Bool {
        guard stage >= 1, opening == nil, pocket["seed", default: 0] > 0, let i = beds.indices.first(where: { beds[$0].crop == nil }) else { return false }
        let b = map.beds[i]
        walk(to: b.x + (pet.x < b.x ? -14 : 14), b.y + 4) { [weak self] in self?.faceToward(b.x); self?.plant(i) }
        return true
    }

    /// The first bed with something ripe in it (none: nil).
    private var ripeBed: Int? { beds.indices.first { $0 < map.beds.count && stage(beds[$0]) == 3 } }

    /// Walks over to bed `i` and tends it, if it is still at a stage `want` takes (so a bed picked by a tap meanwhile
    /// isn't planted by mistake), then `next` — unless it was sent somewhere else meanwhile.
    private func tendAt(_ i: Int, want: @escaping (Int) -> Bool, next: (() -> Void)? = nil) {
        let b = map.beds[i]
        walk(to: b.x + (pet.x < b.x ? -14 : 14), b.y + 4) { [weak self] in
            guard let self, i < self.beds.count else { return }
            self.faceToward(b.x)
            guard want(self.stage(self.beds[i])) else { return }
            self.tend(i)
            guard let next else { return }
            self.after(0.9) { [weak self] in if self?.pet.target == nil { next() } }
        }
    }

    /// Told to pick (docs/design/46 §6): every ripe bed, one after another. Nothing ripe: it goes and looks at one.
    private func harvestAll(first: Bool = true) {
        guard stage >= 1 else { return }
        if let i = ripeBed { tendAt(i, want: { $0 == 3 }) { [weak self] in self?.harvestAll(first: false) }; return }
        guard first else { return }
        if let i = beds.indices.first(where: { $0 < map.beds.count && beds[$0].crop != nil }) { tendAt(i, want: { $0 >= 0 }) } else { emote("q", 1) }
    }

    /// Told to plant: every empty bed, one after another, while there are seeds.
    private func plantAll(first: Bool = true) {
        guard stage >= 1, pocket["seed", default: 0] > 0, let i = beds.indices.first(where: { $0 < map.beds.count && beds[$0].crop == nil }) else {
            if first { emote("q", 1) }
            return
        }
        tendAt(i, want: { $0 == -1 }) { [weak self] in self?.plantAll(first: false) }
    }

    /// From the pocket: put it down at the pet's feet.
    func putDown(_ item: String) {
        guard pocket[item, default: 0] > 0 else { return }
        pocket[item, default: 1] -= 1
        let x = max(12, min(map.width - 12, pet.x + pet.face * 16)).rounded(), y = (pet.y + 3).rounded()
        placed.append(Placed(id: -1, item: item, x: x, y: y))
        placedBorn[-1] = t
        hop(0.7)
        emote("heart", 1)
        sound.play("pop", volume: 0.4)
        burst(x, y - 10, 2, .spark)
        onDeed?(.place(item: item, x: x, y: y))
    }

    /// From the pocket: it eats it.
    func feed(_ item: String) {
        guard pocket[item, default: 0] > 0 else { return }
        pocket[item, default: 1] -= 1
        effects.append(Effect(kind: .fall, x: pet.x, y: pet.y - 52, y1: pet.y - 22, d: reduceMotion ? 0.05 : 0.35, item: "world-i-\(item)", then: { [weak self] in
            guard let self else { return }
            self.hop(0.6)
            self.emote("heart")
            self.sound.play("eat", volume: 0.45)
            self.burst(self.pet.x, self.pet.y - 38, 3, .heart)
        }))
        onDeed?(.eat(item: item))
    }

    // MARK: mailbox and basket

    private func openMailbox(_ i: Int) {
        let e = map.things[i]
        pet.face = 1
        shake[i] = 1
        if visiting { postLetter(e); return }
        guard giftsWaiting > 0 else { sound.play("boop", volume: 0.35); emote("dots", 0.9); return }
        let n = min(3, giftsWaiting)
        giftsWaiting = 0
        sound.play("pop", volume: 0.4)
        emote("bang", 0.9)
        for k in 0..<n {
            let x1 = e.x - 30 + Double(k) * 22, y1 = e.y + 16
            effects.append(Effect(kind: .flight, x: e.x, y: e.y - 18, x1: x1, y1: y1, t: -Double(k) * 0.18, d: reduceMotion ? 0.01 : 0.55, item: "world-i-letter", then: { [weak self] in
                self?.burst(x1 + 4, y1 - 4, 2, .spark)
                self?.sound.play("pop", volume: 0.3, rate: 1.1)
            }))
        }
        after(0.4) { [weak self] in self?.onMailbox?() }
    }

    /// On a friend's island: a letter flies from your pet into their mailbox.
    private func postLetter(_ e: WorldMap.Thing) {
        faceToward(e.x)
        guard giftsWaiting > 0 else { sound.play("boop", volume: 0.35); emote("dots", 0.9); return }
        giftsWaiting = 0
        sound.play("swoosh", volume: 0.35)
        effects.append(Effect(kind: .flight, x: pet.x, y: pet.y - 24, x1: e.x - 6, y1: e.y - 26, d: reduceMotion ? 0.01 : 0.5, item: "world-i-letter", then: { [weak self] in
            self?.burst(e.x, e.y - 24, 2, .spark)
            self?.sound.play("pop", volume: 0.35)
            self?.hop(0.7)
            self?.onMailbox?()
        }))
    }

    private func eatFromBasket(_ i: Int) {
        let e = map.things[i]
        pet.face = -1
        shake[i] = 1
        guard snacks > 0, feedsLeft > 0 else { emote(snacks > 0 ? "dots" : "sweat", 1); sound.play("boop", volume: 0.35); return }
        snacks -= 1
        feedsLeft -= 1
        effects.append(Effect(kind: .flight, x: e.x - 2, y: e.y - 8, x1: pet.x - 2, y1: pet.y - 22, d: reduceMotion ? 0.01 : 0.45, item: "world-i-onigiri", then: { [weak self] in
            guard let self else { return }
            self.hop(0.6)
            self.emote("heart")
            self.sound.play("eat", volume: 0.45)
            self.burst(self.pet.x, self.pet.y - 38, 3, .heart)
            self.onSnack?()
        }))
    }

    // MARK: the pet

    private func walk(to x: Double, _ y: Double, then: (() -> Void)? = nil) {
        pet.target = (max(10, min(map.width - 10, x)), max(map.tent.y + 8, min(map.height - 6, y)))
        onArrive = then
        if pet.mode == .sleep || pet.mode == .nap { pet.mode = .idle; pet.emote = nil }
        pet.dance = 0
        pet.idle = 0
        follow = true
    }

    private func hop(_ n: Double) {
        pet.hop = n
        pet.hopMax = n
        sound.play("hop", volume: 0.25, rate: 1.1)
    }

    private func emote(_ kind: String, _ d: Double = 1.3) { pet.emote = Emote(kind: kind, at: t, until: t + d) }
    private func faceToward(_ x: Double) { pet.face = x > pet.x ? 1 : -1 }

    private func goToBed() {
        walk(to: map.tent.x, map.tent.y + 12) { [weak self] in self?.pet.mode = .sleep }
    }

    private func wakeUp() {
        pet.mode = .idle
        pet.busy = 0.6
        pet.wake = 0.6
    }

    // MARK: out and home (docs/design/19)

    private var routeEnd: (() -> Void)?
    /// Walking off or back right now.
    var onTheWay: Bool { routeEnd != nil }

    /// Where the path leaves the island, and a step past the edge.
    private var exitPoints: [(x: Double, y: Double)] {
        let u = max(0, min(1, (map.height - 14 - pet.y) / (map.height - 14 - (map.tent.y + 12))))
        let steps = Int((u * 6).rounded(.up))
        var points = (0..<steps).map { k in map.pathAt(u * Double(steps - 1 - k) / Double(max(1, steps))) }
        let edge = map.pathAt(0)
        points.append((edge.x, map.height + 30))
        return points
    }

    /// Off to work or to class: it hops, turns and walks down the path off the island.
    func leave() {
        guard !away, !pet.unborn else { return }
        if pet.mode == .sleep || pet.mode == .nap { pet.mode = .idle; pet.emote = nil }
        hop(0.8)
        emote("note", 1)
        sound.play("swoosh", volume: 0.35)
        let points = exitPoints
        after(0.5) { [weak self] in
            guard let self else { return }
            self.pet.target = nil
            self.pet.idle = 0
            self.follow = true
            self.route = points
            self.routeEnd = { [weak self] in self?.away = true; self?.pet.mode = .idle }
        }
    }

    /// Already out when the world opens: not on the island at all.
    func setAway(_ out: Bool) {
        guard out != away else { return }
        route = []
        routeEnd = nil
        pet.target = nil
        if out {
            away = true
        } else {
            away = false
            pet.x = map.entry.x
            pet.y = map.entry.y
            snapCamera()
        }
    }

    /// Home: it walks up the path from the edge, and hops when it's back by the camp.
    func comeBack(then: (() -> Void)? = nil) {
        guard away else { then?(); return }
        let edge = map.pathAt(0)
        pet.x = edge.x
        pet.y = map.height + 30
        pet.face = 1
        pet.mode = .idle
        away = false
        follow = true
        pan = nil
        glide = nil
        route = stride(from: 0.0, through: 1.0, by: 0.2).map { map.pathAt($0) } + [(map.entry.x, map.entry.y)]
        routeEnd = { [weak self] in
            guard let self else { return }
            self.hop(1.2)
            self.emote("heart", 1.4)
            self.burst(self.pet.x, self.pet.y - 40, 4, .heart)
            self.sound.play("yay", volume: 0.35)
            then?()
        }
    }

    /// Now and then, how it feels shows: a rice ball over its head when hungry, the sad face when low, dust when grubby.
    private func updateNeeds(_ dt: Double) {
        if needs.clean < 30 && pet.mode != .sleep && Double.random(in: 0..<1) < dt * 0.8 {
            effects.append(Effect(kind: .dust, x: pet.x + Double.random(in: -10...10), y: pet.y - Double.random(in: 4...20), d: 0.5))
        }
        nextNeed -= dt
        guard nextNeed <= 0 else { return }
        nextNeed = 9 + Double.random(in: 0..<6)
        guard pet.mode != .sleep, pet.emote == nil, pet.target == nil else { return }
        if needs.full < 30 {
            emote("hungry", 1.8)
            if Bool.random() { murmur(Murmurs.hungry()) }
        } else if needs.mood < 30 {
            emote("sweat", 1.6)
            if Bool.random() { murmur(Murmurs.lonely()) }
        } else if needs.clean < 30, Bool.random() {
            murmur(Murmurs.grubby())
        }
    }

    /// Its answer to you, over its head. With the talk sheet open it is a one-line echo (the sheet's own bubble says
    /// it aloud); said straight to it on the island, this bubble is the answer: all of it, in its own voice.
    func answer(_ text: String, aloud: Bool = false) {
        guard !pet.unborn else { return }
        let line: String
        speechQueue = []
        if aloud {
            // all of it, a few sentences to a bubble, one bubble after another: a long answer is never cut off
            var pages = Self.pages(text, max: 56)
            line = pages.isEmpty ? text : pages.removeFirst()
            speechQueue = pages
            onSpeak?(text)
        } else {
            // its first sentence, or the start of it
            let first = text.split(whereSeparator: { "。！？!?\n".contains($0) }).first.map(String.init) ?? text
            line = first.count <= 22 ? first : String(first.prefix(21)) + "…"
        }
        // long enough to read once, then it goes (a tap on it sends it on sooner)
        speech = (line, t, t + max(2.5, aloud ? Self.readTime(line) : Murmurs.duration(line)))
    }

    /// Its bubble was tapped: on to the next bubble of a long answer, or away (the voice stops with the last one).
    func skipSpeech() {
        guard let s = speech, t < s.until - 0.35 else { return }
        if speechQueue.isEmpty {
            speech = (s.text, s.from, t + 0.35)
            onHush?()
        } else {
            let next = speechQueue.removeFirst()
            speech = (next, t, t + max(2.5, Self.readTime(next)))
        }
    }

    /// Long enough to read a bubble once at a calm pace (about eight characters a second), and no longer: a bubble
    /// that outstays its reading reads as stuck.
    private static func readTime(_ line: String) -> Double { min(7, 1.4 + Double(line.count) * 0.12) }

    /// A long answer cut into bubbles of whole sentences, each at most `max` characters (a sentence longer than that
    /// is cut at a comma, or where it must).
    static func pages(_ text: String, max: Int) -> [String] {
        var sentences: [String] = []
        var cur = ""
        for ch in text {
            cur.append(ch)
            if "。！？!?；;\n".contains(ch) { sentences.append(cur); cur = "" }
        }
        if !cur.isEmpty { sentences.append(cur) }
        var parts: [String] = []
        for s in sentences.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !s.isEmpty {
            var rest = s
            while rest.count > max {
                let head = rest.prefix(max)
                let cut = head.lastIndex(where: { "，,、 ".contains($0) }).map { rest.index(after: $0) } ?? head.endIndex
                parts.append(String(rest[..<cut]).trimmingCharacters(in: .whitespaces))
                rest = String(rest[cut...])
            }
            parts.append(rest)
        }
        var pages: [String] = []
        for part in parts {
            if let last = pages.last, last.count + part.count <= max { pages[pages.count - 1] = last + part } else { pages.append(part) }
        }
        return pages
    }

    /// It heard you and is thinking it over: three dots over its head until its answer (or `hush`) takes their place.
    func ponder() {
        guard !pet.unborn else { return }
        speechQueue = []
        speech = ("···", t, t + 12)
    }

    /// The dots go if no answer came.
    func hush() {
        if speech?.text == "···" { speech = nil }
    }

    /// Says something to itself: the words float up over its head and the phone (if it can) says them in its voice.
    func murmur(_ text: String) {
        // never over the middle of a long answer
        guard !quiet, !pet.unborn, speechQueue.isEmpty, speech == nil || t - (speech?.from ?? 0) > 1 else { return }
        speech = (text, t, t + Murmurs.duration(text))
        onSpeak?(text)
    }

    /// Where, in points on the screen, the bubble over its head hangs from.
    /// The top of its head on screen (the bubble sits right above it): from the highest opaque row of the sprite it
    /// is showing now, so a tall form does not get the bubble over its face, and it rises with a hop.
    var speechAnchor: CGPoint {
        let action = pet.mode == .nap ? "sleep" : pet.wake > 0 ? "sleepy" : (pet.mode == .walk || pet.hop > 0 || pet.dance > 0) ? "happy" : "idle"
        let sheet = "\(pet.sheet)-\(action)"
        let lift = pet.hop > 0 ? sin(pet.hop * .pi) * 10 * min(1, pet.hop) : 0
        let top = pet.y - Double(WorldArt.footY(sheet)) + 1 + Double(WorldArt.topY(sheet)) - lift
        return CGPoint(x: (pet.x - cam.x) * Self.scale, y: (top - cam.y) * Self.scale)
    }

    /// Bubbles end on time whatever the pet is doing (out on a trip, asleep, not hatched): nothing else clears them.
    private func updateSpeech() {
        if let s = speech, t >= s.until {
            // the next bubble of a long answer, straight after the last
            if speechQueue.isEmpty {
                speech = nil
            } else {
                let next = speechQueue.removeFirst()
                speech = (next, t, t + max(2.5, Self.readTime(next)))
            }
        }
        if let s = visitorSpeech, t >= s.until { visitorSpeech = nil }
    }

    /// Every minute or two, when it's up and about and nothing else is going on, it says something.
    private func updateMurmur(_ dt: Double) {
        nextMurmur -= dt
        guard nextMurmur <= 0 else { return }
        nextMurmur = 75 + Double.random(in: 0..<75)
        guard !quiet, speech == nil, pet.mode == .idle || pet.mode == .walk, opening == nil, eggPhase == .none else { return }
        murmur(Murmurs.idle(hour: Calendar.current.component(.hour, from: .now), raining: rainLevel > 0.3))
    }

    /// From the board's meters (docs/design/19): what brings a need back, done for it — a swim for clean, a stroke for
    /// mood. (Food goes through the pocket.)
    func care(_ need: String) {
        guard !away, !pet.unborn, pet.mode != .sleep else { return }
        switch need {
        case "clean":
            let P = map.pond
            walk(to: P.cx, P.cy)
        case "mood":
            petPet()
        default: break
        }
    }

    /// Told to in talk (docs/design/45): `go` to a place on the island, or `do` a move. The same routes as a tap, so a
    /// swim or a stroke counts as one. Nothing while it is out, asleep (except to be told to sleep), or unhatched.
    func perform(_ tool: String, _ arg: String) {
        guard !away, !onTheWay, !pet.unborn, !visiting else { return }
        if pet.mode == .sleep {
            guard tool == "do", arg == "sleep" else { wakeUp(); after(0.7) { [weak self] in self?.perform(tool, arg) }; return }
            return
        }
        if pet.mode == .nap { pet.mode = .idle }
        let thing = { (kind: WorldMap.Kind) in self.map.things.first(where: { $0.kind == kind }) }
        switch (tool, arg) {
        case ("go", "pond"):
            let P = map.pond
            walk(to: P.cx + P.rx + 12, P.cy + 2) { [weak self] in self?.faceToward(P.cx); self?.emote("note", 1.2) }
        case ("go", "fire"):
            guard let e = thing(.fire) else { return }
            walk(to: e.x + 22, e.y + 4) { [weak self] in self?.faceToward(e.x); self?.hop(0.6) }
        case ("go", "tent"):
            walk(to: map.tent.x - 2, map.tent.y + 14) { [weak self] in self?.hop(0.6) }
        case ("go", "board"):
            guard let e = thing(.board) else { return }
            walk(to: e.x + 30, e.y + 6) { [weak self] in self?.faceToward(e.x); self?.emote("q", 1.2) }
        case ("go", "mailbox"):
            guard let e = thing(.mailbox) else { return }
            walk(to: e.x - 18, e.y + 6) { [weak self] in self?.faceToward(e.x); self?.hop(0.5) }
        case ("go", "come"):
            // towards you: down the island a little, facing out, glad
            walk(to: pet.x, min(map.height - 30, pet.y + 34)) { [weak self] in self?.hop(0.8); self?.emote("heart", 1.4) }
        case ("do", "hop"): hop(1.2)
        case ("do", "dance"): dance()
        case ("do", "sleep"):
            // at night to bed; in the day a nap by the tent (a minute and a half), so it isn't asleep all afternoon
            if time == .night { goToBed() } else {
                walk(to: map.tent.x + 18, map.tent.y + 16) { [weak self] in
                    guard let self else { return }
                    self.pet.mode = .nap
                    self.pet.nap = 90
                }
            }
        case ("do", "swim"): care("clean")
        case ("do", "pet"): petPet()
        case ("garden", "plant"): plantAll()
        case ("garden", "harvest"): harvestAll()
        default: break
        }
    }

    private func petPet() {
        if t - lastStroke > 600 { lastStroke = t; onDeed?(.stroke) }
        pet.taps = pet.taps.filter { t - $0 < 1.2 } + [t]
        if pet.taps.count >= 3 && !reduceMotion && companion?.resting != true {
            strokeSequence += 1
            pet.taps = []
            dance()
            return
        }
        strokeSequence += 1
        let sequence = strokeSequence
        if let companion {
            murmur(companion.voice)
            if companion.resting || reduceMotion {
                emote("heart", 1.3)
                return
            }
            if let bond = companion.pond?.bond {
                let form = bond.form ?? bond.favorite
                if form == "play" { pet.dance = 0.45 }
                if form == "nest" { emote("heart", 1.4); return }
                if form == "sing" { emote("note", 1.4); sound.play("chirp", volume: 0.32); return }
            }
            if let lesson = companion.pond?.lessons?.first(where: { $0.learned != nil }) {
                let style = companion.pond?.equipped.map(MoveBook.school) ?? lesson.style
                if style == "force" { pet.dance = 0.5 }
                after(0.37) { [weak self] in
                    guard let self, self.strokeSequence == sequence, self.pet.target == nil,
                          !self.reduceMotion, !self.away, self.pet.mode == .idle else { return }
                    if style == "step" { self.pet.face *= -1 }
                    if style == "rhythm" { self.hop(0.72) }
                    self.emote("star", 0.9)
                }
            }
        } else if Double.random(in: 0..<1) < 0.4 { murmur(Murmurs.touched()) }
        hop(1.2)
        emote(["heart", "note", "star"][min(2, pet.taps.count - 1)])
        burst(pet.x, pet.y - 36, 3, .heart)
    }

    private func dance() {
        pet.dance = 1.1
        pet.target = nil
        emote("note", 1.2)
        sound.play("yay", volume: 0.35)
        for i in 0..<3 { effects.append(Effect(kind: .note, x: pet.x + Double(i - 1) * 10, y: pet.y - 40, vy: -14, t: -Double(i) * 0.2, d: 1)) }
    }

    /// Hungry or unhappy: it shows in how it moves and what it does.
    private var low: Bool { needs.full < 30 || needs.mood < 30 }

    /// Left alone for a bit, it finds something to do.
    private func idleAct() {
        if let companion, time != .night, !away, !quiet, !low, !pet.unborn,
           greetedDay != companion.date, speech == nil, speechQueue.isEmpty,
           !companion.resting, !companion.shared,
           Calendar.current.component(.hour, from: .now) == (companion.pond?.plan?.hour ?? 12) {
            greetedDay = companion.date
            murmur(SharedHabit.call(companion.request))
            emote(companion.request == "sing" ? "note" : companion.request == "nest" ? "heart" : "star", 1.4)
            return
        }
        if let companion, time != .night, !away, !quiet, !low, !pet.unborn,
           greetedDay != companion.date, speech == nil, speechQueue.isEmpty,
           let plan = companion.pond?.plan, companion.scheduled, !companion.resting,
           !companion.gentle, companion.latest != nil, !companion.finished,
           Calendar.current.component(.hour, from: .now) == plan.hour {
            greetedDay = companion.date
            murmur(companion.title)
            emote("note", 1.4)
            if !reduceMotion { hop(0.7) }
            return
        }
        // low: no dancing or chasing; it mopes about, slowly, and says what's wrong
        if low {
            if Double.random(in: 0..<1) < 0.5 { emote(needs.full < 30 ? "hungry" : "sweat", 1.8); return }
            walk(to: pet.x + Double.random(in: -25...25), pet.y + Double.random(in: -20...20))
            return
        }
        if rain > 0.5 && Double.random(in: 0..<1) < 0.5 { dance(); return }
        // something ripe in the garden: it goes and picks it itself, the same as a tap (docs/design/46)
        if !lookOnly, !visiting, opening == nil, stage >= 1, let i = ripeBed, Double.random(in: 0..<1) < 0.5 { tendAt(i, want: { $0 == 3 }); return }
        if !visitors.isEmpty && Double.random(in: 0..<1) < 0.25 { greetVisitor(); return }
        let r = Double.random(in: 0..<1), P = map.pond
        if time != .night, r < 0.3, let i = flies.firstIndex(where: { hypot($0.x - pet.x, $0.y - pet.y) < 110 && $0.flee <= 0 }) {
            walk(to: flies[i].x - 10, flies[i].y + 2) { [weak self] in
                guard let self else { return }
                self.flies[i].flee = 1.2
                self.flies[i].tx = self.flies[i].x + 50
                self.flies[i].ty = self.flies[i].y - 30
                self.emote("note")
                self.hop(0.8)
            }
            return
        }
        if map.docked && r < 0.48 && Double.random(in: 0..<1) < 0.7 { fishFromDock(); return }
        if r < 0.48 {
            walk(to: P.cx + P.rx + 10, P.cy + 4) { [weak self] in
                guard let self else { return }
                self.pet.face = -1
                self.emote("q", 1.4)
                self.effects.append(Effect(kind: .fish, x: P.cx + 8, y: P.cy, x1: P.cx - 22, y1: P.cy - 2, t: -1, d: 0.9,
                                           start: { [weak self] in self?.splash(P.cx + 8, P.cy) },
                                           then: { [weak self] in self?.splash(P.cx - 22, P.cy - 2); self?.emote("bang", 0.9); self?.hop(0.8) }))
            }
            return
        }
        if r < 0.6 && time != .night { pet.mode = .nap; pet.nap = 6; emote("z", 6); return }
        if r < 0.68 { dance(); return }
        if r < 0.8 && time != .night && seasonAct() { return }
        walk(to: pet.x + Double.random(in: -45...45), pet.y + Double.random(in: -35...35)) { [weak self] in
            if Double.random(in: 0..<1) < 0.4 { self?.emote(["note", "star", "heart"].randomElement()!) }
        }
    }

    private var atDockTip: Bool { hypot(pet.x - WorldMap.dockTip.x, pet.y - WorldMap.dockTip.y) < 6 }

    /// Out along the dock with a line: it waits a while, something bites, and a fish comes up (nothing it keeps).
    private func fishFromDock() {
        let d = WorldMap.dockTip
        walk(to: d.x, d.y) { [weak self] in
            guard let self else { return }
            self.pet.face = 1
            self.pet.idle = -9  // stays a good while before it finds something else to do
            self.fishUntil = self.t + 12
            self.after(7) { [weak self] in
                guard let self, self.fishUntil > self.t, self.atDockTip else { return }
                let bx = self.pet.x + 26, by = self.pet.y + 11
                self.splash(bx, by)
                self.emote("bang", 0.9)
                self.after(0.6) { [weak self] in
                    guard let self, self.atDockTip else { return }
                    self.effects.append(Effect(kind: .fish, x: bx, y: by, x1: self.pet.x + 6, y1: self.pet.y - 14, t: 0, d: 0.8,
                                               then: { [weak self] in self?.hop(0.8); self?.sound.play("pop", volume: 0.35) }))
                    self.fishUntil = 0
                }
            }
        }
    }

    /// The planks go down one by one, row after row from the shore, each with a small pop.
    private func drawDock(_ c: PixelCanvas) {
        guard map.docked else { return }
        let d = WorldMap.dock
        for row in 0..<d.rows {
            for col in 0..<d.cols {
                let px = d.x + Double(col * 16), py = d.y + Double(row * 16)
                let s = popScale(dockPop + Double(row) * 0.2 + Double(col) * 0.06)
                c.scaled(about: px + 8, py + 8, s, s) {
                    c.draw(WorldArt.tile(map.waterSheet, col == 0 ? 0 : 2, 12 + row), px, py)
                }
            }
        }
    }

    /// The line and the float, while it fishes.
    private func drawLine(_ c: PixelCanvas) {
        guard fishUntil > t, atDockTip, pet.mode == .idle else { return }
        let hx = pet.x + 11, hy = pet.y - 15
        let bx = pet.x + 26, by = pet.y + 11 + (reduceMotion ? 0 : (sin(t * 2) * 0.6).rounded())
        for i in 0...12 {
            let u = Double(i) / 12
            c.rect((hx + (bx - hx) * u).rounded(), (hy + (by - hy) * u + sin(u * .pi) * 3).rounded(), 1, 1, .hex("#3a3226", 0.7))
        }
        c.rect(bx - 1, by - 1, 3, 2, .hex("#e8414c"))
        c.rect(bx - 1, by + 1, 3, 1, .hex("#f4f0e6"))
    }

    /// Goes over to one of today's visitors and says hello, nose to nose.
    private func greetVisitor() {
        guard let v = visitors.randomElement(), let p = map.lureSpot(v.spot) else { return }
        let side: Double = v.index % 2 == 0 ? 1 : -1
        let vx = p.x + side * (22 + Double(v.index / 2) * 14), vy = p.y + 3
        let from: Double = pet.x < vx ? -1 : 1
        walk(to: vx + from * 13, vy) { [weak self] in
            guard let self else { return }
            self.faceToward(vx)
            self.hop(0.7)
            self.emote("heart", 1.4)
            self.burst((self.pet.x + vx) / 2, vy - 22, 1, .heart)
            self.sound.play("boop", volume: 0.3)
            // The visitor answers, in its own voice.
            self.after(0.7) { [weak self] in
                guard let self, !self.quiet, self.visitors.contains(v) else { return }
                let text = Murmurs.visitor()
                self.visitorSpeech = (text, vx, vy - 34, self.t, self.t + Murmurs.duration(text))
                self.onVisitorSpeak?(text, v.species)
            }
        }
    }

    /// Something only this time of year: sniffing a flower in spring and summer, kicking up leaves under an autumn
    /// tree, a romp in the snow in winter. False when there's nothing to do it with.
    private func seasonAct() -> Bool {
        switch map.season {
        case .spring, .summer:
            guard let f = map.flowers.filter({ $0.u <= bloom && hypot($0.x - pet.x, $0.y - pet.y) < 140 }).randomElement() else { return false }
            walk(to: f.x + 9, f.y + 2) { [weak self] in
                guard let self else { return }
                self.faceToward(f.x)
                self.emote("heart", 1.6)
                self.burst(f.x, f.y - 14, 1, .heart)
            }
        case .autumn:
            guard let tree = map.things.filter({ $0.kind == .tree && hypot($0.x - pet.x, $0.y - pet.y) < 150 }).randomElement() else { return false }
            walk(to: tree.x + (pet.x < tree.x ? -14 : 14), tree.y + 6) { [weak self] in
                guard let self else { return }
                self.hop(0.9)
                self.leaves(self.pet.x, self.pet.y - 6)
                self.leaves(self.pet.x + 6, self.pet.y - 14)
                self.sound.play("rustle", volume: 0.35)
                self.emote("note", 1.2)
            }
        case .winter:
            walk(to: pet.x + Double.random(in: -40...40), pet.y + Double.random(in: -30...30)) { [weak self] in
                guard let self else { return }
                self.hop(1.1)
                self.burst(self.pet.x, self.pet.y - 2, 5, .shell)
                self.sound.play("step-cloth-0", volume: 0.3, rate: 0.8)
                self.emote("star", 1.2)
            }
        }
        return true
    }

    // MARK: animals

    private func hopFrog() {
        let spots = map.frogSpots.filter { hypot($0.x - frog.x, $0.y - frog.y) > 4 }
        let to = spots.randomElement() ?? map.frogSpots[0]
        frog.jump = (frog.x, frog.y, to.x, to.y, 0, 0.5, false)
        frog.face = to.x > frog.x ? 1 : -1
    }

    private func spookFrog(tapped: Bool) {
        guard frog.jump == nil else { return }
        let P = map.pond
        if tapped && !frog.wet {
            frog.jump = (frog.x, frog.y, P.cx + (frog.x - P.cx) * 0.45, P.cy + (frog.y - P.cy) * 0.45, 0, 0.45, true)
        } else { hopFrog() }
        sound.play("bounce", volume: 0.3, rate: 1.2)
    }

    private func spookHen() {
        hen.flee = 1.2
        let dx = hen.x - pet.x == 0 ? 1 : hen.x - pet.x
        hen.tx = max(12, min(map.width - 12, hen.x + (dx > 0 ? 50 : -50)))
        hen.ty = max(map.tent.y + 30, min(map.height - 20, hen.y + Double.random(in: -15...15)))
        hen.face = dx > 0 ? 1 : -1
        sound.play("wings", volume: 0.35)
        for i in 0..<2 { effects.append(Effect(kind: .leaf, x: hen.x, y: hen.y - 8, t: -Double(i) * 0.1, d: 0.9)) }
    }

    private func updateAnimals(_ dt: Double) {
        let asleep = time == .night
        frog.t += dt
        if var j = frog.jump {
            j.t += dt
            let q = min(1, j.t / j.d)
            frog.x = j.x0 + (j.x1 - j.x0) * q
            frog.y = j.y0 + (j.y1 - j.y0) * q
            frog.z = sin(q * .pi) * (j.dive ? 14 : 10)
            frog.jump = j
            if q >= 1 {
                frog.jump = nil
                frog.z = 0
                if j.dive { frog.hidden = true; frog.wet = true; splash(frog.x, frog.y); frog.next = 4 + Double.random(in: 0..<3) }
            }
        } else if frog.hidden {
            frog.next -= dt
            if frog.next <= 0, let s = map.frogSpots.randomElement() {
                frog.hidden = false; frog.x = s.x; frog.y = s.y; frog.wet = false; frog.next = 4
                splash(s.x, s.y - 3)
            }
        } else if !asleep && pet.mode == .walk && hypot(pet.x - frog.x, pet.y - frog.y) < 22 {
            spookFrog(tapped: true)
        } else if !asleep {
            frog.next -= dt * (rain > 0.5 ? 2.5 : 1)
            if frog.next <= 0 { frog.next = 3 + Double.random(in: 0..<4); hopFrog() }
        }

        hen.t += dt
        hen.flee = max(0, hen.flee - dt)
        hen.peck = max(0, hen.peck - dt)
        if let henHome = map.henHome, !asleep {
            if hen.flee <= 0 && pet.mode == .walk && hypot(pet.x - hen.x, pet.y - hen.y) < 20 { spookHen() }
            let dx = hen.tx - hen.x, dy = hen.ty - hen.y, d = hypot(dx, dy)
            if d > 1 {
                let sp = (hen.flee > 0 ? 60 : 14) * dt
                hen.x += dx / d * min(sp, d)
                hen.y += dy / d * min(sp, d)
                if abs(dx) > 0.5 { hen.face = dx > 0 ? 1 : -1 }
            } else {
                hen.next -= dt
                if hen.next <= 0 {
                    hen.next = 1.5 + Double.random(in: 0..<3)
                    if Bool.random() { hen.peck = 0.8 } else {
                        hen.tx = henHome.x + Double.random(in: -35...35)
                        hen.ty = henHome.y + Double.random(in: -20...20)
                    }
                }
            }
        }

        for i in flies.indices {
            var f = flies[i]
            f.t += dt
            f.flee = max(0, f.flee - dt)
            f.z = 12 + sin(f.t * 2.3) * 4 + (f.flee > 0 ? 10 * f.flee : 0)
            let dx = f.tx - f.x, dy = f.ty - f.y, d = hypot(dx, dy), sp = (f.flee > 0 ? 45 : 14) * dt
            if d < 2 {
                f.tx = max(10, min(map.width - 10, f.x + Double.random(in: -45...45)))
                f.ty = max(map.tent.y + 30, min(map.height - 20, f.y + Double.random(in: -35...35)))
            } else {
                f.x += dx / d * min(sp, d) + sin(f.t * 7) * 0.3
                f.y += dy / d * min(sp, d)
            }
            if pet.mode == .walk && f.flee <= 0 && hypot(f.x - pet.x, f.y - pet.y) < 16 { f.flee = 1; f.tx = f.x + (f.x - pet.x) * 3; f.ty = f.y - 20 }
            flies[i] = f
        }

        for i in wilds.indices {
            var m = wilds[i]
            m.t += dt
            m.hop = max(0, m.hop - dt * 2.2)
            if pet.mode == .walk && hypot(pet.x - m.x, pet.y - m.y) < 24 && t - m.react > 8 {
                m.react = t
                m.hop = 0.7
                m.emote = Emote(kind: Bool.random() ? "bang" : "note", at: t, until: t + 0.9)
                m.face = pet.x > m.x ? 1 : -1
            }
            if hypot(m.tx - m.x, m.ty - m.y) < 1 {
                if Double.random(in: 0..<1) < dt * 0.25 { m.tx = m.hx + Double.random(in: -30...30); m.ty = m.hy + Double.random(in: -20...20) }
            } else {
                let dx = m.tx - m.x, dy = m.ty - m.y, d = hypot(dx, dy), sp = 12 * dt
                m.face = dx > 0 ? 1 : -1
                m.x += dx / d * min(sp, d)
                m.y += dy / d * min(sp, d)
            }
            wilds[i] = m
        }
    }

    // MARK: the first day

    private func updateGuide() {
        guard let g = guide, !away, !onTheWay, !pet.unborn, pet.mode != .sleep, !visiting, t >= nextGuide else { return }
        nextGuide = t + 2.6
        switch g {
        case .pet:
            hop(0.45)
            burst(pet.x, pet.y - 26, 1, .heart)
        case .pond:
            let P = map.pond
            burst(P.cx, P.cy - 2, 3, .spark)
            if !guideWalked {
                guideWalked = true
                walk(to: P.cx + P.rx + 12, P.cy + 2) { [weak self] in self?.faceToward(P.cx); self?.emote("q", 1.4) }
            }
        case .board:
            guard let e = map.things.first(where: { $0.kind == .board }) else { return }
            burst(e.x, e.y - 40, 3, .spark)
            if !guideWalked {
                guideWalked = true
                walk(to: e.x + 30, e.y + 6) { [weak self] in self?.faceToward(e.x); self?.emote("q", 1.4) }
            }
        }
    }

    // MARK: effects

    private func burst(_ x: Double, _ y: Double, _ n: Int, _ kind: Effect.Kind) {
        for i in 0..<n {
            effects.append(Effect(kind: kind, x: x + (Double(i) - Double(n - 1) / 2) * 7, y: y, vy: -16 - Double(i) * 3, t: -Double(i) * 0.07, d: 0.9))
        }
    }

    private func leaves(_ x: Double, _ y: Double) {
        for i in 0..<3 { effects.append(Effect(kind: .leaf, x: x + Double(i - 1) * 8, y: y, t: -Double(i) * 0.1, d: 1.4)) }
    }

    private func splash(_ x: Double, _ y: Double) {
        sound.play("splash", volume: 0.4)
        for i in 0..<6 { effects.append(Effect(kind: .drop, x: x, y: y, vx: (Double(i) - 2.5) * 12, vy: -40 - Double(i % 3) * 10, d: 0.7)) }
        effects.append(Effect(kind: .ring, x: x, y: y, d: 0.8))
    }

    private func after(_ s: Double, _ run: @escaping () -> Void) { timers.append((t + (reduceMotion ? min(s, 0.3) : s), run)) }

    // MARK: first launch

    /// Three eggs at the camp instead of the pet; they knock now and then until one is picked.
    func showEggs(_ types: [String]) {
        pet.unborn = true
        pet.target = nil
        // The eggs wait by the fire at night; hatching brings the morning.
        forcedTime = .night
        time = .night
        dark = 1
        let e = map.entry
        eggs = types.enumerated().map { i, type in
            let x = e.x - 34 + Double(i) * 34
            return Egg(type: type, x: x, y: e.y + 14, home: x, t: Double(i) * 0.7)
        }
        pet.x = e.x
        pet.y = e.y + 14
        eggPhase = .pick
        eggKnock = 1.2
        snapCamera()
    }

    /// The picked egg can open now: it hatches into `sheet` after three knocks.
    func eggReady(sheet: String) {
        hatchSheet = sheet
        if eggPhase == .wait { eggPhase = .crack; eggKnock = 0.4 }
    }

    /// Something went wrong while it was being hatched: back to waiting (the egg keeps knocking softly).
    func eggWaiting() {
        hatchSheet = nil
        if eggPhase == .crack { eggPhase = .wait }
    }

    private func tapEgg(_ x: Double, _ y: Double) {
        guard let i = eggs.firstIndex(where: { $0.alpha > 0.5 && abs(x - $0.x) < 16 && y > $0.y - 30 && y < $0.y + 6 }) else { return }
        switch eggPhase {
        case .pick:
            eggPhase = .settle
            eggs[i].hop = 1
            sound.play("pop", volume: 0.35)
            burst(eggs[i].x, eggs[i].y - 28, 2, .spark)
            for j in eggs.indices where j != i {
                eggs[j].leaving = true
                let (ex, ey) = (eggs[j].x, eggs[j].y)
                after(0.18) { [weak self] in
                    self?.effects.append(Effect(kind: .smoke, x: ex, y: ey + 2, d: 0.6))
                    self?.sound.play("swoosh", volume: 0.35)
                }
            }
            let picked = eggs[i]
            after(0.5) { [weak self] in
                guard let self else { return }
                self.eggs = [picked]
                self.eggs[0].x = self.map.entry.x
                self.eggPhase = self.hatchSheet == nil ? .wait : .crack
                self.onEggPicked?(picked.type)
            }
        case .wait:
            eggs[i].wob = 1
            sound.play("tap", volume: 0.2, rate: 0.8)
        case .crack:
            eggs[i].cracks += 1
            eggs[i].wob = 1
            eggKnock = 3
            sound.play("tap", volume: 0.35)
            sound.play("bounce", volume: 0.3, rate: 0.9 + Float(eggs[i].cracks) * 0.12)
            for _ in 0..<4 {
                effects.append(Effect(kind: .shell, x: eggs[i].x + Double.random(in: -5...5), y: eggs[i].y - 12, vx: Double.random(in: -25...25), vy: -30 - Double.random(in: 0..<30), d: 0.5))
            }
            if eggs[i].cracks >= 3 { hatch(i) }
        case .none, .settle, .hatching: break
        }
    }

    private func hatch(_ i: Int) {
        eggPhase = .hatching
        eggs[i].shaking = true
        let e = eggs[i]
        after(0.7) { [weak self] in
            guard let self, let sheet = self.hatchSheet else { return }
            self.flash = self.reduceMotion ? 0 : 0.9
            // It's awake, and so is the world: the real time comes back (a sunrise, if it's day).
            self.forcedTime = nil
            self.eggs = []
            self.sound.play("reveal", volume: 0.4)
            self.effects.append(Effect(kind: .smoke, x: e.x, y: e.y + 2, d: 0.6))
            for _ in 0..<10 {
                self.effects.append(Effect(kind: .shell, x: e.x, y: e.y - 14, vx: Double.random(in: -45...45), vy: -40 - Double.random(in: 0..<40), d: 0.7))
            }
            self.pet.sheet = sheet
            self.pet.unborn = false
            self.pet.x = e.x
            self.pet.y = e.y
            self.pet.face = 1
            self.pet.t = 0
            self.hop(1.4)
            self.emote("heart", 1.6)
            self.burst(e.x, e.y - 40, 4, .heart)
            self.after(0.5) { [weak self] in self?.sound.play("yay", volume: 0.35) }
            self.after(1.7) { [weak self] in
                self?.eggPhase = .none
                self?.onHatched?()
            }
        }
    }

    // MARK: one frame

    /// Moves everything on to `date` and returns the picture to show for a view of `size` points.
    func frame(at date: Date, size: CGSize) -> CGImage? {
        resize(size)
        let dt = last.map { min(0.05, max(0, date.timeIntervalSince($0))) } ?? 0
        last = date
        update(dt)
        draw()
        return canvas?.image()
    }

    /// The journal is open over the world: its own tune instead of the world's. Kept as state, so anything that stops
    /// the sound (a system alert, a full-screen page, the app leaving) can bring the right tune back (`resumeSound`).
    var journalOpen = false {
        didSet { if journalOpen != oldValue, journalOpen { sound.music(.journal) } }
    }

    /// Kept for the journal's open: same as setting `journalOpen`.
    func journalMusic() { journalOpen = true }

    /// The app left (background): everything off.
    func pause() {
        last = nil
        sound.stopAll()
    }

    /// The world's frames stop (the journal or a page over it): the world's own loops go quiet, the journal's tune
    /// keeps playing.
    func rest() {
        last = nil
        if journalOpen { sound.rain(0) } else { sound.stopAll() }
    }

    /// Back in front: the journal's tune again if it's open (the world's comes back with its frames).
    func resumeSound() {
        if journalOpen { sound.music(.journal) }
    }

    private func update(_ dt: Double) {
        t += dt
        let due = timers.filter { $0.at <= t }
        timers.removeAll { $0.at <= t }
        for d in due { d.run() }

        updateSpeech()
        updatePet(dt)
        updateGuide()
        updateAnimals(dt)
        updateEggs(dt)

        let night = time == .night ? 1.0 : 0.0
        dark += (night - dark) * (reduceMotion ? 1 : 1 - exp(-dt * 0.9))

        rain += (rainTarget - rain) * (reduceMotion ? 1 : 1 - exp(-dt * 1.2))
        let gust = 0.8 + 0.1 * sin(t * 0.7) + 0.1 * sin(t * 1.9 + 1)
        rainLevel = rain * gust
        rainRun += dt * (170 + 120 * rainLevel)
        if rainbow > 0 && rain < 0.2 { rainbow = max(0, rainbow - dt / 14) }
        if time != .night && rain < 0.2 && t > nextBird { nextBird = t + 7 + Double.random(in: 0..<12); sound.bird() }
        snow += ((snowing ? 1 : 0) - snow) * (reduceMotion ? 1 : 1 - exp(-dt * 0.8))
        drift()
        // The loops are tended four times a second, not every frame: each look reads the audio player and the settings.
        soundClock -= dt
        if soundClock <= 0 {
            soundClock = 0.25
            sound.rain(rainLevel)
            sound.music(journalOpen ? .journal : time == .night ? .night : time == .dawn ? .dawn : .day)
        }
        flash = max(0, flash - dt * 2.2)

        for (k, v) in shake { shake[k] = v - dt * 2 > 0 ? v - dt * 2 : nil }
        for i in bedShake.indices where bedShake[i] > 0 { bedShake[i] = max(0, bedShake[i] - dt * 2) }
        for i in extras.indices where extras[i].shake > 0 { extras[i].shake = max(0, extras[i].shake - dt * 2) }
        prints.removeAll { t - $0.t >= 8 }

        // camera: follows the pet, unless you're looking around
        if var tw = camTween {
            tw.t += dt
            let q = min(1, tw.t / tw.d), k = q < 0.5 ? 4 * q * q * q : 1 - pow(-2 * q + 2, 3) / 2
            cam = (tw.fx + (tw.tx - tw.fx) * k, tw.fy + (tw.ty - tw.fy) * k)
            camTween = q >= 1 ? nil : tw
        } else if let g = glide {
            cam = (clampX(cam.x + g.vx * dt), clampY(cam.y + g.vy * dt))
            let k = exp(-dt * 5), next = (vx: g.vx * k, vy: g.vy * k)
            glide = hypot(next.vx, next.vy) < 4 ? nil : next
        } else if follow && pan == nil {
            let tx = clampX(pet.x - Double(viewW) / 2), ty = clampY(pet.y - Double(viewH) * 0.58), k = reduceMotion ? 1 : 1 - exp(-dt * 3.5)
            cam.x += (tx - cam.x) * k
            cam.y += (ty - cam.y) * k
        }

        camMoving = abs(cam.x - camWas.x) + abs(cam.y - camWas.y) > 0.002
        camWas = cam

        var fired: [() -> Void] = []
        for i in effects.indices {
            let was = effects[i].t
            effects[i].t += dt
            if was < 0 && effects[i].t >= 0, let s = effects[i].start { fired.append(s) }
            if effects[i].t >= effects[i].d, let then = effects[i].then { fired.append(then); effects[i].then = nil }
        }
        effects.removeAll { $0.t >= $0.d }
        for f in fired { f() }
        if var m = marker { m.t += dt; marker = m.t > 0.6 ? nil : m }
    }

    private func updatePet(_ dt: Double) {
        let wasUp = pet.hop > 0
        pet.t += dt
        pet.hop = max(0, pet.hop - dt * 2.2)
        let swim = map.inWater(pet.x, pet.y)
        if wasUp && pet.hop == 0 {
            pet.land = 0.2
            if !swim {
                effects.append(Effect(kind: .dust, x: pet.x - 7, y: pet.y, d: 0.35))
                effects.append(Effect(kind: .dust, x: pet.x + 7, y: pet.y, d: 0.35))
            }
        }
        pet.land = max(0, pet.land - dt)
        if pet.dance > 0 {
            pet.dance = max(0, pet.dance - dt)
            pet.face = Int(pet.dance / 0.14) % 2 == 1 ? 1 : -1
            if pet.dance == 0 { hop(0.8) }
        }
        if pet.mode == .nap { pet.nap -= dt; if pet.nap <= 0 { pet.mode = .idle; hop(0.5) } }
        pet.busy = max(0, pet.busy - dt)
        pet.wake = max(0, pet.wake - dt)
        guard !pet.unborn, !away else { return }
        if swim && t - lastBath > 1200 { lastBath = t; onDeed?(.bathe) }
        updateNeeds(dt)
        updateBody(dt)
        updateMurmur(dt)
        if pet.target == nil, !route.isEmpty {
            let next = route.removeFirst()
            pet.target = next
            if route.isEmpty { onArrive = routeEnd; routeEnd = nil }
        }

        if let tgt = pet.target, pet.wake <= 0 {
            // hungry or low, it drags its feet
            let dx = tgt.x - pet.x, dy = tgt.y - pet.y, dist = hypot(dx, dy), sp = (swim ? 30 : low ? 36 : 52) * dt
            if abs(dx) > 0.5 { pet.face = dx > 0 ? 1 : -1 }
            if dist <= sp {
                pet.x = tgt.x
                pet.y = tgt.y
                pet.target = nil
                pet.mode = .idle
                let f = onArrive
                onArrive = nil
                f?()
            } else {
                pet.x += dx / dist * sp
                pet.y += dy / dist * sp
                pet.mode = .walk
                if hypot(pet.x - pet.lastPrint.x, pet.y - pet.lastPrint.y) > 7 && !swim {
                    pet.lastPrint = (pet.x, pet.y)
                    pet.side = -pet.side
                    prints.append((pet.x + pet.side * 3, pet.y + 1, t))
                    if prints.count > 80 { prints.removeFirst() }
                }
                if !swim && Double.random(in: 0..<1) < dt * 8 { effects.append(Effect(kind: .dust, x: pet.x - pet.face * 8, y: pet.y, d: 0.4)) }
                if swim && Double.random(in: 0..<1) < dt * 3 { effects.append(Effect(kind: .smallRing, x: pet.x, y: pet.y - 10, d: 0.7)) }
                if t - pet.lastStep > (swim ? 0.42 : 0.27) {
                    pet.lastStep = t
                    sound.step(map.ground(pet.x, pet.y))
                }
            }
        } else if pet.mode != .sleep && pet.mode != .nap && pet.busy <= 0 && pet.dance <= 0 {
            pet.idle += dt
            if time == .night && pet.idle > 9 {
                pet.idle = 0
                goToBed()
            } else if time != .night && pet.idle > 5 {
                pet.idle = 0
                if Double.random(in: 0..<1) < 0.2 {
                    let P = map.pond
                    walk(to: P.cx + Double.random(in: -0.5...0.5) * P.rx, P.cy + Double.random(in: -0.5...0.5) * P.ry)
                } else { idleAct() }
            }
        }
    }

    private func updateEggs(_ dt: Double) {
        guard !eggs.isEmpty else { return }
        for i in eggs.indices {
            eggs[i].t += dt
            eggs[i].hop = max(0, eggs[i].hop - dt * 2.2)
            eggs[i].wob = max(0, eggs[i].wob - dt * 2.4)
            if eggs[i].leaving { eggs[i].alpha = max(0, eggs[i].alpha - dt * 4) }
        }
        eggKnock -= dt
        switch eggPhase {
        case .pick:
            // now and then one of them knocks, so you know they're alive
            if eggKnock <= 0, let i = eggs.indices.randomElement() {
                eggKnock = 1.4 + Double.random(in: 0..<1)
                eggs[i].wob = 1
                sound.play("tap", volume: 0.18, rate: 0.8)
            }
        case .settle:
            if let i = eggs.firstIndex(where: { !$0.leaving }) {
                eggs[i].x += (map.entry.x - eggs[i].x) * min(1, dt * 8)
            }
        case .wait, .crack:
            if eggKnock <= 0 {
                eggKnock = eggPhase == .crack ? 2.2 : 1.2
                if !eggs.isEmpty { eggs[0].wob = 1 }
                sound.play("tap", volume: 0.2, rate: 0.8)
            }
        case .none, .hatching: break
        }
    }

    // MARK: drawing

    private func draw() {
        guard let c = canvas else { return }
        c.clear()
        c.ctx.saveGState()
        let (ox, oy) = camPixel
        c.ctx.translateBy(x: -ox, y: -oy)
        c.draw(map.ground, 0, 0)
        // ripples drift across the open water
        for p in map.pools { c.draw(WorldArt.frame("world-ripple", Int(t * 3 + p.phase), width: 16), p.x, p.y) }
        // what lies on the water: lily pads, the dock, the boat (flat, so under everything that stands)
        for e in extras where e.kind == .lily { drawExtra(e, c) }
        drawDock(c)
        if let pondLanding, !visiting {
            let x = map.pond.cx + (pondLanding == "reeds" ? -20 : 20)
            let y = map.pond.cy
            for row in 0..<2 { c.draw(WorldArt.tile(map.waterSheet, 0, 12 + row), x - 8, y - 24 + Double(row * 16)) }
            c.draw(WorldArt.sheet("world-boat"), x - 16, y + 4)
            c.draw(WorldArt.sheet(pondLanding == "reeds" ? "world-lily" : "world-i-star"), x - 8, y - 18)
        } else {
            for e in extras where e.kind == .boat { drawExtra(e, c) }
        }
        if bloom < 0.995 && !pet.unborn {
            let p = map.pathAt(bloom)
            c.draw(WorldArt.frame("world-spark", Int(t * 8), width: 10), p.x - 5, p.y - 8 - sin(t * 4).rounded())
        }
        // footprints fade
        let ink = CGColor.hex("#3a2a14")
        for p in prints {
            c.setAlpha(0.28 * (1 - (t - p.t) / 8))
            c.rect(p.x - 1, p.y, 2, 1, ink)
            c.rect(p.x - 1, p.y - 2, 1, 1, ink)
            c.rect(p.x + 1, p.y - 2, 1, 1, ink)
        }
        c.setAlpha(1)
        drawMounds(c)
        if stage >= 1 && !beds.isEmpty { drawSoil(c) }
        if let m = marker {
            let q = m.t / 0.6, r = 3 + q * 7
            c.setAlpha(1 - q)
            c.oval(m.x, m.y, r, r * 0.5, .hex("#fffdf6"))
            c.oval(m.x, m.y, max(0, r - 2), max(0, r * 0.5 - 1), map.theme.grass)
            c.setAlpha(1)
        }
        // everything that stands up, back to front
        var list: [(y: Double, draw: () -> Void)] = []
        for (i, e) in map.things.enumerated() { list.append((e.kind == .basket ? e.y - 24 : e.y, { self.drawThing(e, shake: self.shake[i] ?? 0, c) })) }
        for f in map.flowers where f.u <= bloom { list.append((f.y, { self.drawFlower(f, c) })) }
        for m in wilds { list.append((m.y, { self.drawCritter(m, c) })) }
        list.append((frog.y, { self.drawFrog(c) }))
        if map.henHome != nil { list.append((hen.y, { self.drawHen(c) })) }
        for e in eggs { list.append((e.y, { self.drawEgg(e, c) })) }
        for p in placed { list.append((p.y, { self.drawPlaced(p, c) })) }
        for spot in lureOpen {
            guard let p = map.lureSpot(spot) else { continue }
            list.append((p.y - (spot == "rock" ? 12 : 0), { self.drawSpot(spot, p, c) }))
        }
        for v in visitors {
            guard let p = map.lureSpot(v.spot) else { continue }
            let side: Double = v.index % 2 == 0 ? 1 : -1
            list.append((p.y + 3, { self.drawVisitor(v, x: p.x + side * (22 + Double(v.index / 2) * 14), y: p.y + 3, c) }))
        }
        if stage >= 1 { for i in beds.indices where i < map.beds.count { list.append((map.beds[i].y, { self.drawBed(i, c) })) } }
        for e in extras where e.kind != .lily && e.kind != .boat { list.append((e.y, { self.drawExtra(e, c) })) }
        if map.island == .home && !guest {
            for (id, on) in landmarks { if let p = WorldMap.landmarkSpots[id] { list.append((p.y, { self.drawLandmark(id, on, p, c) })) } }
        }
        if map.island == .home && !guest && body.spring {
            let sp = WorldMap.springSpot
            list.append((sp.y - 1, { self.drawSpring(back: true, c) }))
            list.append((sp.y + 2, { self.drawSpring(back: false, c) }))
        }
        if map.island == .home && !guest {
            let bp = WorldMap.beaconSpot
            list.append((bp.y, { self.drawBeacon(c) }))
            if body.snow > 0 { list.append((WorldMap.snowmanSpot.y, { self.drawSnowman(c) })) }
        }
        if map.island == .home && !guest && body.resting { list.append((map.tent.y + 6, { self.drawRestSign(c) })) }
        if pet.mode != .sleep && !pet.unborn && !away { list.append((pet.y, { self.drawPet(c) })) }
        for item in list.sorted(by: { $0.y < $1.y }) { item.draw() }
        // butterflies flutter above everything on the ground
        if time != .night && rain < 0.3 && map.season != .winter { for f in flies { drawFly(f, c) } }
        for f in effects { drawEffect(f, c) }
        // cloud shadows drift over the ground
        if time != .night && rain < 0.95, let cloud = cloudImage() {
            c.setAlpha(0.07 * (1 - rain))
            for i in 0..<3 {
                let x = (t * Double(5 + i * 2) + Double(i) * 170).truncatingRemainder(dividingBy: map.width + 260) - 170
                let y = 40 + Double(i) * 190 + sin(t * 0.05 + Double(i)) * 20
                c.draw(cloud, x, y, width: 160, height: 72)
            }
            c.setAlpha(1)
        }
        // rain lands on the ground
        if rain > 0.05 {
            let n = Int((4 + 14 * rainLevel).rounded())
            for i in 0..<n {
                let run = t * 1.7 + Double(i) * 0.37, ph = run - run.rounded(.down), sd = Int(run.rounded(.down)) * 31 + i * 17
                let x = cam.x + Double((sd * 73) % 1000) / 1000 * Double(viewW), y = cam.y + Double((sd * 151) % 1000) / 1000 * Double(viewH)
                c.setAlpha(rain * (1 - ph))
                c.draw(WorldArt.frame("world-rainfloor", Int(ph * 3), width: 8), x - 4, y - 4)
            }
            c.setAlpha(1)
        }
        c.ctx.restoreGState()
        drawSky(c)
    }

    /// Light over the whole view: night, dawn, rain, the rainbow, the hatching flash.
    private func drawSky(_ c: PixelCanvas) {
        let W = Double(c.width), H = Double(c.height), all = CGRect(x: 0, y: 0, width: W, height: H)
        let moonlit = overcast || rain > 0.2 ? 0 : moon.lit
        if dark > 0.01 {
            // a full moon lifts the night a little; no moon, the darkest
            c.setAlpha(dark * (1 - 0.16 * moonlit))
            c.ctx.setBlendMode(.multiply)
            // A blue night you can still see the island in (about half the light), the lamps and fire warm against it.
            c.rect(0, 0, W, H, .hex("#727fc4"))
            c.ctx.setBlendMode(.normal)
            c.setAlpha(1)
        }
        if time == .night {
            drawMoon(c, moonlit)
            glow(c, map.tent.x, map.tent.y - 8, 34, .hex("#ffbe5a", goalMet ? 0.55 : 0.22))
            if goalMet { glow(c, 156, 178, 30 + sin(t * 9) * 2, .hex("#ff8c32", 0.5)) }
            for e in extras where e.kind == .lamp { glow(c, e.x + 1, e.y - 24, 20, .hex("#ffd77a", 0.45)) }
            for i in 0..<(map.season == .winter ? 0 : 10) {
                let a = t * 0.8 + Double(i) * 2.1
                let wx = 30 + Double((i * 53) % 200) + sin(a) * 8, wy = 210 + Double((i * 97) % 320) + cos(a * 0.7) * 6
                c.rect((wx - camPixel.x).rounded(), (wy - camPixel.y).rounded(), 1, 1, .hex("#fff096", 0.45 + 0.45 * sin(a * 2.3)))
            }
        } else if time == .dawn {
            c.rect(0, 0, W, H, .hex("#ffaa78", 0.16))
        }
        if rain > 0.01 {
            c.setAlpha(min(1, rain * 1.2) * 0.5)
            c.ctx.setBlendMode(.multiply)
            c.ctx.setFillColor(.hex("#8494b4"))
            c.ctx.fill(all)
            c.ctx.setBlendMode(.normal)
            c.setAlpha(1)
            if !reduceMotion, let drop = WorldArt.frame("world-rain", 0, width: 8) {
                let L = rainLevel, n = Int((90 * L * L + 12 * L).rounded())
                c.setAlpha(0.55 + 0.25 * L)
                for i in 0..<n {
                    let run = rainRun * (1 + Double(i % 5) * 0.15) + Double(i) * 53
                    let cyc = (run / (H + 20)).rounded(.down), y = run.truncatingRemainder(dividingBy: H + 20) - 10
                    let h = sin(Double(i) * 127.1 + cyc * 311.7) * 43758.5453, x0 = (h - h.rounded(.down)) * (W + 40)
                    let x = (x0 - y * 0.18 + W + 40).truncatingRemainder(dividingBy: W + 40) - 20
                    c.draw(drop, x, y)
                }
                c.setAlpha(1)
            }
        }
        if rainbow > 0 && time != .night {
            let a = min(1, rainbow * 3) * min(1, (1 - rain) * 2) * 0.55
            let colors = ["#ff6b6b", "#ffa94d", "#ffe066", "#8ce99a", "#74c0fc", "#b197fc"]
            c.setAlpha(a * 0.8)
            c.ctx.setBlendMode(.screen)
            c.ctx.setLineWidth(3)
            for (i, col) in colors.enumerated() {
                let r = W * 0.7 - Double(i) * 3, cx = W * 0.5, cy = H * 0.34
                c.ctx.setStrokeColor(.hex(col))
                c.ctx.beginPath()
                for k in 0...48 {
                    let ang = Double.pi * (1.02 + 0.96 * Double(k) / 48)
                    let p = CGPoint(x: cx + r * cos(ang), y: cy + r * sin(ang))
                    if k == 0 { c.ctx.move(to: p) } else { c.ctx.addLine(to: p) }
                }
                c.ctx.strokePath()
            }
            c.ctx.setBlendMode(.normal)
            c.setAlpha(1)
        }
        if snow > 0.01 && !reduceMotion { drawSnow(c, W, H) }
        if flash > 0 { c.rect(0, 0, W, H, .hex("#fffdf0", flash)) }
    }

    /// The real moon in the pond (the island is seen from above, so its reflection is where you see it): tonight's
    /// phase (StarNinjas' moon phases, CC0), trembling with the water, a soft light round it.
    private func drawMoon(_ c: PixelCanvas, _ lit: Double) {
        guard moon.phase != 0, lit > 0, dark > 0.3, let m = WorldArt.frame("world-moon", moon.phase, width: 16) else { return }
        let x = map.pond.cx + 8, y = map.pond.cy - 6
        let sx = (x - camPixel.x).rounded(), sy = (y - camPixel.y).rounded()
        glow(c, x, y, 18, .hex("#fff6d0", 0.22 * dark * lit))
        c.setAlpha(min(1, dark) * 0.8)
        let wob = reduceMotion ? 0 : (sin(t * 1.6) * 1.2).rounded()
        // the water breaks the reflection into two halves that sway apart
        if let top = m.cropping(to: CGRect(x: 0, y: 0, width: 16, height: 8)), let bottom = m.cropping(to: CGRect(x: 0, y: 8, width: 16, height: 8)) {
            c.draw(top, sx - 8 + wob, sy - 8)
            c.draw(bottom, sx - 8 - wob, sy)
        }
        if !reduceMotion {
            c.setAlpha(0.35 * dark)
            c.rect(sx - 10 + (sin(t * 2.3) * 3).rounded(), sy + (sin(t * 0.9) * 5).rounded(), 6, 1, map.theme.waterLight)
        }
        c.setAlpha(1)
    }

    /// Snow from the real weather (the kit's flakes, seven sizes), drifting and swaying.
    private func drawSnow(_ c: PixelCanvas, _ W: Double, _ H: Double) {
        c.setAlpha(min(1, snow) * 0.9)
        for i in 0..<46 {
            let h = sin(Double(i) * 91.7) * 43758.5453, r = h - h.rounded(.down)
            let speed = 14 + r * 20, y = (t * speed + Double(i) * 41).truncatingRemainder(dividingBy: H + 16) - 8
            let x = (r * (W + 20) + sin(t * (0.6 + r) + Double(i)) * 7 + W + 20).truncatingRemainder(dividingBy: W + 20) - 10
            c.draw(WorldArt.frame("world-snow", i % 7, width: 8), x.rounded() - 4, y.rounded() - 4)
        }
        c.setAlpha(1)
    }

    /// Spring's petals and autumn's leaves come off the trees now and then and drift down.
    private func drift() {
        guard t > nextDrift else { return }
        nextDrift = t + Double.random(in: 1.4...3.2)
        let sprite: String
        switch map.season {
        case .spring: sprite = "world-petal"
        case .autumn: sprite = "world-leaf-autumn"
        case .summer, .winter: return
        }
        guard !reduceMotion, rain < 0.5, !pet.unborn else { return }
        let vw = Double(viewW), vh = Double(viewH)
        let near = map.things.filter { $0.kind == .tree && $0.x > cam.x - 20 && $0.x < cam.x + vw + 20 && $0.y > cam.y && $0.y < cam.y + vh + 40 }
        guard let tree = near.randomElement() else { return }
        effects.append(Effect(kind: .leaf, x: tree.x + Double.random(in: -14...14), y: tree.y - (tree.big ? 34 : 22), vy: 9, d: 4.5, item: sprite))
    }


    private func glow(_ c: PixelCanvas, _ x: Double, _ y: Double, _ r: Double, _ color: CGColor) {
        let center = CGPoint(x: x - camPixel.x, y: y - camPixel.y)
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color, color.copy(alpha: 0) ?? color] as CFArray, locations: [0, 1]) else { return }
        c.ctx.saveGState()
        c.ctx.setBlendMode(.plusLighter)
        c.ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: r, options: [])
        c.ctx.restoreGState()
    }

    private func cloudImage() -> CGImage? {
        if let cloudShadow { return cloudShadow }
        guard let src = WorldArt.sheet("world-cloud"), let pc = PixelCanvas(width: src.width, height: src.height) else { return nil }
        pc.draw(src, 0, 0)
        pc.ctx.setBlendMode(.sourceIn)
        pc.rect(0, 0, Double(src.width), Double(src.height), .hex("#1c3a2a"))
        cloudShadow = pc.image()
        return cloudShadow
    }

    private func shadow(_ c: PixelCanvas, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double = 2) {
        c.oval(x, y, rx, ry, .hex("#000000", 0.16))
    }

    private func drawThing(_ e: WorldMap.Thing, shake k: Double, _ c: PixelCanvas) {
        let s = k > 0 ? (sin(k * 30) * 2 * k).rounded() : 0
        switch e.kind {
        case .tree:
            if e.big {
                shadow(c, e.x, e.y, 16, 3)
                c.draw(WorldArt.tile("world-nature", map.treeColumn, 18, 3, 3), e.x - 24 + s, e.y - 47)
            } else {
                shadow(c, e.x, e.y, 11, 3)
                c.draw(WorldArt.tile("world-nature", map.smallTree.col, map.smallTree.row, 2, 2), e.x - 16 + s, e.y - 31)
            }
        case .bush:
            shadow(c, e.x, e.y, 8)
            let tile = e.v > 0.75 ? (1, 10) : e.v > 0.5 ? (10, 10) : e.v > 0.25 ? (0, 10) : (6, 10)
            c.draw(WorldArt.tile("world-nature", tile.0, tile.1), e.x - 8 + (s * 0.7).rounded(), e.y - 15)
            if e.v > 0.75 {
                c.draw(WorldArt.sheet("world-i-berry"), e.x - 6 + s, e.y - 12)
                c.draw(WorldArt.sheet("world-i-berry"), e.x, e.y - 9)
            }
        case .rock:
            shadow(c, e.x, e.y, 7)
            c.draw(WorldArt.tile("world-nature", e.v > 0.5 ? 4 : 8, e.v > 0.5 ? 13 : 12), e.x - 8 + (s / 2).rounded(), e.y - 15)
        case .mush:
            c.draw(WorldArt.tile("world-nature", e.v > 0.5 ? 3 : 0, 11), e.x - 8 + (s / 2).rounded(), e.y - 15)
        case .tent:
            if stage >= 3 {
                shadow(c, e.x, e.y + 1, 32, 4)
                c.scaled(about: e.x, e.y, popScale(tentPop), popScale(tentPop)) {
                    c.draw(WorldArt.tile("world-house", 0, 0, 4, 3), e.x - 32, e.y - 47)
                }
            } else {
                shadow(c, e.x, e.y + 1, 24, 4)
                c.draw(WorldArt.tile("world-camp", map.tentColumn, 0, 3, 3), e.x - 24, e.y - 47)
            }
            if time == .night {
                c.setAlpha(goalMet ? 0.55 + 0.08 * sin(t * 6) : 0.25)
                c.rect(e.x - 7, e.y - 14, 14, 11, .hex("#ffcf6a"))
                c.setAlpha(1)
            }
            if pet.mode == .sleep {   // asleep inside
                let white = CGColor.hex("#fffdf6")
                for (i, w) in [(0, 3.0), (1, 4.0)] {
                    let zx = e.x + 8 + Double(i) * 5 + sin(t * 2 + Double(i)), zy = e.y - 24 - Double(i) * 6 - (t * 6 + Double(i) * 4).truncatingRemainder(dividingBy: 6)
                    c.rect(zx, zy, w, 1, white); c.rect(zx + w - 1, zy + 1, 1, 1, white); c.rect(zx, zy + 2, w, 1, white)
                }
            }
        case .board:
            // Ninja Adventure's long sign over its frame (the world's element sheet); a sheet of paper flutters on it
            // while the pet is out.
            shadow(c, e.x, e.y + 1, 20, 3)
            let w = (s / 2).rounded()
            c.draw(WorldArt.tile("world-element", 11, 2, 3, 2), e.x - 24 + w, e.y - 30)
            c.draw(WorldArt.tile("world-element", 11, 1, 3, 1), e.x - 24 + w, e.y - 38)
            if away, let note = WorldArt.sheet("world-i-letter") {
                c.draw(note, e.x - 8 + w, e.y - 46 + (reduceMotion ? 0 : (sin(t * 3) * 1).rounded()))
            }
        case .mailbox:
            shadow(c, e.x, e.y + 1, 7)
            let w = (s / 2).rounded()
            c.draw(WorldArt.tile("world-element", 6, 3, 1, 2), e.x - 8 + w, e.y - 29)
            if giftsWaiting > 0 {
                // the flag is up, and a letter bobs over it
                let ink = CGColor.hex("#2a2418")
                c.rect(e.x + 7 + w, e.y - 30, 1, 8, ink)
                c.rect(e.x + 8 + w, e.y - 30, 5, 3, .hex("#e8414c"))
                c.rect(e.x + 8 + w, e.y - 27, 5, 1, ink)
                c.draw(WorldArt.sheet("world-i-letter"), e.x - 6, e.y - 44 + (reduceMotion ? 0 : (sin(t * 4) * 1.5).rounded()))
            }
        case .basket:
            c.draw(WorldArt.tile("world-camp", 8, 5, 2, 2), e.x - 16, e.y - 22)
            // the snacks on the cloth; the top one wobbles when the basket is touched
            let spots: [(Double, Double)] = [(-6, -8), (3, -12), (5, -4), (-2, -16), (-10, -2), (9, -10)]
            let n = min(snacks, spots.count)
            for k in 0..<n { c.draw(WorldArt.sheet("world-i-onigiri"), e.x + spots[k].0 - 8 + (k == n - 1 ? s / 2 : 0), e.y + spots[k].1 - 12) }
        case .sign:
            shadow(c, e.x, e.y + 1, 7)
            c.draw(WorldArt.tile("world-camp", 7, 5, 1, 2), e.x - 8 + s / 2, e.y - 31)
        case .fire:
            c.draw(WorldArt.tile("world-camp", 12, 5, 2, 2), e.x - 16, e.y - 24)
            if goalMet {
                for i in 0..<3 {
                    let q = (t * 1.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    c.draw(WorldArt.frame("world-fire", Int(q * 12), width: 8), e.x - 4 + Double(i - 1) * 4, e.y - 16 - q * 10)
                }
            }
        }
    }

    /// A scale-in that overshoots a little (the prototype's pop), 1 when it's done.
    private func popScale(_ since: Double) -> Double {
        let age = t - since
        guard !reduceMotion, age >= 0, age < 0.45 else { return age < 0 && !reduceMotion ? 0.01 : 1 }
        let q = age / 0.45 - 1
        return max(0.01, 1 + 2.7 * q * q * q + 1.7 * q * q)
    }

    private func drawExtra(_ e: Extra, _ c: PixelCanvas) {
        let s = e.shake > 0 ? (sin(e.shake * 30) * 2 * e.shake).rounded() : 0
        c.scaled(about: e.x, e.y, popScale(e.pop), popScale(e.pop)) {
            switch e.kind {
            case .overgrowth:
                shadow(c, e.x, e.y, 8)
                let tile = e.v > 0.75 ? (1, 10) : e.v > 0.5 ? (10, 10) : e.v > 0.25 ? (0, 10) : (6, 10)
                c.draw(WorldArt.tile("world-nature", tile.0, tile.1), e.x - 8 + (s * 0.7).rounded(), e.y - 15)
            case .lamp:
                let ink = CGColor.hex("#2a2418"), w = (s * 0.75).rounded(), lit = time == .night
                shadow(c, e.x + 1, e.y, 4, 1)
                c.rect(e.x, e.y - 20, 2, 20, ink)
                c.rect(e.x - 1, e.y - 1, 4, 1, ink)
                c.rect(e.x - 2 + w, e.y - 28, 6, 8, ink)
                c.rect(e.x - 1 + w, e.y - 27, 4, 6, .hex(lit ? "#ffd77a" : "#f2e6c8"))
                c.rect(e.x - 3 + w, e.y - 29, 8, 2, .hex("#c0563f"))
            case .bloom:
                if e.v >= 0 { c.draw(WorldArt.tile("world-nature", Int(e.v), 11), e.x - 8, e.y - 15) }
                else { c.draw(WorldArt.frame("world-daisy", Int(t * 4 + e.phase), width: 16), e.x - 8, e.y - 16) }
            case .fruitTree:
                shadow(c, e.x, e.y, 16, 3)
                c.draw(WorldArt.tile("world-nature", 3, 18, 3, 3), e.x - 24 + s, e.y - 47)
                for (dx, dy) in [(-13.0, -34.0), (6, -38), (-3, -27)] { apple(c, e.x + dx + s, e.y + dy) }
            case .lily:
                c.draw(WorldArt.sheet("world-lily"), e.x - 8 + (sin(t * 0.7 + e.phase) * 1.5).rounded(), e.y - 8 + (sin(t * 0.5 + e.phase) * 1).rounded())
            case .boat:
                let bob = reduceMotion ? 0 : (sin(t * 0.9 + e.phase) * 1.2).rounded()
                c.draw(WorldArt.sheet("world-boat"), e.x - 16, e.y - 8 + bob)
            case .line:
                let w = (s * 1).rounded()
                c.draw(WorldArt.tile("world-element", 11, 2, 3, 2), e.x - 24, e.y - 28)
                c.draw(WorldArt.tile("world-element", 14, 2, 2, 2), e.x - 16 + w, e.y - 28)
            }
        }
    }

    private func apple(_ c: PixelCanvas, _ x: Double, _ y: Double) {
        let red = CGColor.hex("#e8414c")
        c.rect(x, y + 1, 5, 4, red); c.rect(x + 1, y, 3, 1, red); c.rect(x + 1, y + 5, 3, 1, .hex("#c22f3b"))
        c.rect(x + 1, y + 1, 1, 1, .hex("#ff9a9a")); c.rect(x + 2, y - 1, 1, 1, .hex("#6a4a2a")); c.rect(x + 3, y - 1, 2, 1, .hex("#5aa84a"))
    }

    /// Spots worth digging: a mound and a glint.
    private func drawMounds(_ c: PixelCanvas) {
        for d in openMounds {
            let tw = Int(t * 3 + d.x) % 4 == 0
            c.oval(d.x, d.y, 6, 2, .hex("#8a5a2a"))
            c.oval(d.x, d.y - 1, 4, 1, .hex("#b07a3e"))
            c.rect(d.x - 3, d.y - 1, 1, 1, .hex("#d8a868"))
            c.rect(d.x + 2, d.y, 1, 1, .hex("#d8a868"))
            let glint = CGColor.hex("#fff6c8"), sy = d.y - 7 - (reduceMotion ? 0 : (sin(t * 3 + d.x) * 1.5).rounded())
            c.rect(d.x, sy - (tw ? 2 : 1), 1, tw ? 5 : 3, glint)
            c.rect(d.x - (tw ? 2 : 1), sy, tw ? 5 : 3, 1, glint)
        }
    }

    private func drawSoil(_ c: PixelCanvas) {
        let g = map.garden
        for j in 0..<g.rows {
            for i in 0..<g.cols {
                c.draw(WorldArt.tile("world-field", i == 0 ? 0 : i == g.cols - 1 ? 2 : 1, j == 0 ? 0 : j == g.rows - 1 ? 2 : 1), g.x + Double(i * 16), g.y + Double(j * 16))
            }
        }
    }

    private func drawPlaced(_ p: Placed, _ c: PixelCanvas) {
        guard let im = WorldArt.sheet("world-i-\(p.item)") else { return }
        let age = t - (placedBorn[p.id] ?? -9), b = reduceMotion ? 0 : (max(0, sin(min(1, age / 0.45) * .pi)) * 6).rounded()
        shadow(c, p.x, p.y, 5, 1)
        c.draw(im, p.x - Double(im.width / 2), p.y - Double(im.height) - b)
        if p.item == "star" && time == .night {
            c.setAlpha(0.3 + 0.15 * sin(t * 3))
            c.oval(p.x, p.y - 6, 7, 7, .hex("#ffe678"))
            c.setAlpha(1)
        }
    }

    /// A place to set things out: the big rock under it (the rock place), what's there, or a faint ring while empty.
    private func drawSpot(_ spot: String, _ p: (x: Double, y: Double), _ c: PixelCanvas) {
        var top = p.y
        if spot == "rock" {
            c.draw(WorldArt.tile("world-nature", 14, 8, 2, 2), p.x - 16, p.y - 24)
            top = p.y - 14
        }
        let items = lure[spot] ?? []
        if items.isEmpty {
            c.setAlpha(0.35 + (reduceMotion ? 0 : 0.15 * sin(t * 2)))
            c.oval(p.x, top - 1, 8, 4, .hex("#fffdf6"))
            c.oval(p.x, top - 1, 6, 2.5, spot == "rock" ? .hex("#a0785a") : map.theme.grass)
            c.setAlpha(1)
            return
        }
        for (i, item) in items.enumerated() {
            guard let im = WorldArt.sheet("world-i-\(item)") else { continue }
            let x = p.x + (items.count == 1 ? 0 : i == 0 ? -9 : 9)
            shadow(c, x, top, 5, 1)
            c.draw(im, x - Double(im.width / 2), top - Double(im.height))
        }
    }

    /// A visitor by a place: one of the wild ones, popping in the first time it's drawn, then idling.
    private func drawVisitor(_ v: Visitor, x: Double, y: Double, _ c: PixelCanvas) {
        let name = "wild-\(v.species)"
        guard WorldArt.sheet(name) != nil else { return }
        let age = t - (visitorBorn[v.key] ?? -9)
        let pop = reduceMotion ? 0 : (max(0, sin(min(1, age / 0.5) * .pi)) * 10).rounded()
        if age < 0.6 && !reduceMotion { c.setAlpha(min(1, age / 0.3)) }
        shadow(c, x, y, 9, 3)
        let foot = Double(WorldArt.footY(name)), cell = WorldArt.cell(name), k = WorldArt.scale(name)
        c.draw(WorldArt.frame(name, reduceMotion ? 0 : Int(t * 4), width: cell), x - Double(cell) * k / 2, y - foot + 1 - pop,
               flip: x > (map.lureSpot(v.spot)?.x ?? x), scale: k)
        c.setAlpha(1)
        if v.shiny && !reduceMotion {
            c.draw(WorldArt.frame("world-spark", Int(t * 8), width: 10), x + 6, Double(WorldArt.topY(name)) - foot + y - 4)
        }
    }

    private func drawBed(_ i: Int, _ c: PixelCanvas) {
        let b = map.beds[i], st = stage(beds[i])
        let k = bedShake[i], sx = k > 0 ? (sin(k * 30) * 1.2 * k).rounded() : 0
        // a pop when it changes look
        let grow = popScale(bedPop[i])
        c.scaled(about: b.x, b.y, grow, grow) {
            switch st {
            case 0: c.draw(WorldArt.tile("world-nature", 2, 11), b.x - 8 + sx, b.y - 14)
            case 1: c.draw(WorldArt.tile("world-nature", 8, 10), b.x - 8 + sx, b.y - 14)
            case 2: c.draw(WorldArt.tile("world-nature", 9, 10), b.x - 8 + sx, b.y - 15)
            case 3:
                if let crop = beds[i].crop, let im = WorldArt.sheet("world-i-\(crop)") {
                    let bob = reduceMotion ? 0 : (sin(t * 3 + b.x) * 0.8).rounded()
                    c.draw(im, b.x - Double(im.width / 2) + sx, b.y - Double(im.height) - 1 + bob)
                }
                if Int(t * 2 + b.x) % 3 == 0 {
                    c.rect(b.x + 4, b.y - 16, 1, 3, .hex("#fff6c8"))
                    c.rect(b.x + 3, b.y - 15, 3, 1, .hex("#fff6c8"))
                }
            default:
                c.rect(b.x - 3, b.y - 5, 2, 1, .hex("#9a5326"))
                c.rect(b.x + 1, b.y - 5, 2, 1, .hex("#9a5326"))
            }
        }
    }

    private func drawFlower(_ f: WorldMap.Flower, _ c: PixelCanvas) {
        if bloom - f.u < 0.02 {
            c.draw(WorldArt.tile("world-nature", 2, 11), f.x - 8, f.y - 14)           // the newest are still sprouts
        } else if let k = f.tile {
            c.draw(WorldArt.tile("world-nature", k.0, k.1), f.x - 8, f.y - 15)
        } else {
            c.draw(WorldArt.frame("world-daisy", Int(t * 4 + f.phase), width: 16), f.x - 8, f.y - 16)
        }
    }

    private func drawEmote(_ e: Emote?, x: Double, headY: Double, _ c: PixelCanvas) {
        guard let e, t <= e.until else { return }
        let names = ["heart": "world-emote27", "note": "world-emote6", "bang": "world-emote22", "q": "world-emote23", "z": "world-emote28", "star": "world-emote29", "sweat": "world-emote13", "dots": "world-emote20"]
        guard let name = e.kind == "hungry" ? "world-i-onigiri" : names[e.kind], let im = WorldArt.sheet(name) else { return }
        let age = t - e.at, pop = reduceMotion ? 0 : (max(0, 1 - age / 0.15) * 4).rounded(), left = e.until - t
        if left < 0.15 && !reduceMotion { c.setAlpha(left / 0.15) }
        c.draw(im, x + 3, headY - Double(im.height) - 1 + pop)
        c.setAlpha(1)
    }

    private func drawPet(_ c: PixelCanvas) {
        let swim = map.inWater(pet.x, pet.y)
        let b = pet.hop > 0 ? (sin(pet.hop * .pi) * 10 * min(1, pet.hop)).rounded() : 0
        var action = "idle", fps = 4.0
        if pet.mode == .walk { action = "happy"; fps = 9 }
        if pet.hop > 0 || pet.dance > 0 { action = "happy"; fps = 10 }
        if pet.wake > 0 { action = "sleepy"; fps = 4 }
        if pet.mode == .nap { action = "sleep"; fps = 2 }
        let sheet = "\(pet.sheet)-\(action)", foot = Double(WorldArt.footY(sheet))
        let cell = WorldArt.cell(sheet), k = WorldArt.scale(sheet)
        let f = Int(reduceMotion ? 0 : pet.t * fps)
        let bob = pet.mode == .walk && !swim && !reduceMotion ? (abs(sin(pet.t * 14)) * 2).rounded() : 0
        let x = pet.x - Double(cell) * k / 2, y = pet.y - foot + 1 - b - bob
        let flip = pet.face < 0
        let head = foot - Double(WorldArt.topY(sheet))
        if swim {
            c.draw(WorldArt.frame(sheet, f, width: cell, height: Int((foot - 16) / k)), x, y + 8, flip: flip, scale: k)
            c.rect(pet.x - 14, pet.y - 9, 28, 1, map.theme.waterLight)
            c.rect(pet.x - 10 + sin(t * 5) * 2, pet.y - 8, 20, 1, map.theme.waterDark)
        } else {
            shadow(c, pet.x, pet.y, 12 - min(4, b / 3), 3)
            // squash when it lands, stretch on the way up
            var sx = 1.0, sy = 1.0
            if !reduceMotion {
                if pet.land > 0 {
                    let k = sin(pet.land / 0.2 * .pi)
                    sx = 1 + 0.12 * k
                    sy = 1 - 0.12 * k
                } else if pet.hop > 0 && pet.hop > pet.hopMax * 0.7 {
                    sx = 0.93
                    sy = 1.08
                }
            }
            let img = WorldArt.frame(sheet, f, width: cell)
            if sx == 1 && sy == 1 {
                c.draw(img, x, y, flip: flip, scale: k)
            } else {
                c.scaled(about: pet.x.rounded(), (y + foot - 1).rounded(), sx, sy) { c.draw(img, x, y, flip: flip, scale: k) }
            }
        }
        drawLine(c)
        if !swim { drawBodyMarks(c, headY: pet.y - max(36, head + 4) - b, footY: pet.y - b) }
        // Over its head, however tall it has grown (the blob's head was 36 up).
        drawEmote(pet.emote, x: pet.x, headY: pet.y - max(36, head + 4) - b + (swim ? 8 : 0), c)
    }

    /// What the body says, on the pet (§5.2–5.3): a plaster on its side; a blanket round it on a blanket day; and over
    /// its head its own small cloud, misty, or with a few drops falling.
    private func drawBodyMarks(_ c: PixelCanvas, headY: Double, footY: Double) {
        let x = pet.x.rounded()
        if body.plaster {
            let px = x + 7, py = (footY - 16).rounded()
            c.rect(px - 3, py, 7, 3, .hex("#f2d0a4"))
            c.rect(px, py - 2, 1, 7, .hex("#f2d0a4"))
            c.rect(px - 1, py + 1, 3, 1, .hex("#d9a877"))
        }
        if body.weather >= 3 {
            let w = 26.0, y = (footY - 13).rounded()
            c.rect(x - w / 2, y, w, 11, .hex("#c0504d"))
            for i in stride(from: 0.0, to: w, by: 6) { c.rect(x - w / 2 + i, y, 2, 11, .hex("#e8c26a", 0.8)) }
            c.rect(x - w / 2, y + 4, w, 2, .hex("#e8c26a", 0.8))
        }
        if let aura = body.aura, pet.mode != .nap { drawAura(aura, x: x, footY: footY, headY: headY, c) }
        guard body.weather >= 1, pet.mode != .nap else { return }
        let cy = (headY - 14 + (reduceMotion ? 0 : sin(t * 1.5) * 1.5)).rounded()
        let grey: CGColor = body.weather >= 2 ? .hex("#9aa3ad") : .hex("#d8dde2", 0.9)
        c.oval(x - 6, cy, 7, 4, grey); c.oval(x + 5, cy + 1, 6, 4, grey); c.oval(x, cy - 3, 6, 4, grey)
        if body.weather >= 2 {
            for i in 0..<3 {
                let phase = reduceMotion ? 0.5 : (t * 1.6 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
                c.rect(x - 6 + Double(i) * 6, cy + 5 + (phase * 12).rounded(), 1, 2, .hex("#5aa7e6", 1 - phase))
            }
        }
    }

    /// Four motes of yesterday's best echo drifting up its sides and fading; still, half-way up, with Reduce Motion.
    private func drawAura(_ type: String, x: Double, footY: Double, headY: Double, _ c: PixelCanvas) {
        let hex: String = switch type {
        case "grass": "#6cc478"
        case "water": "#67a6ee"
        case "fire": "#f2875e"
        case "electric": "#f0c53f"
        case "ground": "#c79d6b"
        case "fighting": "#e0675f"
        case "flying": "#93b8ea"
        case "shadow": "#9585d0"
        default: "#ffffff"
        }
        let height = max(18, footY - headY)
        for i in 0..<4 {
            let phase = reduceMotion ? 0.5 : (t * 0.45 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1)
            let side: Double = i.isMultiple(of: 2) ? -1 : 1
            let mx = x + side * (10 + Double(i % 3) * 3) + (reduceMotion ? 0 : sin(t * 2 + Double(i)) * 1.5)
            let my = footY - 4 - phase * height
            let alpha = phase < 0.2 ? phase * 5 : 1 - (phase - 0.2) / 0.8
            c.rect(mx.rounded(), my.rounded(), 2, 2, .hex(hex, 0.9 * alpha))
        }
    }

    /// The hot spring: the rim and water behind the pet, then the front lip over its lower half when it soaks.
    private func drawSpring(back: Bool, _ c: PixelCanvas) {
        let p = WorldMap.springSpot, stone = CGColor.hex("#9a968c"), dark = CGColor.hex("#6e6a62")
        if back {
            c.oval(p.x, p.y, 20, 10, dark)
            c.oval(p.x, p.y, 18, 8, stone)
            c.oval(p.x, p.y, 15, 6, .hex("#7fd0d8"))
            c.oval(p.x - 4, p.y - 2, 6, 2, .hex("#c4eef2"))
        } else {
            c.rect(p.x - 18, p.y + 2, 36, 4, stone)
            c.rect(p.x - 15, p.y + 1, 30, 2, .hex("#7fd0d8", 0.85))
            c.rect(p.x - 18, p.y + 6, 36, 1, dark)
        }
    }

    /// The winter snowman: two snowballs, coal eyes, a carrot; a red scarf at stage 2; a little one beside it at 3.
    private func drawSnowman(_ c: PixelCanvas) {
        let p = WorldMap.snowmanSpot, snow = CGColor.hex("#f4f8fb"), shade = CGColor.hex("#c9d6e2"), coal = CGColor.hex("#2b2b33")
        func man(_ x: Double, _ y: Double, _ k: Double) {
            c.oval(x, y + 1, 9 * k, 3 * k, .hex("#000000", 0.15))
            c.oval(x, y - 7 * k, 8 * k, 7 * k, shade)
            c.oval(x - 1, y - 8 * k, 7 * k, 6 * k, snow)
            c.oval(x, y - 18 * k, 6 * k, 5 * k, shade)
            c.oval(x - 1, y - 19 * k, 5 * k, 4 * k, snow)
            c.rect(x - 3 * k, (y - 20 * k).rounded(), 1, 1, coal)
            c.rect(x + 1 * k, (y - 20 * k).rounded(), 1, 1, coal)
            c.rect(x, (y - 18 * k).rounded(), max(2, 3 * k), 1, .hex("#ef8a2e"))
            c.rect(x, (y - 10 * k).rounded(), 1, 1, coal); c.rect(x, (y - 7 * k).rounded(), 1, 1, coal)
        }
        man(p.x, p.y, 1)
        if body.snow >= 2 {
            c.rect(p.x - 6, p.y - 14, 12, 2, .hex("#d8433b"))
            c.rect(p.x + 3, p.y - 13, 2, 5, .hex("#d8433b"))
            c.rect(p.x + 3, p.y - 9, 2, 1, .hex("#a82f29"))
        }
        if body.snow >= 3 { man(p.x + 14, p.y + 2, 0.6) }
    }

    /// The lighthouse everyone lights together: a striped tower on a rock; its lamp brightens towards the week's target,
    /// and once everyone has lit it a beam sweeps round (still, only glowing, with Reduce Motion).
    private func drawBeacon(_ c: PixelCanvas) {
        let p = WorldMap.beaconSpot, white = CGColor.hex("#f1ede4"), red = CGColor.hex("#c8453c"), dark = CGColor.hex("#4a4038")
        c.oval(p.x, p.y + 2, 14, 5, .hex("#7d786e"))
        c.oval(p.x, p.y, 12, 4, .hex("#9a968c"))
        for i in 0..<5 {
            let w = 12.0 - Double(i), y = p.y - 6 - Double(i) * 7
            c.rect(p.x - w / 2, y - 7, w, 7, i % 2 == 0 ? white : red)
        }
        c.rect(p.x - 6, p.y - 43, 12, 2, dark)
        let top = p.y - 50, glow = 0.25 + 0.75 * min(1, max(0, body.beacon))
        c.rect(p.x - 4, top, 8, 7, .hex("#ffe27a", glow))
        c.rect(p.x - 4, top, 1, 7, dark); c.rect(p.x + 3, top, 1, 7, dark)
        c.rect(p.x - 5, top - 3, 10, 3, red)
        c.rect(p.x - 1, top - 5, 2, 2, dark)
        guard body.beaconLit else { return }
        let cx = p.x, cy = top + 3
        c.oval(cx, cy, 9, 7, .hex("#ffe27a", 0.25))
        guard !reduceMotion else { return }
        let a = t * 1.1
        for side in [0.0, Double.pi] {
            let dx = cos(a + side), dy = sin(a + side) * 0.45
            for i in 1...12 {
                let r = Double(i) * 4 + 4
                c.rect((cx + dx * r).rounded(), (cy + dy * r).rounded(), 3, 2, .hex("#ffe27a", 0.6 * (1 - Double(i) / 13)))
            }
        }
    }

    /// A little board by the tent while resting: a bed and "Zz".
    private func drawRestSign(_ c: PixelCanvas) {
        let x = map.tent.x + 26, y = map.tent.y + 6, wood = CGColor.hex("#a0703c"), ink = CGColor.hex("#3d2a18")
        c.rect(x, y - 14, 2, 14, wood)
        c.rect(x - 7, y - 22, 16, 10, wood)
        c.rect(x - 6, y - 21, 14, 8, .hex("#d9b27c"))
        c.rect(x - 4, y - 17, 6, 2, ink); c.rect(x - 4, y - 19, 2, 2, ink)
        c.rect(x + 3, y - 20, 3, 1, ink); c.rect(x + 4, y - 19, 1, 1, ink); c.rect(x + 3, y - 18, 3, 1, ink)
    }

    private func drawCritter(_ m: WorldEngine.Critter, _ c: PixelCanvas) {
        let b = m.hop > 0 ? (sin(m.hop * .pi) * 8 * min(1, m.hop)).rounded() : 0
        let moving = hypot(m.tx - m.x, m.ty - m.y) > 1
        shadow(c, m.x, m.y, 10, 3)
        let foot = Double(WorldArt.footY(m.name)), cell = WorldArt.cell(m.name), k = WorldArt.scale(m.name)
        let bob = moving && !reduceMotion ? abs(sin(m.t * 10)).rounded() : 0
        c.draw(WorldArt.frame(m.name, reduceMotion ? 0 : Int(m.t * 4), width: cell), m.x - Double(cell) * k / 2, m.y - foot + 1 - b - bob, flip: m.face < 0, scale: k)
        drawEmote(m.emote, x: m.x, headY: m.y - max(34, foot - Double(WorldArt.topY(m.name)) + 2) - b, c)
    }

    private func drawFrog(_ c: PixelCanvas) {
        guard !frog.hidden else { return }
        let z = frog.z.rounded()
        c.oval(frog.x, frog.y, 5 - min(2, z / 5), 1, .hex("#000000", 0.16))
        c.draw(WorldArt.frame("world-frog", frog.jump != nil ? 1 : 0, width: 16), frog.x - 8, frog.y - z - 15, flip: frog.face < 0)
        if time == .night { sleepZ(c, frog.x, frog.y) }
    }

    private func drawHen(_ c: PixelCanvas) {
        let moving = hypot(hen.tx - hen.x, hen.ty - hen.y) > 1
        c.oval(hen.x, hen.y, 5, 1, .hex("#000000", 0.16))
        var f = 0
        if moving { f = Int(hen.t * 8) % 2 } else if hen.peck > 0 { f = Int(hen.t * 6) % 2 }
        let bob = moving && !reduceMotion ? Double(Int(hen.t * 8) % 2) : 0
        c.draw(WorldArt.frame("world-chicken", f, width: 16), hen.x - 8, hen.y - bob - 15, flip: hen.face < 0)
        if time == .night { sleepZ(c, hen.x, hen.y) }
    }

    private func sleepZ(_ c: PixelCanvas, _ x: Double, _ y: Double) {
        let zy = y - 20 - (t * 5).truncatingRemainder(dividingBy: 5), white = CGColor.hex("#fffdf6")
        c.rect(x + 4, zy, 2, 1, white); c.rect(x + 5, zy + 1, 1, 1, white); c.rect(x + 4, zy + 2, 2, 1, white)
    }

    private func drawFly(_ f: Fly, _ c: PixelCanvas) {
        let x = f.x.rounded(), y = (f.y - f.z).rounded(), open = Int(f.t * (f.flee > 0 ? 18 : 9)) % 2 == 0
        c.rect(x - 1, f.y.rounded(), 3, 1, .hex("#000000", 0.18))
        if open {
            c.rect(x - 3, y - 2, 3, 3, f.colors.0); c.rect(x + 1, y - 2, 3, 3, f.colors.0)
            c.rect(x - 2, y + 1, 2, 2, f.colors.1); c.rect(x + 1, y + 1, 2, 2, f.colors.1)
        } else {
            c.rect(x - 1, y - 3, 1, 3, f.colors.0); c.rect(x + 1, y - 3, 1, 3, f.colors.0)
        }
        c.rect(x, y - 2, 1, 5, .hex("#2a2418"))
    }

    private func drawEgg(_ e: Egg, _ c: PixelCanvas) {
        guard e.alpha > 0 else { return }
        let name = "egg-\(e.type)", b = (sin(e.hop * .pi) * 10).rounded(), foot = Double(WorldArt.footY(name))
        let w = e.wob > 0 && !reduceMotion ? sin(e.wob * 22) * 0.22 * e.wob : 0
        let sh = e.shaking ? (Int(t * 30) % 2 == 0 ? 1.0 : -1.0) : 0
        c.setAlpha(e.alpha)
        c.oval(e.x, e.y, 10 - min(4, b / 3), 3, .hex("#000000", 0.16))
        c.ctx.saveGState()
        c.ctx.translateBy(x: e.x.rounded() + sh, y: (e.y - b).rounded())
        c.ctx.rotate(by: w)
        c.draw(WorldArt.frame(name, reduceMotion ? 0 : Int(e.t * 3), width: 48), -24, -foot + 1)
        // cracks: a jagged line that grows with each knock
        let mid = -((foot - Double(WorldArt.topY(name))) * 0.5).rounded()
        let pts: [(Double, Double)] = [(-7, mid + 1), (-4, mid - 2), (-1, mid + 1), (2, mid - 2), (5, mid + 1), (7, mid - 1)]
        let ink = CGColor.hex("#2a2418")
        for i in 0..<min(pts.count - 1, e.cracks * 2) {
            let (x0, y0) = pts[i], (x1, y1) = pts[i + 1]
            for s in 0...3 { c.rect(x0 + (x1 - x0) * Double(s) / 3, y0 + (y1 - y0) * Double(s) / 3, 1, 1, ink) }
        }
        c.ctx.restoreGState()
        c.setAlpha(1)
    }

    private func drawEffect(_ f: Effect, _ c: PixelCanvas) {
        guard f.t >= 0 else { return }
        let q = f.t / f.d
        switch f.kind {
        case .dust:
            c.setAlpha(0.5 * (1 - q))
            c.rect(f.x - 1, f.y - 2 - q * 3, 3, 2, .hex("#fffdf6"))
        case .ring, .smallRing:
            c.setAlpha(1 - q)
            let small = f.kind == .smallRing, r = (small ? 6 : 10) + q * (small ? 6 : 14)
            c.oval(f.x, f.y, r, r * 0.35, map.theme.waterLight)
            c.oval(f.x, f.y, r - 1, r * 0.35 - 1, map.theme.water)
        case .drop:
            c.setAlpha(1 - q)
            c.rect(f.x + f.vx * f.t, f.y + f.vy * f.t + 80 * f.t * f.t, 1, 2, map.theme.waterLight)
        case .shell:
            c.setAlpha(1 - q)
            c.rect(f.x + f.vx * f.t, f.y + f.vy * f.t + 90 * f.t * f.t, 2, 2, .hex("#fffdf6"))
        case .heart:
            c.setAlpha(1 - q * q)
            heart(c, f.x - 2, f.y + f.vy * f.t * 2)
        case .note:
            c.setAlpha(1 - q)
            c.draw(WorldArt.sheet("world-emote6"), f.x + sin(f.t * 8) * 3, f.y + f.vy * f.t * 2)
        case .spark:
            c.draw(WorldArt.frame("world-spark", Int(q * 7), width: 10), f.x - 5, f.y + f.vy * f.t * 2 - 4)
        case .leaf:
            c.setAlpha(min(1, (1 - q) * 3))
            let leaf = f.item ?? (map.season == .autumn ? "world-leaf-autumn" : "world-leaf")
            c.draw(WorldArt.frame(leaf, Int(f.t * 8), width: 12), f.x - 6 + sin(f.t * 5) * 5, f.y + q * 30 + f.vy * f.t)
        case .smoke:
            c.setAlpha(0.85)
            c.draw(WorldArt.frame("world-smoke", Int(q * 6), width: 32), f.x - 16, f.y - 26)
        case .rise:
            // out of the ground in a little arc
            let k = 1 - pow(1 - min(1, q), 3)
            if let name = f.item, let im = WorldArt.sheet(name) { c.draw(im, f.x - Double(im.width / 2), f.y - Double(im.height) - sin(k * .pi * 0.9) * 26 - k * 6) }
        case .fall:
            let k = pow(min(1, q), 2)
            if let name = f.item, let im = WorldArt.sheet(name) { c.draw(im, f.x - Double(im.width / 2), f.y + (f.y1 - f.y) * k - Double(im.height)) }
        case .steam:
            // a soft puff drifting up and widening
            c.setAlpha(0.5 * (1 - q))
            let r = 2 + q * 4
            c.oval(f.x + sin(f.t * 3) * 2, f.y + f.vy * f.t * 2, r, r * 0.7, .hex("#fffdf6"))
        case .up:
            // a green arrow rising: it grew stronger overnight
            c.setAlpha(min(1, (1 - q) * 3))
            let x = f.x.rounded(), y = (f.y + f.vy * f.t * 2).rounded(), g = CGColor.hex("#3fbf4f"), l = CGColor.hex("#b8f5a0")
            c.rect(x - 1, y, 3, 1, g); c.rect(x - 2, y + 1, 5, 1, g); c.rect(x - 3, y + 2, 7, 1, g)
            c.rect(x - 1, y + 3, 3, 5, g); c.rect(x, y + 1, 1, 6, l)
        case .dirt:
            c.setAlpha(1 - q)
            c.rect(f.x + f.vx * f.t, f.y + f.vy * f.t + 90 * f.t * f.t, 2, 1, .hex("#8a5a2a"))
        case .flight:
            // eased along an arc (the prototype's gift and apple)
            let k0 = min(1, q), k = k0 < 0.5 ? 4 * k0 * k0 * k0 : 1 - pow(-2 * k0 + 2, 3) / 2
            let x = f.x + (f.x1 - f.x) * k, y = f.y + (f.y1 - f.y) * k - sin(k * .pi) * 22
            if let name = f.item, let im = WorldArt.sheet(name) { c.draw(im, x - Double(im.width / 2), y - Double(im.height) + 2) }
        case .fish:
            let k = min(1, q), x = f.x + (f.x1 - f.x) * k, y = f.y - sin(k * .pi) * 20
            c.ctx.saveGState()
            c.ctx.translateBy(x: x.rounded(), y: y.rounded())
            c.ctx.rotate(by: (k - 0.5) * -2.2)
            c.draw(WorldArt.frame("world-fish", k < 0.5 ? 0 : 1, width: 16), -8, -8, flip: f.x1 < f.x)
            c.ctx.restoreGState()
        }
        c.setAlpha(1)
    }

    /// Landmarks in pixels (no art to use): a sunflower patch whose heads follow the day when lit and droop when not;
    /// a stone lantern that glows at night when lit, with a streak on the water; a vane that spins when lit.
    private func drawLandmark(_ id: String, _ on: Bool, _ p: (x: Double, y: Double), _ c: PixelCanvas) {
        let x = p.x.rounded(), y = p.y.rounded()
        switch id {
        case "sunflower":
            let stem = CGColor.hex("#4f9a3c"), leaf = CGColor.hex("#62b04a")
            let petal = on ? CGColor.hex("#f8c62a") : CGColor.hex("#c4a052"), seed = CGColor.hex("#6b4420")
            let hour = Double(Calendar.current.component(.hour, from: .now))
            // Lit heads lean toward the sun (east in the morning, west in the evening); unlit ones droop.
            let lean = on ? max(-2, min(2, ((hour - 13) / 3).rounded())) : 0
            for (i, o) in [(-14.0, 0.0), (-4.0, -4.0), (6.0, 1.0), (14.0, -3.0), (-9.0, 8.0), (9.0, 9.0)].enumerated() {
                let sx = x + o.0, sy = y + o.1, h = 13.0 + Double(i % 3) * 2
                shadow(c, sx, sy, 4, 1)
                c.rect(sx, sy - h, 1, h, stem)
                c.rect(sx + 1, sy - h / 2, 2, 1, leaf)
                let hx = sx + lean, hy = sy - h - (on ? 4 : 1)
                c.rect(hx - 2, hy - 1, 5, 5, petal); c.rect(hx - 3, hy, 7, 3, petal)
                c.rect(hx - 1, hy, 3, 3, seed)
            }
        case "lantern":
            let stone = CGColor.hex("#9a968c"), dark = CGColor.hex("#6e6a62")
            shadow(c, x, y, 7, 2)
            c.rect(x - 5, y - 3, 10, 3, dark)
            c.rect(x - 1, y - 9, 3, 6, stone)
            c.rect(x - 4, y - 16, 9, 7, stone)
            let night = time == .night || time == .dawn
            let glow = on && night
            c.rect(x - 2, y - 15, 5, 5, glow ? CGColor.hex("#ffd760") : dark)
            c.rect(x - 6, y - 18, 13, 2, stone); c.rect(x - 1, y - 20, 3, 2, stone)
            if glow {
                c.setAlpha(0.18 + 0.06 * sin(t * 2))
                c.oval(x, y - 13, 14, 12, .hex("#ffe08a"))
                c.setAlpha(0.35)
                c.rect(x - 14, y + 4, 10, 1, .hex("#ffe08a")); c.rect(x - 11, y + 6, 6, 1, .hex("#ffe08a"))
                c.setAlpha(1)
            }
        default:
            let iron = CGColor.hex("#4a4448")
            shadow(c, x, y, 5, 1)
            c.rect(x, y - 26, 1, 26, iron)
            c.rect(x - 2, y - 2, 5, 2, iron)
            // The arrow spins when lit, else points the way the wind last blew.
            let a = on && !reduceMotion ? t * 2.4 : 0.6
            let dx = cos(a) * 7, dy = sin(a) * 2
            c.rect(x + min(0, dx), y - 24 + min(0, dy), max(1, abs(dx)), 1, iron)
            c.rect(x + dx - 1, y - 25 + dy, 3, 3, .hex("#d9503f"))
            c.rect(x - dx - 1, y - 24 - dy, 2, 2, iron)
            c.rect(x - 1, y - 28, 3, 2, iron)
        }
    }

    private func heart(_ c: PixelCanvas, _ x: Double, _ y: Double) {
        let red = CGColor.hex("#ff5c7a")
        c.rect(x, y, 2, 1, red); c.rect(x + 3, y, 2, 1, red); c.rect(x - 1, y + 1, 7, 2, red)
        c.rect(x, y + 3, 5, 1, red); c.rect(x + 1, y + 4, 3, 1, red); c.rect(x + 2, y + 5, 1, 1, red)
        c.rect(x, y + 1, 1, 1, .hex("#ffd0da"))
    }
}
