import Pow
import PulselingKit
import SwiftUI

/// Friends' gifts waiting to be opened (docs/design/12, 每天给好友送一件): a row of wrapped boxes, each with the
/// sender's pet peeking out; a treasure comes in gold. Tap one: it wiggles, then the lid comes off in a sheet.
struct GiftShelf: View {
    @Bindable var model: AppModel
    let gifts: [Gift]
    let friends: [Friend]

    @State private var opening: String?
    @State private var reveal: Reveal?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Reveal: Identifiable {
        let id: String
        let opened: GiftOpened
        let look: PetFigure.Look
        let kind: String
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(Array(gifts.enumerated()), id: \.element.id) { i, gift in
                    GiftBox(gift: gift, look: friend(gift.fromId)?.look, topper: friend(gift.fromId)?.topper, tint: tint(gift), opening: opening == gift.id, beckon: i == 0 && opening == nil && !reduceMotion) {
                        open(gift)
                    }
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
        .animation(Motion.pop, value: gifts.map(\.id))
        .sheet(item: $reveal) { r in
            GiftReveal(opened: r.opened, look: r.look, kind: r.kind)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .task {
            if UserDefaults.standard.string(forKey: "screen") == "friends-gift", let first = gifts.first { open(first) }
        }
    }

    private func friend(_ id: String) -> Friend? { friends.first { $0.id == id } }

    private func kind(_ gift: Gift) -> String {
        gift.rare ? "treasure" : friend(gift.fromId)?.types.first ?? friend(gift.fromId)?.starter ?? "grass"
    }

    private func tint(_ gift: Gift) -> Color { ItemLook.tint(kind(gift)) }

    /// The box wiggles for at least a moment while the server unwraps it, so a fast answer still reads as "opening".
    private func open(_ gift: Gift) {
        guard opening == nil else { return }
        opening = gift.id
        Task {
            let started = ContinuousClock.now
            let out = await model.openGift(gift)
            let left = .milliseconds(reduceMotion ? 0 : 550) - (ContinuousClock.now - started)
            if left > .zero { try? await Task.sleep(for: left) }
            opening = nil
            if let out {
                reveal = Reveal(id: gift.id, opened: out, look: friend(gift.fromId)?.look ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false), kind: kind(gift))
            }
        }
    }
}

private struct GiftBox: View {
    let gift: Gift
    let look: PetFigure.Look?
    var topper: String?
    let tint: Color
    let opening: Bool
    /// The first box hops now and then, so the row reads as something to tap.
    let beckon: Bool
    let open: () -> Void

    private static let gold = LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.42), Color(red: 0.93, green: 0.62, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        Button(action: open) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(gift.rare ? AnyShapeStyle(Self.gold) : AnyShapeStyle(tint.gradient))
                    // Ribbon: one band each way and a bow on top.
                    Rectangle().fill(.white.opacity(0.85)).frame(width: 9)
                    Rectangle().fill(.white.opacity(0.85)).frame(height: 9)
                    Image(systemName: "seal.fill").font(.system(size: 18)).foregroundStyle(.white)
                }
                .frame(width: 68, height: 68)
                .overlay(alignment: .bottomTrailing) {
                    if let look { PetFigure(look: look, size: 34).topper(topper, size: 34).offset(x: 12, y: 10) }
                }
                .conditionalEffect(.repeat(.shine(duration: 0.9), every: 2.6), condition: gift.rare)
                .conditionalEffect(.repeat(.wiggle(rate: .fast), every: 0.45), condition: opening)
                .conditionalEffect(.repeat(.jump(height: 10), every: 3.2), condition: beckon)
                Text(gift.fromName).font(.caption2.weight(.semibold)).foregroundStyle(Palette.muted).lineLimit(1)
            }
            .frame(width: 84)
        }
        .buttonStyle(.plain)
        .disabled(opening)
        .sensoryFeedback(.impact(weight: .light), trigger: opening)
        .accessibilityLabel(Text(gift.fromName))
        .accessibilityAddTraits(.isButton)
    }
}

/// What was inside: the find pops out of the box with a burst of sparkles (gold ones for a treasure), its name, and
/// who it's from.
struct GiftReveal: View {
    let opened: GiftOpened
    let look: PetFigure.Look
    let kind: String

    @State private var shown = false

    private var tint: Color { ItemLook.tint(kind) }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Particles(style: .sparkles(opened.rare ? [Color(red: 1, green: 0.85, blue: 0.4), .white, .orange] : [.white, tint]), trigger: shown ? 1 : 0)
                    .frame(width: 280, height: 240)
                Image(systemName: ItemLook.symbol(opened.item))
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 124, height: 124)
                    .background(tint.gradient, in: .circle)
                    .shimmer(opened.rare)
                    .scaleEffect(shown ? 1 : 0.2)
                    .rotationEffect(.degrees(shown ? 0 : -24))
                    .opacity(shown ? 1 : 0)
            }
            .frame(height: 200)
            Text(opened.itemName)
                .font(.title2.weight(.heavy))
                .opacity(shown ? 1 : 0)
                .offset(y: shown ? 0 : 10)
            HStack(spacing: 8) {
                PetFigure(look: look, size: 34)
                Text(opened.fromName).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .opacity(shown ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { withAnimation(Motion.pop.delay(0.1)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
        .sound(.chest, trigger: shown)
        .accessibilityElement(children: .combine)
    }
}
