import PulselingKit
import SwiftUI

struct LureSpotID: Identifiable { let id: String }

/// One of the four places to set things out (docs/design/18): what's there (tap to take it back), who came today and
/// their hearts, what in the pocket could go there (tap to set it out), and the shop, paid in heartbeat beans.
struct LureSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    let spot: String
    @State private var busy = false
    /// The visitor tapped, and what it said.
    @State private var said: (species: String, line: String)?
    /// The crop just picked, shown at once while the server takes it.
    @State private var sowing: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Things that bring visitors, in the shop's order (packages/engine lure.ts LURE_ITEMS).
    static let lureItems = ["onigiri", "berry", "carrot", "radish", "beet", "acorn", "fish", "honey", "blanket", "stool", "pot", "flute", "mirror", "cup", "clover", "shell", "star"]

    private var world: WorldState? { view.world }
    private var here: [String] { world?.spots?.first { $0.spot == spot }?.items ?? [] }
    private struct Held: Hashable { let item: String; let count: Int }
    private var pocket: [Held] {
        let counts = Dictionary((world?.pocket ?? []).map { ($0.item, $0.count) }, uniquingKeysWith: +)
        return Self.lureItems.compactMap { i in counts[i].flatMap { $0 > 0 ? Held(item: i, count: $0) : nil } }
    }
    private var beans: Int { world?.beans ?? 0 }
    private var visitors: [RulesEngine.Visit] { model.visitorsToday.filter { $0.spot == spot } }
    private var locked: [String: String] { PocketSheet.locked(world) }
    private var hearts: [String: Int] { Dictionary((world?.hearts ?? []).map { ($0.species, $0.n) }, uniquingKeysWith: max) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PanelTitle(title: Self.title(spot)) { Beans(n: world?.beans ?? 0, today: model.beansToday) }
                slots
                pull
                if spot == "garden" { sowRow }
                if !visitors.isEmpty { guests }
                if !pocket.isEmpty { pocketRow }
                shop
                if let lms = world?.landmarks, !lms.isEmpty {
                    LandmarkShop(model: model, landmarks: lms.map { .init(id: $0.id.rawValue, price: $0.price, built: $0.built, lit: model.landmarkLit($0.id.rawValue) || $0.litYesterday) }, beans: beans)
                }
            }
            .padding(20)
        }
        .islandPanel()
        .sensoryFeedback(.success, trigger: beans) { old, new in new < old }
        .animation(reduceMotion ? nil : Motion.pop, value: here)
        .animation(reduceMotion ? nil : Motion.pop, value: pocket)
    }

    static func title(_ spot: String) -> LocalizedStringKey {
        switch spot {
        case "fire": "火堆旁"
        case "pond": "池塘边"
        case "garden": "菜园边"
        default: "大石头上"
        }
    }

    // MARK: What's here

    private var slots: some View {
        HStack(spacing: 12) {
            ForEach(0..<2, id: \.self) { i in
                if i < here.count {
                    Button { act(.takeBack(place: spot, index: i)) } label: {
                        PocketTile(item: here[i], size: 64)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(PocketSheet.name(here[i]))
                    .accessibilityHint(Text("收回口袋"))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Paper.soft.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .frame(width: 84, height: 84)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: The week's pull

    /// How well this week has gone (the weekly energy): at half, the rarest visitors can come (engine lure.ts).
    private var pull: some View {
        let w = min(1, max(0, world?.weekly ?? 0))
        let on = w >= 0.5
        return HStack(spacing: 8) {
            Text("引力").font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
            PixelBar(value: w, color: Paper.fire, segments: 10, height: 8)
                .animation(reduceMotion ? nil : Motion.slow, value: w)
            HStack(spacing: 1) {
                ForEach(0..<3, id: \.self) { _ in Image(systemName: on ? "star.fill" : "star") }
            }
            .font(.caption2)
            .foregroundStyle(on ? ItemLook.gold : Paper.soft.opacity(0.6))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: "\(Int((w * 100).rounded()))%"))
    }

    // MARK: What to plant (docs/design/46)

    /// The crop the next seeds come up as. Each is a different visitor's favourite, and does its own thing eaten.
    private var sowRow: some View {
        let chosen = sowing ?? world?.sow
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "种")
            HStack(spacing: 10) {
                ForEach(["carrot", "radish", "beet"], id: \.self) { crop in
                    let on = chosen == crop
                    Button {
                        guard !on else { return }
                        sowing = crop
                        act(.sow(item: crop))
                    } label: {
                        VStack(spacing: 4) {
                            PocketTile(item: crop, size: 36)
                            Text(PocketSheet.name(crop)).font(.caption.weight(.semibold)).foregroundStyle(on ? Paper.ink : Paper.soft)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Paper.well.opacity(on ? 0.75 : 0.25)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Paper.ink.opacity(on ? 0.5 : 0), lineWidth: 1.5))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(PocketSheet.name(crop))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : Motion.pop, value: chosen)
            .sensoryFeedback(.selection, trigger: chosen)
        }
    }

    // MARK: Who came

    /// Today's visitors here, each species once with how many came.
    private struct Guest: Hashable { let species: String; var n: Int }
    private var guestGroups: [Guest] {
        var out: [Guest] = []
        for v in visitors {
            if let i = out.firstIndex(where: { $0.species == v.species }) { out[i].n += 1 } else { out.append(Guest(species: v.species, n: 1)) }
        }
        return out
    }

    /// Who came: its hearts, and under them what they lead to. Not yet a friend: the skill three hearts teach. A friend
    /// already: what it does when it comes (a seed left in the pocket, the garden watered).
    private var guests: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(guestGroups, id: \.species) { g in
                    let entry = view.roster.first { $0.id == g.species }
                    let friend = entry?.captured ?? false
                    let h = friend ? 3 : min(3, (hearts[g.species] ?? 0) + 1)
                    Button {
                        let pet = view.petName ?? view.display.stageName
                        guard let line = ResidentLines.say(g.species, hearts: hearts[g.species] ?? 0, pet: pet, steps: model.stepsSoFar) else { return }
                        JournalSound.world("boop", volume: 0.3)
                        said = said?.species == g.species ? nil : (g.species, line)
                    } label: {
                        VStack(spacing: 4) {
                            PetFigure(look: .wild(id: g.species, caught: true), size: 64)
                                .overlay(alignment: .topTrailing) {
                                    if g.n > 1 {
                                        Text(verbatim: "×\(g.n)").font(.caption2.weight(.heavy).monospacedDigit())
                                            .padding(.horizontal, 5).padding(.vertical, 1)
                                            .background(Capsule().fill(Paper.ink)).foregroundStyle(.white)
                                    }
                                }
                            HStack(spacing: 2) {
                                ForEach(0..<3, id: \.self) { k in
                                    Image(systemName: k < h ? "heart.fill" : "heart")
                                        .font(.caption2).foregroundStyle(Color(red: 0.86, green: 0.3, blue: 0.35))
                                }
                            }
                            if friend {
                                HStack(spacing: 6) {
                                    HStack(spacing: 2) {
                                        PocketTile.sprite("seed", size: 12)
                                        Text("种子").font(.caption2.weight(.semibold))
                                    }
                                    HStack(spacing: 2) {
                                        Image(systemName: "drop.fill").font(.caption2).foregroundStyle(Paper.night)
                                        Text("浇水").font(.caption2.weight(.semibold))
                                    }
                                }
                                .foregroundStyle(Paper.soft)
                            } else if let skill = entry?.teachesName {
                                HStack(spacing: 2) {
                                    Image(systemName: "sparkles").font(.caption2)
                                    Text(verbatim: skill).font(.caption2.weight(.semibold)).lineLimit(1)
                                }
                                .foregroundStyle(Paper.soft)
                            }
                        }
                        .frame(minWidth: 84)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(verbatim: entry?.name ?? ""))
                    .accessibilityValue(friend ? Text("朋友") : Text("\(h)/3"))
                }
                Spacer(minLength: 0)
            }
            if let said {
                Text(verbatim: "「\(said.line)」")
                    .font(.callout)
                    .foregroundStyle(Paper.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(said.species)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : Motion.base, value: said?.line)
        .paperCard(padding: 10)
    }

    // MARK: Pocket

    /// A plain grid, not a sideways scroller: inside the sheet's own scroll and drag, a quick tap on a tile in a
    /// nested scroller could be taken for the start of a drag and lost, so it seemed to need a long press.
    private var pocketRow: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 10)], alignment: .leading, spacing: 10) {
            Group {
                ForEach(pocket, id: \.item) { p in
                    let land = locked[p.item]
                    Button { act(.setOut(place: spot, item: p.item)) } label: {
                        VStack(spacing: 3) {
                            PocketTile(item: p.item, size: 48, count: p.count)
                                .opacity(land == nil ? 1 : 0.45)
                            if let land { LockedLand(land: land) }
                        }
                    }
                    .buttonStyle(PressScale())
                    .disabled(here.count >= 2 || busy || land != nil)
                    .accessibilityLabel(PocketSheet.name(p.item))
                    .accessibilityHint(land == nil ? Text("摆在这里") : Text(""))
                }
            }
        }
    }

    // MARK: Shop

    private var shop: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(world?.shop ?? [], id: \.item) { offer in
                let afford = beans >= offer.price
                Button { act(.buy(item: offer.item)) } label: {
                    VStack(spacing: 4) {
                        PocketTile(item: offer.item, size: 44)
                        HStack(spacing: 3) {
                            BeanIcon(size: 12)
                            Text(verbatim: "\(offer.price)").font(.caption.weight(.heavy).monospacedDigit())
                        }
                    }
                    .opacity(afford ? 1 : 0.4)
                }
                .buttonStyle(PressScale())
                .disabled(!afford || busy)
                .accessibilityLabel(PocketSheet.name(offer.item))
                .accessibilityValue(Text("\(offer.price)"))
            }
        }
        .paperCard(padding: 12)
    }

    private func act(_ action: WorldAction) {
        guard !busy else { return }
        busy = true
        Task {
            await model.lure(action)
            busy = false
            sowing = nil
            switch action {
            case .buy: JournalSound.world("coin")
            case .takeBack: JournalSound.world("pop", volume: 0.3)
            case .sow: break
            default: JournalSound.world("drop", volume: 0.35)
            }
        }
    }
}

