import CoreGraphics
import Foundation

/// The prototype's random numbers (Park–Miller), so the same seed lays out the same island as
/// design/mockups/world.
struct Seeded {
    private var s: Int64
    init(_ n: Int64) { s = n % 2147483647 == 0 ? 1 : n % 2147483647 }
    mutating func next() -> Double {
        s = (s * 16807) % 2147483647
        return Double(s) / 2147483647
    }
}

/// One island laid out once (docs/design/14, "世界怎么长大"): ground painted into a single picture, and the things
/// standing on it. A port of makeWorld/paintGround in design/mockups/world/index.html (home island, first stage).
struct WorldMap {
    enum Kind: String { case tree, bush, rock, mush, tent, mailbox, basket, sign, fire, board }

    /// Whose island: your own, or a friend's (autumn or beach), as in the prototype's home / apao / tuanzi.
    enum Island: String, Sendable {
        case home, autumn, beach
        /// The prototype seeds each island with its name's length ("home", "apao", "tuanzi").
        var seed: Int64 { self == .beach ? 6 : 4 }
    }

    struct Thing {
        let kind: Kind
        let x: Double, y: Double
        var big = false
        var v = 0.0
        /// A friend's island: the sign that leads home.
        var back = false
    }

    struct Flower {
        let u: Double, x: Double, y: Double
        /// A tile in the nature sheet, or nil for the swaying daisy.
        let tile: (Int, Int)?
        let phase: Double
    }

    struct Pond {
        let cx: Double, cy: Double, rx: Double, ry: Double
        func contains(_ x: Double, _ y: Double) -> Bool { pow((x - cx) / rx, 2) + pow((y - cy) / ry, 2) < 1 }
    }

    struct Theme {
        var grass = CGColor.hex("#8cc66f")
        var water = CGColor.hex("#5aa7e6")
        var waterLight = CGColor.hex("#9fd2f7")
        var waterDark = CGColor.hex("#3f84c4")

        init(_ island: Island = .home, season: Season = .autumn) {
            switch island {
            case .home:
                // the tiles' own grass, so a dug hole's rim or a marker matches the ground
                switch season {
                case .summer: grass = .hex("#74a334")
                case .winter: grass = .hex("#f2eaf1")
                case .spring, .autumn: break
                }
            case .autumn: grass = .hex("#b8c46c")
            case .beach:
                grass = .hex("#efdca4")
                water = .hex("#3fc0d0"); waterLight = .hex("#9ae8ee"); waterDark = .hex("#2890a8")
            }
        }
    }

    /// The home island follows the real seasons (docs/design/21): blossom in spring, deep green in summer, orange
    /// trees in autumn, snow in winter. Friends' islands keep their own look.
    enum Season: Sendable { case spring, summer, autumn, winter }

    /// What's underfoot, for the footsteps.
    enum Ground { case grass, dirt, cloth, water }

    let island: Island
    let season: Season
    let width = 260.0, height = 560.0
    let tent = (x: 130.0, y: 150.0)
    /// The pond as it starts, and the bigger one stage 4 digs (docs/design/14); the dock (stage 7) reaches into the bigger one.
    let smallPond: Pond
    let bigPond: Pond?
    private(set) var grown = false
    private(set) var docked = false
    var pond: Pond { grown ? bigPond ?? smallPond : smallPond }
    let entry: (x: Double, y: Double)
    let theme: Theme
    private(set) var things: [Thing] = []
    private(set) var flowers: [Flower] = []
    private var poolsSmall: [(x: Double, y: Double, phase: Double)] = []
    private var poolsBig: [(x: Double, y: Double, phase: Double)] = []
    private var groundSmall: CGImage?
    private var groundBig: CGImage?
    private var allThings: [Thing] = []
    private var allFlowers: [Flower] = []
    var pools: [(x: Double, y: Double, phase: Double)] { grown ? poolsBig : poolsSmall }
    var ground: CGImage? { grown ? groundBig ?? groundSmall : groundSmall }
    private var dirt: [[Bool]] = []
    /// The wild ones that live here, with where they like to be.
    var wilds: [(name: String, x: Double, y: Double)] {
        switch island {
        case .home: [("wild-sprout", 52, 440), ("wild-pebble", 96, 502), ("wild-feather", 172, 304)]
        case .autumn: [("wild-spark", 70, 270), ("wild-sprout", 200, 450)]
        case .beach: [("wild-coralis", 100, 310), ("wild-feather", 80, 450)]
        }
    }
    /// A friend's island: where its owner's pet hangs about.
    let hostHome = (x: 166.0, y: 216.0)
    /// The big trees' look, and the tent's, on this island.
    var treeColumn: Int {
        switch island {
        case .autumn: 9
        case .beach: 0
        case .home:
            switch season {
            case .spring: 0
            case .summer: 3
            case .autumn: 9
            case .winter: 6
            }
        }
    }

