import CoreGraphics
import Foundation

/// Runs the small world frame by frame (docs/design/14): the pet walks where you tap, the camera follows it, a drag
/// looks around and glides on. Everything is drawn into a bitmap of world pixels, the way the prototype draws into
/// its canvas (design/mockups/world/index.html); the view shows it 2 points per pixel.
@MainActor
final class WorldEngine {
    static let scale = 2.0

    struct Pet {
        var sheet: String
        var x = 0.0, y = 0.0
        var target: (x: Double, y: Double)?
        var face = 1.0
        var walking = false
        var t = 0.0
        var hop = 0.0, hopMax = 1.0, land = 0.0
        var lastPrint = (x: 0.0, y: 0.0)
        var side = 1.0
    }

    private struct Effect {
        enum Kind { case dust, ring }
        let kind: Kind
        let x: Double, y: Double
        var t = 0.0
        let d: Double
    }

    let map: WorldMap
    var pet: Pet
    /// 0…1: how far up the path today's flowers have opened.
    var bloom = 0.0
    var reduceMotion = false

    private(set) var t = 0.0
    private var cam = (x: 0.0, y: 0.0)
    private var follow = true
    private var glide: (vx: Double, vy: Double)?
    private var pan: (cx: Double, cy: Double)?
    private var marker: (x: Double, y: Double, t: Double)?
    private var prints: [(x: Double, y: Double, t: Double)] = []
    private var effects: [Effect] = []
    private var shake: [Int: Double] = [:]
    private var last: Date?
    private var canvas: PixelCanvas?
    private var viewW = 0, viewH = 0

    init(petSheet: String) {
        map = WorldMap()
        pet = Pet(sheet: petSheet)
        pet.x = map.entry.x
        pet.y = map.entry.y
    }

    // MARK: size and camera

    private func resize(_ size: CGSize) {
        let w = Int((size.width / Self.scale).rounded(.up)), h = Int((size.height / Self.scale).rounded(.up))
        guard w > 0, h > 0, w != viewW || h != viewH else { return }
        let first = viewW == 0
        viewW = w
        viewH = h
        canvas = PixelCanvas(width: w, height: h)
        if first { snapCamera() }
    }

    private func clampX(_ x: Double) -> Double { max(0, min(map.width - Double(viewW), x)) }
    private func clampY(_ y: Double) -> Double { max(0, min(map.height - Double(viewH), y)) }
    private func snapCamera() { cam = (clampX(pet.x - Double(viewW) / 2), clampY(pet.y - Double(viewH) * 0.58)) }

    // MARK: touch

    func touchDown() { glide = nil }

    /// A drag of `translation` points so far.
    func drag(_ translation: CGSize) {
        if pan == nil { pan = (cam.x, cam.y); follow = false }
        guard let p = pan else { return }
        cam = (clampX(p.cx - translation.width / Self.scale), clampY(p.cy - translation.height / Self.scale))
    }

    /// The drag let go at `velocity` points per second: the view keeps sliding and slows down.
    func endDrag(velocity: CGSize) {
        pan = nil
        if !reduceMotion { glide = (-velocity.width / Self.scale, -velocity.height / Self.scale) }
    }

