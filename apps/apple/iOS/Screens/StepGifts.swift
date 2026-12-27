import PulselingKit
import SwiftUI

/// Growth steps (docs/design/33): every 30 growth opens a gift the next morning. The row on its page shows how far to
/// the next one; the sheet opens the gift. Pixel icons and blocks only, no sentences.

/// One gift as the sheet shows it. Built from the server's gift with plain values so the sheet doesn't depend on
/// the generated types.
struct GiftLook: Identifiable, Equatable {
    let id: String
    /// "skill" or "item".
    let kind: String
    /// The habit it followed (an echo type).
    let echo: String
    let icon: String
    let name: String
    /// Skill stars after this gift (0 for a skill just learned).
    let stars: Int?
    let isNew: Bool
    /// "+5" for beans.
    let plus: String?
    let plusIcon: String?

    /// A skill gift still to choose: its two options (empty otherwise).
    let options: [GiftOption]

    init(date: String, index: Int, kind: String, echo: String, skill: String?, skillName: String?, stars: Int?, learned: Bool?,
         item: String?, itemName: String?, beans: Int?, options: [GiftOption] = []) {
        id = "\(date)-\(index)"
        self.kind = kind
        self.echo = echo
        self.options = options.count > 1 ? options : []
        switch kind {
        case "skill" where skill == nil && !options.isEmpty:
            let first = options[0]
            icon = SkillLook.pixel(first.skill)
            name = first.name
            self.stars = first.learn ? 0 : first.stars + 1
            isNew = first.learn
            plus = nil
            plusIcon = nil
        case "skill":
            icon = SkillLook.pixel(skill ?? "")
            name = skillName ?? ""
            self.stars = stars
            isNew = learned ?? false
            plus = nil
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

/// One side of a skill gift's choice.
struct GiftOption: Identifiable, Equatable {
    let skill: String
    let name: String
    /// The habit it follows (an echo type).
    let echo: String
    /// Not known yet; else it gains a star.
    let learn: Bool
    /// Stars it has now.
    let stars: Int
    var id: String { skill }
    var icon: String { SkillLook.pixel(skill) }
}

/// The page's row: the blocks to the next gift, and the "settling in" block when the last gift was only an item
/// (the next one is a sure skill).
struct StepRow: View {
    let blocks: Int
    let remaining: Int
    let pity: Bool
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                PixelIcon(name: "Potion", size: 22)
                Text("下份礼物").font(PixelFont.font(16))
                Spacer(minLength: 2)
                Text(String(localized: "还差") + " " + String(remaining) + " " + String(localized: "成长"))
                    .font(PixelFont.font(14)).monospacedDigit()
                    .foregroundStyle(Paper.soft)
            }
            PixelBar(value: shown || reduceMotion ? Double(blocks) / 10 : 0,
                     color: ItemLook.gold, segments: 10, height: 10)
                .animation(reduceMotion ? nil : Motion.slow, value: blocks)
                .accessibilityHidden(true)
            if pity {
                HStack(spacing: 6) {
                    PixelIcon(name: "Camouflage", size: 18)
                    Text("下次必得技能").font(PixelFont.font(14))
                }.transition(.opacity)
            }
        }
        .foregroundStyle(Paper.ink)
        .animation(reduceMotion ? nil : Motion.fast, value: pity)
        .accessibilityElement(children: .combine)
    }
}

/// A gift being opened: the pet, the thing in a tile, its stars or beans, and the habit it followed.
struct GiftSheet: View {
    let gifts: [GiftLook]
    let display: PetDisplay
    /// A skill gift's option taken (the sheet shows it landing at once; the server follows).
    let pick: (String) -> Void
    let done: () -> Void