    /// The small round tree: green, or the blossom and snow ones from the top row (two tiles square).
    var smallTree: (col: Int, row: Int) {
        guard island == .home else { return (6, 8) }
        return switch season {
        case .spring: (14, 0)
        case .winter: (12, 0)
        case .summer, .autumn: (6, 8)
        }
    }
    var tentColumn: Int { island == .home ? 4 : 7 }
    /// The vegetable patch beside the camp: a 3×2 field of soil, one bed per tile (the server's plots, in order).
    let garden = (x: 194.0, y: 198.0, cols: 3, rows: 2)
    /// The four places to set things out for visitors (docs/design/18), in world pixels: where the things stand. By
    /// the fire, on the pond's shore, below the vegetable patch, and on the big rock (which turns up at stage 2).
    func lureSpot(_ spot: String) -> (x: Double, y: Double)? {
        switch spot {
        case "fire": (134, 198)
        case "pond": (pond.cx + pond.rx * 0.3, pond.cy - pond.ry - 4)
        case "garden": (218, 250)
        case "rock": (214, 302)
        default: nil
        }
    }
    var beds: [(x: Double, y: Double)] {
        (0..<(garden.cols * garden.rows)).map { i in (garden.x + 8 + Double(i % garden.cols) * 16, garden.y + 14 + Double(i / garden.cols) * 16) }
    }
    /// What each stage of growth opens (docs/design/14): where the camera looks, and the corner bushes cover until then.
    struct Opening { let stage: Int; let focus: (x: Double, y: Double); let rect: (x: Double, y: Double, w: Double, h: Double)? }
    static let openings: [Opening] = [
        Opening(stage: 1, focus: (218, 220), rect: (188, 188, 62, 50)),   // the vegetable patch
        Opening(stage: 2, focus: (130, 340), rect: nil),                  // lamps along the path
        Opening(stage: 3, focus: (130, 150), rect: nil),                  // the tent becomes a cabin
        Opening(stage: 4, focus: (50, 322), rect: nil),                   // the pond, bigger, with lily pads
        Opening(stage: 5, focus: (208, 412), rect: (164, 380, 96, 60)),   // a flower field
        Opening(stage: 6, focus: (50, 262), rect: (0, 222, 100, 66)),     // fruit trees and a washing line
        Opening(stage: 7, focus: (32, 312), rect: nil),                   // a dock out over the pond, and a boat
    ]
    static var clearings: [(x: Double, y: Double, w: Double, h: Double)] { openings.compactMap(\.rect) }
    /// Where the landmarks stand (docs/design/39 §3), on ground nothing else uses: east of the path below the rock, below
    /// the pond's west shore, and beside the vegetable patch. Kept clear of bushes whether built or not.
    static let landmarkSpots: [String: (x: Double, y: Double)] = ["sunflower": (200, 352), "lantern": (62, 400), "vane": (170, 268)]
    /// The hot spring after a day over the line (§5.3): west of the path, below the pond. Kept clear too.
    static let springSpot = (x: 100.0, y: 452.0)
    /// The winter snowman, by the camp (§6.1), and the lighthouse everyone lights, in the north-east corner (§6.3).
    static let snowmanSpot = (x: 110.0, y: 198.0)
    static let beaconSpot = (x: 240.0, y: 158.0)
    /// The hen's patch (none on the beach).
    var henHome: (x: Double, y: Double)? { island == .home ? (50, 236) : island == .autumn ? (190, 236) : nil }
    /// Where the frog sits round the pond.
    var frogSpots: [(x: Double, y: Double)] {
        [0.4, 1.2, 2.2, 2.9, -0.5].map { a in (pond.cx + cos(a) * (pond.rx + 10), pond.cy + sin(a) * (pond.ry + 9) + 4) }
    }

    func ground(_ x: Double, _ y: Double) -> Ground {
        if onDock(x, y) { return .cloth }  // planks thud softly
        if pond.contains(x, y) { return .water }
        if island == .beach { return .dirt }
        if abs(x - 86) < 15 && y > 150 && y < 178 { return .cloth }   // the picnic cloth under the basket
        let cx = Int(x / 16), cy = Int(y / 16)
        if cy >= 0, cy < dirt.count, cx >= 0, cx < dirt[cy].count, dirt[cy][cx] { return .dirt }
        return .grass
    }

