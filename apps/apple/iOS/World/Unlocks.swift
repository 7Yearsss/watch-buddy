import PulselingKit
import SwiftUI

/// The first week, one new thing a day (docs/design/54). Every rule runs from day 0; only the way in to each thing
/// waits for its day, so a new player isn't shown seven bookmarks, two set-out spots, talk, classes and travel at
/// once. Anything that already has something in it opens early, and a page a notification or the pet asks for opens
/// on the spot. Players who hatched before this existed see everything (the newbie flag is only set at naming).
enum Unlock: String, CaseIterable {
    case dex, lure, talk, keepsakes, study, friends, trip

    /// The pet's day (0: hatching day) it opens on.
    var day: Int {
        switch self {
        case .dex: 1
        case .lure: 2
        case .talk: 3
        case .keepsakes: 4
        case .study: 5
        case .friends: 7
        case .trip: 8
        }
    }

    /// What the pet says the first time it's open (nil: its own moment already says enough, like the evolution day).
    var line: String.LocalizationValue? {
        switch self {
        case .dex: "我把见过的都记下来了"
        case .lure: "放点好吃的在这儿，会有客人来"
        case .talk: "我好像能跟你说话了"
        case .keepsakes: nil
        case .study: "明天有 Boss，去上节课吧"
        case .friends: "下周的 Boss 可以叫朋友一起打"
        case .trip: "想出远门看看"
        }
    }

    /// The journal page it opens, if it is one.
    var page: JournalPage? {
        switch self {
        case .dex: .dex
        case .keepsakes: .keepsakes
        case .friends: .friends
        default: nil
        }
    }
}

enum Unlocks {
    /// Set when a new pet is named; missing for everyone who hatched before, so they keep everything.
    static let newbieKey = "unlocks.newbie"
    /// Announced already, comma separated.
    static let seenKey = "unlocks.seen"
    /// Opened early by a link or the pet (a page asked for), comma separated.
    static let forcedKey = "unlocks.forced"
    /// Everything is open from this day on.
    static let allDay = 14

    @MainActor static func open(_ u: Unlock, view: PetView, model: AppModel) -> Bool {
        let d = UserDefaults.standard
        guard d.bool(forKey: newbieKey), !model.demo, !model.tour else { return true }
        let day = Int(view.dayNumber)
        if day >= allDay || day >= u.day { return true }
        if (d.string(forKey: forcedKey) ?? "").split(separator: ",").contains(Substring(u.rawValue)) { return true }
        // Something is already there: never hide it.
        switch u {
        case .dex: return !view.roster.isEmpty
        case .lure: return (view.world?.spots ?? []).contains { !$0.items.isEmpty }
        case .talk: return view.aiOk != nil || model.account?.plus == true
        case .keepsakes: return view.album.count > 1
        case .study: return false
        case .friends: return model.friends?.friends.isEmpty == false || model.friends?.gifts.isEmpty == false || model.invite != nil
        case .trip: return view.world?.trip != nil || (view.world?.trips ?? 0) > 0
        }
    }

    /// Open it now and for good (a notification or the pet asked for its page).
    static func force(_ u: Unlock) {
        let d = UserDefaults.standard
        var set = Set((d.string(forKey: forcedKey) ?? "").split(separator: ",").map(String.init))
        set.insert(u.rawValue)
        d.set(set.sorted().joined(separator: ","), forKey: forcedKey)
    }

    /// The journal's pages that are open, in book order.
    @MainActor static func pages(view: PetView, model: AppModel) -> [JournalPage] {
        JournalPage.allCases.filter { p in
            guard let u = Unlock.allCases.first(where: { $0.page == p }) else { return true }
            return open(u, view: view, model: model)
        }
    }

    /// The newest thing open but not announced yet (one a day: the others just show), marking all due as seen.
    @MainActor static func announce(view: PetView, model: AppModel) -> Unlock? {
        let d = UserDefaults.standard
        guard d.bool(forKey: newbieKey) else { return nil }
        var seen = Set((d.string(forKey: seenKey) ?? "").split(separator: ",").map(String.init))
        let due = Unlock.allCases.filter { !seen.contains($0.rawValue) && open($0, view: view, model: model) }
        guard let newest = due.max(by: { $0.day < $1.day }) else { return nil }
        seen.formUnion(due.map(\.rawValue))
        d.set(seen.sorted().joined(separator: ","), forKey: seenKey)
        return newest
    }

    /// Bookmarks opened since they appeared (their gold dot goes), comma separated.
    static let visitedKey = "unlocks.visited"

    static func isNew(_ p: JournalPage) -> Bool {
        let d = UserDefaults.standard
        guard d.bool(forKey: newbieKey), let u = Unlock.allCases.first(where: { $0.page == p }) else { return false }
        return !(d.string(forKey: visitedKey) ?? "").split(separator: ",").contains(Substring(u.rawValue))
    }

    static func visit(_ p: JournalPage) {
        guard let u = Unlock.allCases.first(where: { $0.page == p }) else { return }
        let d = UserDefaults.standard
        var set = Set((d.string(forKey: visitedKey) ?? "").split(separator: ",").map(String.init))
        guard set.insert(u.rawValue).inserted else { return }
        d.set(set.sorted().joined(separator: ","), forKey: visitedKey)
    }
}

/// The first week's path on Today (docs/design/54 §4.4): eight days, one new thing each. Days gone are sealed, today
/// is lit with its name, tomorrow shows faintly and the rest wait as question marks, so the next thing is always in
/// sight. It isn't a check-in: a missed day loses nothing and is sealed all the same. Gone after day 7.
struct FirstWeekPath: View {
    let day: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let names: [LocalizedStringKey] = ["照顾", "早上", "访客", "说话", "长大", "上课", "Boss", "好友"]
    private static let icons = ["Heal", "Sun", "Put", "Talk", "Upgrade", "Scroll", "Armor", "Friends"]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<8, id: \.self) { i in
                VStack(spacing: 3) {
                    ZStack {
                        if i <= day + 1 {
                            PixelIcon(name: Self.icons[i], size: 20).opacity(i < day ? 0.35 : i == day ? 1 : 0.3)
                        } else {
                            PixelGlyph(kind: .question, color: Paper.soft.opacity(0.5), size: 12)
                        }
                        if i < day, let seal = JournalArt.seal {
                            Image(uiImage: seal).interpolation(.none).resizable().frame(width: 22, height: 22)
                                .rotationEffect(.degrees(-12))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background {
                        if i == day {
                            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ItemLook.gold.opacity(0.22))
                        }
                    }
                    Group {
                        if i == day { Text(Self.names[i]) } else if i == day + 1 { Text("明天") } else { Text(verbatim: " ") }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(i == day ? Paper.ink : Paper.soft)
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(i <= day + 1 ? Text(Self.names[i]) : Text(verbatim: "?"))
                .accessibilityValue(i < day ? Text("完成") : i == day ? Text("今天") : i == day + 1 ? Text("明天") : Text(""))
            }
        }
        .padding(8)
        .paperCard(padding: 0)
    }
}
