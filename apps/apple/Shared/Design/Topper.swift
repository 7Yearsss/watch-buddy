import SwiftUI

/// The little pixel thing a pet wears on its head (unlocked one per earned badge). Drawn on a pixel grid the same
/// scale as the pet's sprite, so it sits on any form; `size` is the pet's size.
struct Topper: View {
    /// Off for now (docs/design/42 §8): the code-drawn shapes read as a demo. The server still keeps and hands them
    /// out; nothing on the head, and no wardrobe, until they're redrawn. The snow pile, umbrella and cake are weather
    /// and birthday, not something worn, and still show.
    static let worn = false

    let id: String
    var size: CGFloat = 120

    private static let palette: [Character: Color] = [
        "g": Color(red: 0.36, green: 0.75, blue: 0.36), "G": Color(red: 0.18, green: 0.5, blue: 0.22),
        "b": Color(red: 0.55, green: 0.36, blue: 0.2), "p": Color(red: 1, green: 0.55, blue: 0.7),
        "Y": Color(red: 1, green: 0.85, blue: 0.3), "y": Color(red: 0.98, green: 0.74, blue: 0.16),
        "r": Color(red: 0.92, green: 0.3, blue: 0.35), "R": Color(red: 0.65, green: 0.12, blue: 0.2),
        "o": Color(red: 1, green: 0.6, blue: 0.2), "B": Color(red: 0.3, green: 0.55, blue: 1),
        "k": Color(red: 0.25, green: 0.25, blue: 0.3), "w": .white,
    ]

    static let art: [String: [String]] = [
        "leaf": ["...gg..", "..gGgg.", ".gGgg..", "...b..."],
        "flower": [".p.p.", "ppYpp", ".p.p.", "..g.."],
        "bow": ["rr...rr", "rRr.rRr", "rrrRrrr", "rRr.rRr", "rr...rr"],
        "star": ["...y...", "..yYy..", "yyyYyyy", ".yyYyy.", ".yy.yy."],
        "party": ["...o...", "...p...", "..pBp..", ".pBpBp.", "pBpBpBp"],
        "crown": ["y..y..y", "yy.y.yy", "yyyyyyy", "yRyByRy", "yyyyyyy"],
        "halo": [".yYYYy.", "y.....y", ".yYYYy."],
        "antenna": ["..r..", "..k..", "..k..", ".kkk."],
        "sun-visor": ["B.....B", "BBBYBBB", "yyyyyyy"],
        "nightcap": ["...BBB..", "..BBYBBB", ".BBBB..B", ".BBBB..w", "wwwwww.."],
        "flower-crown": [".p..o..p.", "pYpoYopYp", "gpgGoGgpg"],
        "detective": ["...bbb...", "..bbbbb..", "..kkkkk..", "bbbbbbbbb"],
        // Festive ones, worn while an event runs (remote config), not unlocked by badges.
        "santa": ["....w", "...rr", "..rrr.", ".rrrrr.", "wwwwwww"],
        "lantern": ["..y..", ".rrr.", "rrYrr", "rrYrr", ".rrr.", "..y.."],
        "earmuffs": [".kkkkk.", "k.....k", "w.....w", "ww...ww"],
        // Not toppers to wear: the milestone-day cake (its flame is drawn apart, so it can flicker and go out)…
        "cake": ["....p....", "....w....", "....p....", ".wwwwwww.", "wpwwpwwpw", "ppppppppp", "wwwwwwwww", "rrrrrrrrr", ".bbbbbbb."],
        // …the snow that piles on its head on a snowy day (shake the phone to knock it off)…
        "snowcap": ["..ww...", ".wwwww.", "wwwwwww"],
        // …and what it holds over its head when it rains.
        "umbrella": ["....rrr....", "..rrrrrrr..", ".rRrrRrrRr.", "rrrrrrrrrrr", ".....k.....", ".....k.....", ".....k.....", "....kk....."],
    ]

    var body: some View {
        let rows = Self.art[id] ?? []
        let px = size / 24
        let w = CGFloat(rows.map(\.count).max() ?? 0) * px
        let h = CGFloat(rows.count) * px
        Canvas { ctx, _ in
            for (y, row) in rows.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let c = Self.palette[ch] else { continue }
                    ctx.fill(Path(CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px + 0.5, height: px + 0.5)), with: .color(c))
                }
            }
        }
        .frame(width: w, height: h)
        .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// The festive topper of an event running now (remote config): worn by any pet whose owner picked none.
    @Entry var festiveTopper: String? = nil
}

private struct TopperOverlay: ViewModifier {
    let id: String?
    let size: CGFloat
    let drop: CGFloat
    @Environment(\.festiveTopper) private var festive

    func body(content: Content) -> some View {
        let worn = Topper.worn ? id ?? festive : nil
        content
            .overlay(alignment: .top) {
                if let worn {
                    Topper(id: worn, size: size)
                        .offset(y: size * drop)
                        .id(worn)
                        .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.36, bounce: 0.3), value: worn)
    }
}

extension View {
    /// A topper on the pet's head: centred above the sprite, sitting just into its top edge; the event's festive one
    /// when the owner picked none. `drop`: how far down (in pet sizes) it sits; the watch's smaller sprites sit lower.
    func topper(_ id: String?, size: CGFloat, drop: CGFloat = 0.12) -> some View {
        modifier(TopperOverlay(id: id, size: size, drop: drop))
    }
}
