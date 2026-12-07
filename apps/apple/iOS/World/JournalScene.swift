import SwiftUI

/// The strip of world at the top of a journal page (docs/design/16, "手账的外形"): the same Ninja Adventure tiles
/// and pet sprites as the world, standing on a strip of grass on the paper. Today is the camp in the morning, the
/// battle page a face-off with this week's boss, collect the bushes where wild things hide, friends the signpost,
/// data the bookcase. Two points per pixel, like the world.
struct JournalScene: View {
    let page: JournalPage
    let pet: PetFigure.Look
    /// Who shares the scene: the boss, a wild monster, a friend's pet.
    var guest: PetFigure.Look?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 96

    var body: some View {
        GeometryReader { g in
            let w = max(96, Int(g.size.width / 2))
            ZStack(alignment: .topLeading) {
                // Only the campfire moves in the backdrop; the rest is drawn once per width.
                TimelineView(.animation(minimumInterval: 1.0 / 8, paused: reduceMotion || page != .today)) { tl in
                    let t = reduceMotion ? 0 : tl.date.timeIntervalSinceReferenceDate
                    if let img = JournalSceneArt.image(page, width: w, t: t) {
                        Image(decorative: img, scale: 0.5).interpolation(.none)
                    }
                }
                ForEach(Array(actors(w).enumerated()), id: \.offset) { _, a in
                    PetFigure(look: a.look, size: a.size)
                        .scaleEffect(x: a.flip ? -1 : 1)
                        .offset(x: a.x * 2 - a.size / 2, y: Self.height - 12 - a.size)
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }

    private struct Actor { let look: PetFigure.Look; let x: Double; var size: CGFloat = 96; var flip = false }

    /// Where the pet and its company stand, in scene pixels from the left.
    private func actors(_ w: Int) -> [Actor] {
        let w = Double(w)
        var list: [Actor]
        switch page {
        case .today: list = [Actor(look: pet, x: w * 0.62)]
        case .keepsakes: list = [Actor(look: pet, x: w * 0.62, size: 80)]
        case .dex: list = [Actor(look: pet, x: w * 0.3)]
        case .friends: list = [Actor(look: pet, x: w * 0.3)]
        case .data: list = [Actor(look: pet, x: w * 0.6, size: 80)]
        case .pet, .settings: list = []
        }
        if let guest {
            switch page {
            case .dex: list.append(Actor(look: guest, x: w * 0.72, size: 72, flip: true))
            case .friends: list.append(Actor(look: guest, x: w * 0.72, flip: true))
            default: break
            }
        }
        return list
    }
}

/// The scene a journal page puts at the top of its own scroll (set by JournalPageView, read by the screens).
struct PageScene: @unchecked Sendable {
    let view: AnyView
}

extension EnvironmentValues {
    @Entry var pageScene: PageScene? = nil
}

/// Where a page's scene goes: first in its scroll content. `h`, `top` and `gap` take back the padding and spacing of the
/// stack it sits in, so it lies where it did when it was pinned.
struct PageSceneSlot: View {
    var h: CGFloat = 0
    var top: CGFloat = 0
    var gap: CGFloat = 0
    @Environment(\.pageScene) private var scene

    var body: some View {
        if let scene {
            scene.view
                .padding(.horizontal, -h)
                .padding(.top, -top)
                .padding(.bottom, -gap + 8)
        }
    }
}

/// The backdrops, drawn with the world's PixelCanvas and kept per page and width.
@MainActor
enum JournalSceneArt {
    private struct Key: Hashable { let page: JournalPage; let width: Int }
    private static var backdrops: [Key: CGImage] = [:]

    static let height = 48

    static func image(_ page: JournalPage, width: Int, t: Double) -> CGImage? {
        guard let base = backdrop(page, width: width) else { return nil }
        guard page == .today, let c = PixelCanvas(width: width, height: height) else { return base }
        c.draw(base, 0, 0)
        // The fire in its ring of stones (the world's flames).
        let x = 64.0, y = 26.0
        for i in 0..<3 {
            let q = (t * 1.3 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            c.draw(WorldArt.frame("world-fire", Int(q * 12), width: 8), x + 12 + Double(i - 1) * 4, y - q * 8)
        }
        return c.image()
    }

    private static func backdrop(_ page: JournalPage, width w: Int) -> CGImage? {
        let key = Key(page: page, width: w)
        if let b = backdrops[key] { return b }
        guard let c = PixelCanvas(width: w, height: height) else { return nil }
        let wd = Double(w)
        // Grass along the bottom, a flower tile here and there.
        for i in 0...(w / 16) {
            let v = (i * 7 + 3) % 11
            c.draw(WorldArt.tile("world-floor", v == 0 ? 1 + i % 4 : 0, 12), Double(i * 16), 32)
        }
        switch page {
        case .today:
            c.draw(WorldArt.tile("world-camp", 4, 0, 3, 3), 4, -8)               // the tent
            c.draw(WorldArt.tile("world-camp", 12, 5, 2, 2), 64, 12)             // the fire ring
            c.draw(WorldArt.tile("world-nature", 0, 11), wd - 22, 26)            // a sunflower
        case .keepsakes:
            c.draw(WorldArt.tile("world-element", 8, 7, 2, 2), 10, 10)           // the shelf it keeps things on
            c.draw(WorldArt.tile("world-element", 0, 7, 1, 2), 44, 10)           // a pot plant
            c.draw(WorldArt.tile("world-nature", 6, 11), wd - 24, 27)
        case .dex:
            c.draw(WorldArt.tile("world-nature", 6, 8, 2, 2), wd - 36, 8)        // a tree
            c.draw(WorldArt.tile("world-nature", 0, 10), wd * 0.55, 26)
            c.draw(WorldArt.tile("world-nature", 2, 10), wd * 0.62, 27)
            c.draw(WorldArt.tile("world-nature", 4, 14), 6, 26)
            c.draw(WorldArt.tile("world-nature", 1, 11), 22, 27)
        case .friends:
            c.draw(WorldArt.tile("world-nature", 5, 8), wd / 2 - 8, 25)          // the signpost
            c.draw(WorldArt.tile("world-nature", 3, 11), 8, 27)
            c.draw(WorldArt.tile("world-nature", 6, 11), wd - 24, 27)
        case .data:
            c.draw(WorldArt.tile("world-element", 8, 7, 2, 2), 10, 10)           // the bookcase
            c.draw(WorldArt.tile("world-element", 0, 7, 1, 2), 44, 10)           // a pot plant
            c.draw(WorldArt.tile("world-element", 2, 10, 3, 1), wd * 0.6 - 24, 24)   // the desk it reads at
        case .pet, .settings:
            break
        }
        let img = c.image()
        backdrops[key] = img
        return img
    }
}
