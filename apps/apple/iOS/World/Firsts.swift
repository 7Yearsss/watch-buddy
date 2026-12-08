import PulselingKit
import SwiftUI

/// The first times (docs/design/21, H): the first job done, the first class graded A, the first thing found on the way.
/// Each happens once, gets a stamp of its own with a ceremony, and the stamp stays on the keepsakes page.
enum Firsts {
    static let key = "firsts"

    enum Kind: String, CaseIterable { case work, grade, find, boss, grow, friend, trip }

    static func earned(_ raw: String) -> Set<Kind> { Set(raw.split(separator: ",").compactMap { Kind(rawValue: String($0)) }) }

    /// The first first this outing brings, claimed now (nil: nothing new). One ceremony a time; the others wait for the next.
    @discardableResult
    static func claim(for back: OutingBack, defaults: UserDefaults = .standard) -> Kind? {
        let have = earned(defaults.string(forKey: key) ?? "")
        let kind: Kind?
        if back.work && !have.contains(.work) { kind = .work }
        else if !back.work && back.grade == "A" && !have.contains(.grade) { kind = .grade }
        else if back.found != nil && !have.contains(.find) { kind = .find }
        else { kind = nil }
        guard let kind else { return nil }
        defaults.set((have.union([kind])).map(\.rawValue).sorted().joined(separator: ","), forKey: key)
        return kind
    }

    /// Claims one first on its own (nil if it was already had).
    @discardableResult
    static func claim(_ kind: Kind, defaults: UserDefaults = .standard) -> Kind? {
        let have = earned(defaults.string(forKey: key) ?? "")
        guard !have.contains(kind) else { return nil }
        defaults.set(have.union([kind]).map { $0.rawValue }.sorted().joined(separator: ","), forKey: key)
        return kind
    }

    /// The firsts the pet's story already holds: a boss beaten, grown past a baby, a monster befriended.
    static func reached(_ view: PetView) -> [Kind] {
        var out: [Kind] = []
        if view.battle?.won == true { out.append(.boss) }
        if view.display.stage.rawValue != "baby" { out.append(.grow) }
        if view.roster.contains { $0.captured } { out.append(.friend) }
        if (view.world?.trips ?? 0) > 0 { out.append(.trip) }
        return out
    }

    @MainActor @ViewBuilder static func glyph(_ kind: Kind, size: CGFloat) -> some View {
        switch kind {
        case .work: art("world-i-letter", size)
        case .grade: Text(verbatim: "A").font(PixelFont.font(size * 0.9)).foregroundStyle(Paper.ink)
        case .find: art("world-i-shell", size)
        case .boss: art("world-i-star", size)
        case .grow: art("world-i-seed", size)
        case .friend: art("world-i-clover", size)
        case .trip: art("world-i-scroll", size)
        }
    }

    @MainActor @ViewBuilder private static func art(_ name: String, _ size: CGFloat) -> some View {
        if let ui = UIImage(named: name) { Image(uiImage: ui).interpolation(.none).resizable().frame(width: size, height: size) }
    }

    /// Its one-word name under the stamp.
    static func word(_ kind: Kind) -> LocalizedStringKey {
        switch kind {
        case .work: "打工"
        case .grade: "拿 A"
        case .find: "带回"
        case .boss: "Boss"
        case .grow: "长大"
        case .friend: "交友"
        case .trip: "旅行"
        }
    }

    static func label(_ kind: Kind) -> LocalizedStringKey {
        switch kind {
        case .work: "第一次打工"
        case .grade: "第一次拿 A"
        case .find: "第一次带回东西"
        case .boss: "第一次打赢 Boss"
        case .grow: "第一次长大"
        case .friend: "第一次交到朋友"
        case .trip: "第一次旅行回来"
        }
    }
}

/// The stamp coming down on a first: the paper slip, the seal landing on it, a thump. Tap to put it away.
struct FirstCeremony: View {
    let kind: Firsts.Kind
    let done: () -> Void
    @State private var down = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(down ? 0.28 : 0).ignoresSafeArea()
                .onTapGesture(perform: done)
            VStack(spacing: 14) {
                Firsts.glyph(kind, size: 44)
                    .scaleEffect(down ? 1 : 0.6).opacity(down ? 1 : 0)
                ZStack {
                    if let seal = JournalArt.seal {
                        Image(uiImage: seal).interpolation(.none).resizable().frame(width: 72, height: 72)
                    } else {
                        Circle().fill(Color(red: 0.6, green: 0.13, blue: 0.16)).frame(width: 64, height: 64)
                    }
                }
                .rotationEffect(.degrees(-10))
                .scaleEffect(down ? 1 : (reduceMotion ? 1 : 2.4))
                .opacity(down ? 1 : 0)
            }
            .padding(.vertical, 26).padding(.horizontal, 44)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 2))
            .shadow(color: .black.opacity(0.25), radius: 0, x: 0, y: 4)
            .scaleEffect(down ? 1 : 0.94)
            .opacity(down ? 1 : 0)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: down) { _, now in now }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(Firsts.label(kind)))
        .accessibilityAddTraits(.isButton)
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.3)) { down = true }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 140))
            JournalSound.stamp()
            try? await Task.sleep(for: .milliseconds(2300))
            done()
        }
    }
}

/// The keepsakes page's row of stamps: a dashed slot for each first, the seal in the ones that have happened.
struct StampShelf: View {
    @AppStorage(Firsts.key) private var raw = ""

    var body: some View {
        let have = Firsts.earned(raw)
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "第一次", trailing: "\(have.count)/\(Firsts.Kind.allCases.count)")
            HStack(alignment: .top, spacing: 6) {
                ForEach(Firsts.Kind.allCases, id: \.self) { kind in
                    cell(kind, on: have.contains(kind))
                }
            }
            .padding(10)
            .paperCard(padding: 0)
        }
    }

    /// The stamp's dashed box (sealed once it happened) and its one-word name.
    private func cell(_ kind: Firsts.Kind, on: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Paper.soft.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                Firsts.glyph(kind, size: 24).opacity(on ? 0.35 : 1)
                if on, let seal = JournalArt.seal {
                    Image(uiImage: seal).interpolation(.none).resizable().frame(width: 32, height: 32).rotationEffect(.degrees(-12))
                }
            }
            .frame(height: 50)
            Text(Firsts.word(kind)).font(.system(size: 10, weight: .semibold)).foregroundStyle(Paper.soft)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(Text(Firsts.label(kind)))
        .accessibilityValue(on ? Text("完成") : Text(""))
    }
}