    @State private var index = 0
    @State private var shown = false
    @State private var burst = 0
    /// A two-option gift: the tile lifted now, and the one taken.
    @State private var chosen: String?
    @State private var picked: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gift: GiftLook { gifts[min(index, gifts.count - 1)] }
    private var choosing: Bool { !gift.options.isEmpty && picked == nil }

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
                    if gift.options.isEmpty {
                        single
                    } else {
                        choice
                    }
                    Group {
                        if choosing {
                            Button(action: confirm) { LeatherLabel(text: Text("就它")) }
                        } else {
                            Button(action: next) { LeatherLabel(text: Text("好")) }
                        }
                    }
                    .buttonStyle(PressScale())
                    .disabled(choosing && chosen == nil)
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
        .sensoryFeedback(.selection, trigger: chosen)
        .task(id: gift.id) {
            chosen = gift.options.first?.skill
            picked = nil
            shown = false
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.5, bounce: 0.4)) { shown = true }
            burst += 1
        }
    }

    /// One thing given: its tile, name and marks, and the habit it followed.
    private var single: some View {
        VStack(spacing: 14) {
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
                EchoChip(echo: gift.echo)
                Spacer(minLength: 0)
            }
        }
    }

    /// Two skills side by side: tap one to lift it, 「就它」 takes it; the other then leaves and the taken one lands.
    private var choice: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(gift.options.enumerated()), id: \.element.id) { i, option in
                if picked == nil || picked == option.skill {
                    Button {
                        withAnimation(reduceMotion ? Motion.fast : Motion.pop) { chosen = option.skill }
                    } label: {
                        PickTile(option: option, selected: chosen == option.skill, taken: picked == option.skill)
                    }
                    .buttonStyle(PressScale())
                    .disabled(picked != nil)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.3)
                    .rotationEffect(.degrees(shown || reduceMotion ? 0 : (i == 0 ? -12 : 12)))
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityAddTraits(chosen == option.skill ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func confirm() {
        guard let chosen else { return }
        withAnimation(reduceMotion ? Motion.base : Motion.pop) { picked = chosen }
        pick(chosen)
        burst += 1
    }

    /// What it did, in marks: stars for a skill, a plus for beans, a "new" star.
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

/// The habit a gift followed, as a small tinted chip.
private struct EchoChip: View {
    let echo: String

    var body: some View {
        PixelIcon(name: EchoLook.pixel(echo), size: 20)
            .padding(6)
            .pixelBox(fill: ItemLook.tint(echo).opacity(0.25), border: Paper.ink, notch: 3)
    }
}

/// One option of a skill gift: the skill book, its name, its stars with the one it would gain, and its habit. Lifted
/// with a gold edge when chosen; a new skill wears a gold star on its corner.
private struct PickTile: View {
    let option: GiftOption
    let selected: Bool
    /// Taken: the star it gains lights up.
    let taken: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lit: Int { option.learn ? 0 : option.stars + (taken ? 1 : 0) }

    var body: some View {
        VStack(spacing: 8) {
            PixelIcon(name: option.icon, size: 40)
                .frame(width: 64, height: 64)
                .pixelBox(fill: ItemLook.tint(option.echo).opacity(0.3), border: selected ? ItemLook.gold : Paper.ink, notch: 5)
            Text(option.name)
                .font(.subheadline.weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            stars
            EchoChip(echo: option.echo)
        }
        .foregroundStyle(Paper.ink)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .frame(maxWidth: 150)
        .pixelBox(fill: selected ? Paper.card : Paper.soft.opacity(0.18), border: selected ? ItemLook.gold : Paper.soft, notch: 6)
        .overlay(alignment: .topTrailing) {
            if option.learn {
                PixelGlyph(kind: .star, color: ItemLook.gold, size: 14)
                    .padding(5)
                    .pixelBox(fill: Paper.card, border: Paper.ink, notch: 3)
                    .offset(x: 8, y: -8)
            }
        }
        .shadow(color: Paper.ink.opacity(selected ? 0.55 : 0), radius: 0, x: 0, y: 5)
        .offset(y: selected && !reduceMotion ? -5 : 0)
        .saturation(selected || taken ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(option.name))
        .accessibilityValue(Text(verbatim: "\(lit)/5"))
    }

    /// Five stars: the lit ones gold, the one it would gain a faint gold.
    private var stars: some View {
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { i in
                PixelGlyph(kind: .star, color: color(i), size: 12)
            }
        }
        .animation(reduceMotion ? nil : Motion.pop, value: lit)
    }

    private func color(_ i: Int) -> Color {
        if i < lit { return ItemLook.gold }
        if !option.learn && !taken && i == option.stars { return ItemLook.gold.opacity(0.4) }
        return Paper.soft.opacity(0.35)
    }
}
