import PulselingKit
import SwiftUI

/// A piece of furniture for the room (docs/design/28): where its picture is on the world's element sheet, and how it
/// stands. The sizes are the pictures' own and match the server's catalogue (packages/game room.ts).
struct RoomFurniture: Sendable {
    let id: String
    let crop: CGRect
    var wall = false
    var flat = false
    var size: CGSize { crop.size }

    private static func piece(_ id: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, wall: Bool = false, flat: Bool = false) -> RoomFurniture {
        RoomFurniture(id: id, crop: CGRect(x: x, y: y, width: w, height: h), wall: wall, flat: flat)
    }

    static let all: [RoomFurniture] = [
        piece("f_plant", 0, 112, 16, 32),
        piece("f_stool", 80, 119, 16, 12),
        piece("f_rug", 208, 64, 47, 48, flat: true),
        piece("f_pouf", 17, 19, 14, 13),
        piece("f_armchair", 32, 18, 15, 14),
        piece("f_pot", 32, 145, 16, 15),
        piece("f_vase", 1, 160, 14, 15),
        piece("f_table", 48, 145, 16, 15),
        piece("f_frame", 129, 163, 14, 11, wall: true),
        piece("f_picture", 97, 168, 14, 6, wall: true),
        piece("f_wreath", 115, 167, 9, 7, wall: true),
        piece("f_chest", 48, 17, 16, 15),
        piece("f_drawers", 16, 145, 16, 15),
        piece("f_dresser", 16, 121, 16, 23),
        piece("f_cabinet", 32, 120, 16, 24),
        piece("f_crate", 33, 99, 14, 12),
        piece("f_lamp", 97, 48, 14, 29),
        piece("f_curtain", 136, 146, 32, 11, wall: true),
        piece("f_wardrobe", 17, 84, 14, 27),
        piece("f_bookcase", 48, 112, 16, 32),
        piece("f_shelves", 64, 112, 16, 32),
        piece("f_screen", 1, 81, 14, 30),
        piece("f_sofa", 67, 60, 27, 20),
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static func of(_ id: String) -> RoomFurniture? { byID[id] }
}

// MARK: where things may stand (the same rules as the server's `fits`, so a piece shows red before it is refused)

extension RoomPlan {
    /// One piece standing in the room: a floor piece's point is the middle of its base, a wall piece's its middle.
    struct Placed: Identifiable, Equatable {
        let id: Int
        let item: String
        var x: Double
        var y: Double
        var point: CGPoint { CGPoint(x: x, y: y) }
    }

    /// What a room starts with (and what a save from before furniture shows).
    static let starter: [Placed] = [
        Placed(id: 1, item: "f_plant", x: 48, y: 80),
        Placed(id: 2, item: "f_stool", x: 76, y: 138),
        Placed(id: 3, item: "f_rug", x: 68, y: 168),
    ]

    /// What the pieces that do something take up, with the floor in front of them: nothing may stand here.
    static let blocks: [CGRect] = [
        CGRect(x: 96, y: 40, width: 28, height: 60),   // door
        CGRect(x: 84, y: 64, width: 14, height: 32),   // letter box
        CGRect(x: 4, y: 34, width: 36, height: 68),    // shelf
        CGRect(x: 2, y: 108, width: 52, height: 28),   // bed
        CGRect(x: 86, y: 96, width: 38, height: 48),   // desk
        CGRect(x: 2, y: 138, width: 38, height: 36),   // stove
    ]
    static let windowRect = CGRect(x: 58, y: 18, width: 24, height: 30)

    static func footprint(_ f: RoomFurniture, _ p: CGPoint) -> CGRect {
        f.wall
            ? CGRect(x: p.x - f.size.width / 2, y: p.y - f.size.height / 2, width: f.size.width, height: f.size.height)
            : CGRect(x: p.x - f.size.width / 2, y: p.y - f.size.height, width: f.size.width, height: f.size.height)
    }

    /// Rectangles that merely share an edge do not touch.
    private static func touches(_ a: CGRect, _ b: CGRect) -> Bool {
        a.minX < b.maxX && b.minX < a.maxX && a.minY < b.maxY && b.minY < a.maxY
    }

    static func fits(_ f: RoomFurniture, _ p: CGPoint) -> Bool {
        let r = footprint(f, p)
        if f.flat { return r.minX >= 3 && r.maxX <= 125 && r.minY >= 84 && r.maxY <= 174 }
        if f.wall {
            guard r.minX >= 6, r.maxX <= 122, r.minY >= 22, r.maxY <= 78 else { return false }
            return !touches(r, windowRect) && !blocks.contains { touches(r, $0) }
        }
        guard r.minX >= 6, r.maxX <= 122, p.y >= 84, p.y <= 172 else { return false }
        return !blocks.contains { touches(r, $0) }
    }

    /// The nearest spot a piece may stand at to where a finger is (it is let go in the room's edge, not outside it).
    static func clamp(_ f: RoomFurniture, _ p: CGPoint) -> CGPoint {
        let w = f.size.width / 2, h = f.size.height
        if f.wall { return CGPoint(x: min(max(p.x, 6 + w), 122 - w), y: min(max(p.y, 22 + h / 2), 78 - h / 2)) }
        if f.flat { return CGPoint(x: min(max(p.x, 3 + w), 125 - w), y: min(max(p.y, 84 + h), 174)) }
        return CGPoint(x: min(max(p.x, 6 + w), 122 - w), y: min(max(p.y, 84), 172))
    }