/// An item's world sprite on a small paper tile, with a count when there's more than one.
struct PocketTile: View {
    let item: String
    var size: CGFloat
    var count = 0

    /// Just the sprite, no tile: small, beside a word.
    @ViewBuilder static func sprite(_ item: String, size: CGFloat) -> some View {
        if let ui = UIImage(named: "world-i-\(item)") {
            Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().frame(width: size, height: size)
        }
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let ui = UIImage(named: "world-i-\(item)") {
                    Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().padding(size * 0.18)
                } else {
                    Color.clear
                }
            }
            .frame(width: size + 20, height: size + 20)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.well.opacity(0.45)))
            if count > 1 {
                Text(verbatim: "\(count)").font(.caption2.weight(.heavy).monospacedDigit())
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(Paper.ink)).foregroundStyle(.white)
                    .offset(x: 4, y: 4)
            }
        }
    }
}

/// A keepsake from a place not open yet: a lock and the place's name (a trip there opens it).
struct LockedLand: View {
    let land: String
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "lock.fill").font(.caption2)
            Text(Trips.name(land)).font(.caption2.weight(.semibold)).lineLimit(1)
        }
        .foregroundStyle(Paper.soft)
        .accessibilityElement(children: .combine)
    }
}

/// Heartbeat beans: the pixel full heart (Ninja Adventure, CC0).
struct BeanIcon: View {
    var size: CGFloat = 16
    var body: some View {
        if let ui = UIImage(named: "bean") {
            Image(uiImage: ui).interpolation(.none).resizable().frame(width: size, height: size)
        } else {
            Image(systemName: "heart.fill").font(.system(size: size * 0.8)).foregroundStyle(.pink)
        }
    }
}

/// The beans to spend, and what today has earned so far (it lands with tomorrow morning's settlement).
struct Beans: View {
    let n: Int
    var today = 0

    var body: some View {
        HStack(spacing: 5) {
            BeanIcon(size: 18)
            Text(verbatim: "\(n)").font(.headline.monospacedDigit()).contentTransition(.numericText(value: Double(n)))
            if today > 0 {
                Text(verbatim: "+\(today)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Paper.good)
            }
        }
        .animation(Motion.base, value: n)
        .accessibilityElement()
        .accessibilityLabel(Text("心跳豆 \(n)"))
    }
}