    func tap(at point: CGPoint) {
        let x = point.x / Self.scale + cam.x, y = point.y / Self.scale + cam.y
        if abs(x - pet.x) < 16 && y > pet.y - 34 && y < pet.y + 4 { hop(1.2); return }
        if let i = thing(at: x, y) { shake[i] = 1; return }
        walk(to: x, y)
        marker = (x, y, 0)
    }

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
            case .tree: e.big ? (20, 46, 3) : (14, 30, 3)
            case .fire: (14, 14, 6)
            }
            // at least a 44 pt target
            if abs(x - e.x) < max(12, b.0 + 3), y > e.y - b.1 - 6, y < e.y + b.2 + 6 { return i }
        }
        return nil
    }

    private func walk(to x: Double, _ y: Double) {
        pet.target = (max(10, min(map.width - 10, x)), max(map.tent.y + 8, min(map.height - 6, y)))
        follow = true
    }

    private func hop(_ n: Double) {
        pet.hop = n
        pet.hopMax = n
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

    private func update(_ dt: Double) {
        t += dt
        let wasUp = pet.hop > 0
        pet.t += dt
        pet.hop = max(0, pet.hop - dt * 2.2)
        if wasUp && pet.hop == 0 {
            pet.land = 0.2
            if !map.pond.contains(pet.x, pet.y) {
                effects.append(Effect(kind: .dust, x: pet.x - 7, y: pet.y, d: 0.35))
                effects.append(Effect(kind: .dust, x: pet.x + 7, y: pet.y, d: 0.35))
            }
        }
        pet.land = max(0, pet.land - dt)
        let swim = map.pond.contains(pet.x, pet.y)
        if let tgt = pet.target {
            let dx = tgt.x - pet.x, dy = tgt.y - pet.y, dist = hypot(dx, dy), sp = (swim ? 30 : 52) * dt
            if abs(dx) > 0.5 { pet.face = dx > 0 ? 1 : -1 }
            if dist <= sp {
                pet.x = tgt.x
                pet.y = tgt.y
                pet.target = nil
                pet.walking = false
            } else {
                pet.x += dx / dist * sp
                pet.y += dy / dist * sp
                pet.walking = true
                if hypot(pet.x - pet.lastPrint.x, pet.y - pet.lastPrint.y) > 7 && !swim {
                    pet.lastPrint = (pet.x, pet.y)
                    pet.side = -pet.side
                    prints.append((pet.x + pet.side * 3, pet.y + 1, t))
                    if prints.count > 80 { prints.removeFirst() }
                }
                if !swim && Double.random(in: 0..<1) < dt * 8 { effects.append(Effect(kind: .dust, x: pet.x - pet.face * 8, y: pet.y, d: 0.4)) }
                if swim && Double.random(in: 0..<1) < dt * 3 { effects.append(Effect(kind: .ring, x: pet.x, y: pet.y - 10, d: 0.7)) }
            }
        }
        for (k, v) in shake { shake[k] = v - dt * 2 > 0 ? v - dt * 2 : nil }
        prints.removeAll { t - $0.t >= 8 }

        // camera: follows the pet, unless you're looking around
        if let g = glide {
            cam = (clampX(cam.x + g.vx * dt), clampY(cam.y + g.vy * dt))
            let k = exp(-dt * 5), next = (vx: g.vx * k, vy: g.vy * k)
            glide = hypot(next.vx, next.vy) < 4 ? nil : next
        } else if follow && pan == nil {
            let tx = clampX(pet.x - Double(viewW) / 2), ty = clampY(pet.y - Double(viewH) * 0.58), k = reduceMotion ? 1 : 1 - exp(-dt * 3.5)
            cam.x += (tx - cam.x) * k
            cam.y += (ty - cam.y) * k
        }
        for i in effects.indices { effects[i].t += dt }
        effects.removeAll { $0.t >= $0.d }
        if var m = marker { m.t += dt; marker = m.t > 0.6 ? nil : m }
    }

    // MARK: drawing

    private func draw() {
        guard let c = canvas else { return }
        c.clear()
        c.ctx.saveGState()
        let ox = cam.x.rounded(), oy = cam.y.rounded()
        c.ctx.translateBy(x: -ox, y: -oy)
        c.draw(map.ground, 0, 0)
        // ripples drift across the open water
        for p in map.pools { c.draw(WorldArt.frame("world-ripple", Int(t * 3 + p.phase), width: 16), p.x, p.y) }
        if bloom < 0.995 {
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
        list.append((pet.y, { self.drawPet(c) }))
        for item in list.sorted(by: { $0.y < $1.y }) { item.draw() }
        for f in effects { drawEffect(f, c) }
        c.ctx.restoreGState()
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
                c.draw(WorldArt.tile("world-nature", 3, 18, 3, 3), e.x - 24 + s, e.y - 47)
            } else {
                shadow(c, e.x, e.y, 11, 3)
                c.draw(WorldArt.tile("world-nature", 6, 8, 2, 2), e.x - 16 + s, e.y - 31)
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
            shadow(c, e.x, e.y + 1, 24, 4)
            c.draw(WorldArt.tile("world-camp", 4, 0, 3, 3), e.x - 24, e.y - 47)
        case .mailbox:
            shadow(c, e.x, e.y + 1, 7)
            c.draw(WorldArt.tile("world-element", 6, 3, 1, 2), e.x - 8 + s / 2, e.y - 29)
        case .basket:
            c.draw(WorldArt.tile("world-camp", 8, 5, 2, 2), e.x - 16, e.y - 22)
        case .sign:
            shadow(c, e.x, e.y + 1, 7)
            c.draw(WorldArt.tile("world-camp", 7, 5, 1, 2), e.x - 8 + s / 2, e.y - 31)
        case .fire:
            c.draw(WorldArt.tile("world-camp", 12, 5, 2, 2), e.x - 16, e.y - 24)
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

    private func drawPet(_ c: PixelCanvas) {
        let swim = map.pond.contains(pet.x, pet.y)
        let b = pet.hop > 0 ? (sin(pet.hop * .pi) * 10 * min(1, pet.hop)).rounded() : 0
        var action = "idle", fps = 4.0
        if pet.walking { action = "happy"; fps = 9 }
        if pet.hop > 0 { action = "happy"; fps = 10 }
        let sheet = "\(pet.sheet)-\(action)", foot = Double(WorldArt.footY(sheet))
        let f = Int(reduceMotion ? 0 : pet.t * fps)
        let bob = pet.walking && !swim && !reduceMotion ? (abs(sin(pet.t * 14)) * 2).rounded() : 0
        let x = pet.x - 24, y = pet.y - foot + 1 - b - bob
        let flip = pet.face < 0
        if swim {
            c.draw(WorldArt.frame(sheet, f, width: 48, height: Int(foot) - 16), x, y + 8, flip: flip)
            c.rect(pet.x - 14, pet.y - 9, 28, 1, map.theme.waterLight)
            c.rect(pet.x - 10 + sin(t * 5) * 2, pet.y - 8, 20, 1, map.theme.waterDark)
            return
        }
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
        let img = WorldArt.frame(sheet, f, width: 48)
        if sx == 1 && sy == 1 {
            c.draw(img, x, y, flip: flip)
        } else {
            c.scaled(about: pet.x.rounded(), (y + foot - 1).rounded(), sx, sy) { c.draw(img, x, y, flip: flip) }
        }
    }

    private func drawEffect(_ f: Effect, _ c: PixelCanvas) {
        let q = f.t / f.d
        switch f.kind {
        case .dust:
            c.setAlpha(0.5 * (1 - q))
            c.rect(f.x - 1, f.y - 2 - q * 3, 3, 2, .hex("#fffdf6"))
        case .ring:
            c.setAlpha(1 - q)
            let r = 6 + q * 6
            c.oval(f.x, f.y, r, r * 0.35, map.theme.waterLight)
            c.oval(f.x, f.y, r - 1, r * 0.35 - 1, map.theme.water)
        }
        c.setAlpha(1)
    }
}