    /// Where the path is at `u` (0 = the bottom edge, 1 = the camp). Flowers open along it as the day's steps add up.
    func pathAt(_ u: Double) -> (x: Double, y: Double) {
        (130 + 38 * sin(u * .pi * 2.1 + 0.4) * (1 - u * 0.55), height - 14 - u * (height - 14 - (tent.y + 12)))
    }

    @MainActor
    init(_ island: Island = .home, season: Season = .autumn) {
        self.island = island
        self.season = island == .home ? season : .autumn
        smallPond = island == .beach ? Pond(cx: 200, cy: 330, rx: 52, ry: 26) : Pond(cx: 60, cy: 322, rx: 44, ry: 22)
        // a little deeper and a little further from the path
        bigPond = island == .home ? Pond(cx: 50, cy: 330, rx: 44, ry: 30) : nil
        entry = island == .home ? (128, 262) : (56, 510)
        theme = Theme(island, season: self.season)
        var rnd = Seeded(island.seed * 977 + 13)
        // trees round the edges
        let spots: [(Double, Double)] = [(18, 70), (52, 40), (250, 48), (284, 90), (14, 190), (290, 200), (20, 440), (284, 420), (270, 300), (36, 560), (100, 96), (210, 92), (262, 560), (286, 500)]
        for (x0, y0) in spots {
            let x = Double(Int(x0 * 0.87)), y = Double(Int(y0 * 0.87 + 40))
            if island == .beach && x > 140 && y > 280 && y < 380 { continue }  // the beach's pond is there
            let jx = Double(Int(x + (rnd.next() * 8 - 4)))
            things.append(Thing(kind: .tree, x: jx, y: y, big: rnd.next() < 0.6))
        }
        // bushes, rocks, mushrooms: anywhere that isn't the path, the water or the camp
        for (kind, n) in [(Kind.bush, 12), (.rock, 9), (.mush, 6)] {
            var i = 0, k = 0
            while i < n && k < 400 {
                k += 1
                let x = 8 + rnd.next() * (width - 16), y = tent.y + 20 + rnd.next() * (height - tent.y - 26)
                if clear(x, y, 6) && !things.contains(where: { hypot($0.x - x, $0.y - y) < 18 }) {
                    things.append(Thing(kind: kind, x: Double(Int(x)), y: Double(Int(y)), v: rnd.next()))
                    i += 1
                }
            }
        }
        // corners kept for what the world grows into (overgrown until then)
        for g in island == .home ? Self.clearings : [] {
            things.removeAll { e in
                let m = e.kind == .tree ? 18.0 : 4.0
                return e.x > g.x - m && e.x < g.x + g.w + m && e.y > g.y - m && e.y < g.y + g.h + m
            }
        }
        if island == .home {
            things.removeAll { e in
                Self.landmarkSpots.values.contains { hypot($0.x - e.x, $0.y - e.y) < 24 } || hypot(Self.springSpot.x - e.x, Self.springSpot.y - e.y) < 28
                    || hypot(Self.beaconSpot.x - e.x, Self.beaconSpot.y - e.y) < 26 || hypot(Self.snowmanSpot.x - e.x, Self.snowmanSpot.y - e.y) < 16
            }
        }
        things.append(Thing(kind: .tent, x: tent.x, y: tent.y))
        things.append(Thing(kind: .mailbox, x: 180, y: 168))
        if island == .home {
            things.append(Thing(kind: .basket, x: 86, y: 170))
            things.append(Thing(kind: .sign, x: 224, y: 492))
            things.append(Thing(kind: .fire, x: 156, y: 184))
            // the notice board: work and classes (docs/design/19)
            things.append(Thing(kind: .board, x: 62, y: 196))
        } else {
            things.append(Thing(kind: .sign, x: 30, y: 528, back: true))
        }

        // flowers that line the path, in the order you walk past them
        var fr = Seeded(island.seed * 31 + 7)
        let kinds: [(Int, Int)?] = [(0, 11), (1, 11), (3, 11), (6, 11), nil, nil]
        for i in 0..<52 {
            let u = (Double(i) + 0.5) / 52, p = pathAt(u), side = i % 2 == 1 ? -1.0 : 1.0
            let x = p.x + side * (24 + fr.next() * 5), y = p.y + 8 + fr.next() * 4
            if pow((x - pond.cx) / (pond.rx + 14), 2) + pow((y - pond.cy) / (pond.ry + 16), 2) < 1 || y < tent.y + 34 { continue }
            let tile = kinds[Int(fr.next() * Double(kinds.count))]
            flowers.append(Flower(u: u, x: x.rounded(), y: y.rounded(), tile: tile, phase: fr.next() * 4))
        }
        paintGround()
        allThings = things
        allFlowers = flowers
    }