    /// Where a new piece goes down: the free spot nearest the middle of the room (or of the wall).
    static func spot(for f: RoomFurniture, among placed: [Placed]) -> CGPoint? {
        let want = f.wall ? CGPoint(x: 64, y: 50) : f.flat ? CGPoint(x: 64, y: 150) : CGPoint(x: 64, y: 130)
        var best: (score: CGFloat, at: CGPoint)?
        for y in stride(from: 22.0, through: 174.0, by: 4) {
            for x in stride(from: 4.0, through: 124.0, by: 4) {
                let at = CGPoint(x: x, y: y)
                guard fits(f, at) else { continue }
                let me = footprint(f, at)
                var crowd: CGFloat = 0
                for q in placed {
                    guard let g = RoomFurniture.of(q.item), !g.flat, g.wall == f.wall else { continue }
                    let o = footprint(g, q.point).intersection(me)
                    if !o.isNull { crowd += o.width * o.height }
                }
                let score = crowd * 20 + hypot(at.x - want.x, at.y - want.y)
                if best == nil || score < best!.score { best = (score, at) }
            }
        }
        return best?.at
    }
}

extension RoomArt {
    private static var stuff: [String: CGImage] = [:]

    /// A piece of furniture's picture, cut once from the world's element sheet.
    static func furniture(_ id: String) -> CGImage? {
        if let img = stuff[id] { return img }
        guard let f = RoomFurniture.of(id), let img = WorldArt.cut("world-element", f.crop) else { return nil }
        stuff[id] = img
        return img
    }
}

/// A furniture piece's picture on a small paper tile, for the tray and the shop.
struct FurnitureTile: View {
    let item: String
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let img = RoomArt.furniture(item) {
                Image(decorative: img, scale: 1).interpolation(.none).resizable().scaledToFit().padding(size * 0.16)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.45)))
    }
}

/// What a piece does standing in the room (docs/design/28, board ㉔), as the need's own icon: full (rice ball), clean
/// (water), mood (heart), finds (the bag: one more mound a day).
struct CareIcon: View {
    let kind: String
    var size: CGFloat = 16

    var body: some View {
        Group {
            switch kind {
            case "full": art("world-i-onigiri")
            case "mood": art("heart")
            case "clean": PixelIcon(name: "Water", size: size)
            default: PixelIcon(name: "Bag", size: size)
            }
        }
        .frame(width: size, height: size)
    }

    private func art(_ name: String) -> some View {
        Group {
            if let ui = UIImage(named: name) { Image(uiImage: ui).interpolation(.none).resizable() } else { Color.clear }
        }
    }
}

/// A piece that does something wears its kind on the corner (the shop, the tray).
struct CareBadge: View {
    let kind: String

    var body: some View {
        CareIcon(kind: kind, size: 14)
            .padding(4)
            .pixelBox(fill: Paper.card, border: Paper.ink, notch: 2)
            .accessibilityHidden(true)
    }
}

// MARK: the shop

/// The room's shop: furniture for beans. Owned pieces are ticked, pieces the world has not grown to are locked.
struct RoomShop: View {
    let world: WorldState?
    let act: (WorldAction) async -> Bool
    @State private var busy = false
    @State private var bought: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var beans: Int { world?.beans ?? 0 }
    private var stage: Int { max(0, (world?.stageSteps ?? []).filter { $0 <= (world?.grown ?? 0) }.count - 1) }
    private var offers: [(item: String, price: Int, stage: Int, care: String?)] {
        let all = (world?.room?.catalog ?? []).map { (item: $0.item, price: $0.price, stage: $0.stage, care: $0.care?.rawValue) }
        return all.sorted { ($0.stage, $0.price) < ($1.stage, $1.price) }
    }
    private var owned: [String: Int] { Dictionary((world?.room?.owned ?? []).map { ($0.item, $0.count) }, uniquingKeysWith: +) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PanelTitle(title: "小店") { Beans(n: beans) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(offers, id: \.item) { c in
                        tile(item: c.item, price: c.price, stage: c.stage, care: c.care)
                    }
                }
            }
            .padding(20)
        }
        .islandPanel()
        .sensoryFeedback(.success, trigger: bought)
        .animation(reduceMotion ? nil : Motion.pop, value: beans)
    }

    private func tile(item: String, price: Int, stage open: Int, care: String?) -> some View {
        let have = owned[item] ?? 0
        let locked = stage < open
        let afford = beans >= price
        return Button {
            guard !busy else { return }
            busy = true
            Task {
                if await act(.buy(item: item)) {
                    JournalSound.world("coin")
                    bought = item + "\(have)"
                }
                busy = false
            }
        } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    FurnitureTile(item: item, size: 64)
                        .overlay(alignment: .topLeading) {
                            if let care { CareBadge(kind: care).offset(x: -6, y: -6) }
                        }
                    if have > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy))
                            if have > 1 { Text(verbatim: "\(have)").font(.caption2.weight(.heavy).monospacedDigit()) }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Paper.good))
                        .offset(x: 4, y: -4)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                if locked {
                    Image(systemName: "lock.fill").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        .frame(height: 18)
                } else {
                    HStack(spacing: 3) {
                        BeanIcon(size: 12)
                        Text(verbatim: "\(price)").font(.caption.weight(.heavy).monospacedDigit())
                    }
                    .frame(height: 18)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .opacity(locked ? 0.45 : afford ? 1 : 0.5)
        }
        .buttonStyle(PressScale())
        .disabled(locked || !afford || busy || have >= 9)
        .accessibilityLabel(Text("家具"))
        .accessibilityValue(Text("\(price)"))
    }
}
