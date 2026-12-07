import PulselingKit
import SwiftUI

/// Growth steps (docs/design/33): every 30 growth opens a gift the next morning. The row on its page shows how far to
/// the next one; the sheet opens the gift. Pixel icons and blocks only, no sentences.

/// One gift as the sheet shows it. Built from the server's gift with plain values so the sheet doesn't depend on
/// the generated types.
struct GiftLook: Identifiable, Equatable {
    let id: String
    /// "skill", "power" or "item".
    let kind: String
    /// The habit it followed (an echo type).
    let echo: String
    let icon: String
    let name: String
    /// Skill stars after this gift (0 for a skill just learned).
    let stars: Int?
    let isNew: Bool
    /// "+6" for a power gift, "+5" for beans.
    let plus: String?
    let plusIcon: String?

    init(date: String, index: Int, kind: String, echo: String, skill: String?, skillName: String?, stars: Int?, learned: Bool?,
         stat: String?, statName: String?, amount: Int?, item: String?, itemName: String?, beans: Int?) {
        id = "\(date)-\(index)"
        self.kind = kind
        self.echo = echo
        switch kind {
        case "skill":
            icon = SkillLook.pixel(skill ?? "")
            name = skillName ?? ""
            self.stars = stars
            isNew = learned ?? false
            plus = nil
            plusIcon = nil
        case "power":
            let table: [String: String] = ["hp": "Heal", "recovery": "Potion", "attack": "AttackUpgrade", "speed": "Boot", "defense": "DefenseUpgrade"]
            icon = table[stat ?? ""] ?? "OrbLight"
            name = statName ?? ""
            self.stars = nil
            isNew = false
            plus = amount.map { "+\($0)" }
            plusIcon = nil
        default:
            icon = ItemLook.pixel(item ?? "", kind: echo)
            name = itemName ?? ""
            self.stars = nil
            isNew = beans == nil
            plus = beans.map { "+\($0)" }
            plusIcon = beans == nil ? nil : "Money"
        }
    }
}

/// The page's row: the blocks to the next gift, and the "settling in" block when the last gift was only an item
/// (the next one is a sure skill or power gift).
struct StepRow: View {
    let blocks: Int
    let pity: Bool
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            PixelIcon(name: "Potion", size: 24)
            PixelBar(value: shown ? Double(blocks) / 10 : 0, color: ItemLook.gold, segments: 10, height: 12)
                .animation(reduceMotion ? nil : Motion.slow, value: blocks)
            if pity {
                PixelIcon(name: "Camouflage", size: 24)
                    .padding(6)
                    .pixelBox(fill: Color(red: 0.9, green: 0.85, blue: 0.95), border: Paper.ink, notch: 3)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.pop, value: pity)
        .surface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("下一格"))
        .accessibilityValue(Text(verbatim: "\(blocks)/10"))
    }
}

/// A gift being opened: the pet, the thing in a tile, its stars or amount, and the habit it followed.
struct GiftSheet: View {
    let gifts: [GiftLook]
    let display: PetDisplay
    let done: () -> Void

    @State private var index = 0
    @State private var shown = false
    @State private var burst = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gift: GiftLook { gifts[min(index, gifts.count - 1)] }

    var body: some View {
        ZStack {
            BattleField(dim: true).ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer(minLength: 20)
                ZStack {
                    LivePet(look: .init(display), size: 170, mood: .happy)
                    PixelBurst(trigger: burst, cool: false, size: 190).allowsHitTesting(false)
                }
                Spacer(minLength: 4)
                VStack(spacing: 14) {
                    Text("长大一格")
                        .font(PixelFont.font(30))
                        .foregroundStyle(ItemLook.gold)
                        .shadow(color: Paper.ink, radius: 0, x: 3, y: 3)
                    HStack(spacing: 16) {
                        PixelIcon(name: gift.icon, size: 52)
                            .frame(width: 84, height: 84)
                            .pixelBox(fill: ItemLook.tint(gift.echo).opacity(0.3), border: ItemLook.gold, notch: 6)
                            .scaleEffect(shown || reduceMotion ? 1 : 0.3)
                            .rotationEffect(.degrees(shown || reduceMotion ? 0 : -12))
                        VStack(alignment: .leading, spacing: 8) {
                            Text(gift.name).font(.title3.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.8)
                            detail
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 6) {
                        PixelIcon(name: EchoLook.pixel(gift.echo), size: 20)
                            .padding(6)
                            .pixelBox(fill: ItemLook.tint(gift.echo).opacity(0.25), border: Paper.ink, notch: 3)
                        Spacer(minLength: 0)
                    }
                    Button(action: next) { LeatherLabel(icon: "Kunai", text: Text("好")) }
                        .buttonStyle(PressScale())
                }
                .foregroundStyle(Paper.ink)
                .padding(16)
                .pixelBox(fill: Paper.card, border: Paper.ink, notch: 8)
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
        .id(gift.id)
        .sensoryFeedback(.success, trigger: burst)
        .sound(.chest, trigger: burst)
        .task(id: gift.id) {
            shown = false
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.5, bounce: 0.4)) { shown = true }
            burst += 1
        }
    }

    /// What it did, in marks: stars for a skill, a plus for a power gift or beans, a "new" star.
    @ViewBuilder
    private var detail: some View {
        if let stars = gift.stars {
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { i in
                    PixelGlyph(kind: .star, color: i < stars ? ItemLook.gold : Paper.soft.opacity(0.35), size: 16)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("星级"))
            .accessibilityValue(Text(verbatim: "\(stars)/5"))
        }
        HStack(spacing: 8) {
            if gift.isNew { PixelGlyph(kind: .star, color: ItemLook.gold, size: 16) }
            if let plus = gift.plus {
                if let icon = gift.plusIcon { PixelIcon(name: icon, size: 20) }
                Text(verbatim: plus).font(PixelFont.font(20)).foregroundStyle(Paper.good)
            }
        }
    }

    private func next() {
        if index + 1 < gifts.count {
            withAnimation(Motion.base) { index += 1 }
        } else {
            done()
        }
    }
}