    /// What the world has grown to (docs/design/14): stage 4 digs the pond out, stage 7 lays a dock into it. What stood
    /// where the water is now is gone.
    mutating func apply(stage: Int) {
        grown = island == .home && stage >= 4
        docked = island == .home && stage >= 7
        guard let big = bigPond else { return }
        let inBig: (Double, Double) -> Bool = { x, y in pow((x - big.cx) / (big.rx + 14), 2) + pow((y - big.cy) / (big.ry + 14), 2) < 1 }
        things = grown ? allThings.filter { !inBig($0.x, $0.y) } : allThings
        flowers = grown ? allFlowers.filter { !inBig($0.x, $0.y) } : allFlowers
    }

    // MARK: the dock

    /// Two planks wide, three long, from the pond's north shore out over the water; it ends in the water.
    static let dock = (x: 16.0, y: 288.0, cols: 2, rows: 3)
    /// Where it stands to fish.
    static let dockTip = (x: 32.0, y: 331.0)

    func onDock(_ x: Double, _ y: Double) -> Bool {
        docked && x >= Self.dock.x && x < Self.dock.x + Double(Self.dock.cols * 16) && y >= Self.dock.y && y < Self.dock.y + Double(Self.dock.rows * 16)
    }

    /// In the water: the pond, but not the planks over it.
    func inWater(_ x: Double, _ y: Double) -> Bool { pond.contains(x, y) && !onDock(x, y) }

    private func clear(_ x: Double, _ y: Double, _ m: Double) -> Bool {
        if pond.contains(x, y) || pow((x - pond.cx) / (pond.rx + m), 2) + pow((y - pond.cy) / (pond.ry + m), 2) < 1 { return false }
        if abs(x - tent.x) < 70 && y < tent.y + 50 { return false }
        for i in 0...60 {
            let p = pathAt(Double(i) / 60)
            if hypot(p.x - x, p.y - y) < 14 + m { return false }
        }
        return true
    }

    /// Which piece of a 3×3 blob (plus strips and inner corners) a filled cell needs.
    private static func auto(_ m: (Int, Int) -> Bool, _ x: Int, _ y: Int) -> (Int, Int) {
        let n = !m(x, y - 1), s = !m(x, y + 1), w = !m(x - 1, y), e = !m(x + 1, y)
        if n && s && w && e { return (3, 3) }
        if n && s && w { return (0, 3) }
        if n && s && e { return (2, 3) }
        if w && e && n { return (3, 0) }
        if w && e && s { return (3, 2) }
        if n && s { return (1, 3) }
        if w && e { return (3, 1) }
        if n && w { return (0, 0) }
        if n && e { return (2, 0) }
        if s && w { return (0, 2) }
        if s && e { return (2, 2) }
        if n { return (1, 0) }
        if s { return (1, 2) }
        if w { return (0, 1) }
        if e { return (2, 1) }
        if !m(x + 1, y + 1) { return (5, 1) }
        if !m(x - 1, y + 1) { return (6, 1) }
        if !m(x + 1, y - 1) { return (5, 2) }
        if !m(x - 1, y - 1) { return (6, 2) }
        return (1, 1)
    }

    /// The water sheet: its shores are drawn with grass, so in winter a copy with the grass turned to snow.
    var waterSheet: String { season == .winter && island != .beach ? "world-water-snow" : "world-water" }

    @MainActor
    private mutating func paintGround() {
        let cols = Int((width / 16).rounded(.up)), rows = Int((height / 16).rounded(.up))
        guard let pc = PixelCanvas(width: Int(width), height: Int(height)) else { return }
        var r = Seeded(99 + island.seed)
        // the floor sheet's blocks: sand, two grasses (yellow-green, deep green), snow
        let floorRow = island == .beach ? 0 : season == .winter ? 14 : 7, waterRow = island == .beach ? 0 : 6
        let fc = season == .summer && island == .home ? 11 : 0
        func floor(_ x: Int, _ y: Int) -> CGImage? { WorldArt.tile("world-floor", fc + x, y) }
        func grid(_ f: (Double, Double) -> Bool) -> [[Bool]] {
            (0..<rows).map { y in (0..<cols).map { x in f(Double(x * 16 + 8), Double(y * 16 + 8)) } }
        }
        let water = grid { x, y in pow((x - pond.cx) / (pond.rx + 5), 2) + pow((y - pond.cy) / (pond.ry + 7), 2) < 1 }
        let pts = (0...160).map { pathAt(Double($0) / 160) }
        var dirt = grid { x, y in
            pts.contains { hypot($0.x - x, $0.y - y) < 17 } || pow((x - tent.x) / 56, 2) + pow((y - tent.y - 24) / 26, 2) < 1
        }
        for y in 0..<rows { for x in 0..<cols where water[y][x] { dirt[y][x] = false } }
        // no slivers: grass squeezed between two bits of path becomes path
        for _ in 0..<2 {
            for y in 1..<(rows - 1) {
                for x in 1..<(cols - 1) where !dirt[y][x] && !water[y][x] && ((dirt[y - 1][x] && dirt[y + 1][x]) || (dirt[y][x - 1] && dirt[y][x + 1])) {
                    dirt[y][x] = true
                }
            }
        }
        let dirtAt: (Int, Int) -> Bool = { x, y in x < 0 || y < 0 || x >= cols || y >= rows ? y >= rows : dirt[y][x] }
        let waterAt: (Int, Int) -> Bool = { x, y in x < 0 || y < 0 || x >= cols || y >= rows ? false : water[y][x] }
        for y in 0..<rows {
            for x in 0..<cols {
                let v = r.next(), px = Double(x * 16), py = Double(y * 16)
                pc.draw(floor(v < 0.8 ? 0 : 1 + Int(v * 97) % 4, floorRow + 5), px, py)
                if dirt[y][x] {
                    let (ax, ay) = Self.auto(dirtAt, x, y)
                    pc.draw(floor(ax, floorRow + ay), px, py)
                    if ax == 1 && ay == 1 && r.next() < 0.08 { pc.draw(floor(r.next() < 0.5 ? 0 : 1, floorRow + 4), px, py) }
                }
                if water[y][x] {
                    let (ax, ay) = Self.auto(waterAt, x, y)
                    pc.draw(WorldArt.tile(waterSheet, ax, waterRow + ay), px, py)
                }
            }
        }
        // tufts of grass on the open ground (not on sand)
        var i = island == .beach ? 300 : 0, n = 0
        func filled(_ g: [[Bool]], _ cx: Int, _ cy: Int) -> Bool { cy >= 0 && cy < rows && cx >= 0 && cx < cols && g[cy][cx] }
        while i < 300 && n < 26 {
            i += 1
            let x = Int(r.next() * (width - 16)), y = Int(120 + r.next() * (height - 136)), cx = (x + 8) / 16, cy = (y + 12) / 16
            if filled(dirt, cx, cy) || filled(water, cx, cy) || filled(dirt, cx, cy - 1) || filled(water, cx, cy - 1) { continue }
            // frosted tufts in winter
            if season == .winter { pc.draw(WorldArt.tile("world-nature", [8, 9, 8][n % 3], 13), Double(x), Double(y)) } else {
                pc.draw(WorldArt.tile("world-nature", [3, 4, 9][n % 3], 10), Double(x), Double(y))
            }
            n += 1
        }
        for y in 1..<(rows - 1) {
            for x in 1..<(cols - 1) where water[y][x] && Self.auto(waterAt, x, y) == (1, 1) {
                poolsSmall.append((Double(x * 16), Double(y * 16), r.next() * 4))
            }
        }
        self.dirt = dirt
        groundSmall = pc.image()

        // The pond after stage 4: the same island with the bigger water laid over it (and the old shore, where the water
        // has drawn back, grassed over).
        guard let big = bigPond, let base = groundSmall, let pc2 = PixelCanvas(width: Int(width), height: Int(height)) else { return }
        pc2.draw(base, 0, 0)
        let bigWater = grid { x, y in pow((x - big.cx) / (big.rx + 5), 2) + pow((y - big.cy) / (big.ry + 7), 2) < 1 }
        let bigAt: (Int, Int) -> Bool = { x, y in x < 0 || y < 0 || x >= cols || y >= rows ? false : bigWater[y][x] }
        for y in 0..<rows {
            for x in 0..<cols where water[y][x] || bigWater[y][x] {
                let px = Double(x * 16), py = Double(y * 16)
                pc2.draw(floor(0, floorRow + 5), px, py)
                if bigWater[y][x] {
                    let (ax, ay) = Self.auto(bigAt, x, y)
                    pc2.draw(WorldArt.tile(waterSheet, ax, waterRow + ay), px, py)
                }
            }
        }
        var pr = Seeded(77)
        for y in 1..<(rows - 1) {
            for x in 1..<(cols - 1) where bigWater[y][x] && Self.auto(bigAt, x, y) == (1, 1) {
                poolsBig.append((Double(x * 16), Double(y * 16), pr.next() * 4))
            }
        }
        groundBig = pc2.image()
    }
}
