import SwiftUI

/// What an outing brought home, kept as a postcard: the picture of where it went, what it brought, and a line in its
/// own words (written on the server, kept here). They live on the phone, newest first.
struct Postcard: Codable, Identifiable, Equatable {
    /// When it came home (ms): the card's identity, and the key its line is asked for by.
    let at: Double
    let work: Bool
    /// The job's or the class's id.
    let kind: String
    let grade: String?
    let beans: Int
    let gain: Int
    let found: String?
    var line: String?
    /// A card from a trip (docs/design/25): where, and which stop (3 is the arrival). Missing on the outing cards.
    var dest: String? = nil
    var stop: Int? = nil
    /// An arrival's egg, hatched on the way: the resident it befriended.
    var egg: String? = nil

    var id: Double { at }
    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

enum Postcards {
    static let key = "postcards"
    private static let limit = 40

    static func all(_ raw: String) -> [Postcard] {
        (try? JSONDecoder().decode([Postcard].self, from: Data(raw.utf8))) ?? []
    }

    /// The key the server knows an outing by (`back.at`, whole milliseconds).
    static func lineKey(_ at: Double) -> String { String(Int(at.rounded())) }

    static func add(_ back: OutingBack) {
        var cards = all(UserDefaults.standard.string(forKey: key) ?? "")
        guard !cards.contains(where: { $0.at == back.at }) else { return }
        cards.insert(Postcard(at: back.at, work: back.work, kind: back.id, grade: back.grade, beans: back.beans, gain: back.gain, found: back.found, line: nil), at: 0)
        save(Array(cards.prefix(limit)))
    }

    /// A card from the road: `found` is the souvenir it came home with (the arrival only).
    static func add(trip dest: String, stop: Int, at: Double, beans: Int, souvenir: String?, egg: String? = nil) {
        var cards = all(UserDefaults.standard.string(forKey: key) ?? "")
        guard !cards.contains(where: { $0.at == at }) else { return }
        cards.insert(Postcard(at: at, work: false, kind: dest, grade: nil, beans: beans, gain: 0, found: souvenir, line: nil, dest: dest, stop: stop, egg: egg), at: 0)
        save(Array(cards.prefix(limit)))
    }

    static func setLine(_ line: String, at: Double) {
        var cards = all(UserDefaults.standard.string(forKey: key) ?? "")
        guard let i = cards.firstIndex(where: { $0.at == at }) else { return }
        cards[i].line = line
        save(cards)
    }

    private static func save(_ cards: [Postcard]) {
        guard let data = try? JSONEncoder().encode(cards), let raw = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(raw, forKey: key)
    }
}

extension AppModel {
    /// Asks for the card's line, and puts it on the card.
    func writePostcard(_ at: Double) async {
        guard let text = await line("postcard", key: Postcards.lineKey(at)) else { return }
        Postcards.setLine(text, at: at)
    }
}

/// The picture on a card: the job's own art (or the class's symbol) on the paper well, the grade or beans, what it found.
private struct PostcardPicture: View {
    let card: Postcard
    var scale: CGFloat = 1

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.45))
            if let dest = card.dest {
                Image(systemName: Trips.symbol(dest)).font(.system(size: 30 * scale)).foregroundStyle(Paper.soft)
            } else if card.work, let ui = UIImage(named: Board.jobArt(card.kind)) {
                Image(uiImage: ui).interpolation(.none).resizable().scaledToFit().frame(width: 44 * scale, height: 44 * scale)
            } else {
                Image(systemName: Board.courseSymbol(card.kind)).font(.system(size: 30 * scale)).foregroundStyle(Paper.soft)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let found = card.found, let ui = UIImage(named: "world-i-\(found)") {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 22 * scale, height: 22 * scale).padding(6 * scale)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let seal = JournalArt.seal {
                Image(uiImage: seal).interpolation(.none).resizable().frame(width: 22 * scale, height: 22 * scale)
                    .rotationEffect(.degrees(10)).padding(5 * scale)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The keepsakes page's row of postcards, newest first; one opens to read.
struct PostcardShelf: View {
    @Bindable var model: AppModel
    @AppStorage(Postcards.key) private var raw = ""
    @State private var open: Postcard?

    var body: some View {
        let cards = Postcards.all(raw)
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "明信片")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(cards.prefix(12)) { card in
                            Button {
                                JournalSound.lift()
                                open = card
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    PostcardPicture(card: card).frame(width: 112, height: 72)
                                    Text(card.date, format: .dateTime.month().day())
                                        .font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Paper.soft)
                                }
                                .paperCard(padding: 10)
                                .fixedSize()
                            }
                            .buttonStyle(PressScale())
                            .accessibilityLabel(Text(card.date, format: .dateTime.month().day()))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()
            }
            .task(id: cards.first?.at) {
                // A line that didn't arrive (offline, or the model had a bad moment) is asked for again, for the newest few.
                for card in cards.prefix(3) where card.line == nil { await model.writePostcard(card.at) }
            }
            .sheet(item: $open) { card in
                let c = Postcards.all(raw).first { $0.at == card.at } ?? card
                // An arrival's card: the place it reached is open now, and the card says so with a way there.
                let land = c.stop == Trips.stops ? c.dest.flatMap { d in model.view?.world?.lands?.first { $0.id == d && $0.open }?.id } : nil
                let egg = c.egg.map { e in (id: e, name: model.view?.world?.lands?.flatMap(\.residents).first { $0.species == e }?.name ?? "") }
                PostcardSheet(card: c, land: land, egg: egg) { id in
                    open = nil
                    Task { try? await Task.sleep(for: .milliseconds(450)); model.landShown = LandVisit(id: id) }
                }
            }
        }
    }
}

/// A card, read: the picture, the date, and what it says.
struct PostcardSheet: View {
    let card: Postcard
    /// The place an arrival's card was sent from, when it can be sailed to.
    var land: String? = nil
    /// The egg it brought home, hatched: species and name.
    var egg: (id: String, name: String)? = nil
    var go: (String) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PostcardPicture(card: card, scale: 1.8).frame(height: 150)
            HStack(spacing: 8) {
                Text(card.date, format: .dateTime.month().day()).font(PixelFont.font(16))
                Spacer(minLength: 8)
                if let stop = card.stop {
                    if card.beans > 0 {
                        BeanIcon(size: 16)
                        Text(verbatim: "+\(card.beans)").font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                    Image(systemName: "flag.fill").font(.caption)
                    Text(verbatim: "\(stop)/\(Trips.stops)").font(.subheadline.monospacedDigit().weight(.semibold))
                } else if card.work {
                    BeanIcon(size: 16)
                    Text(verbatim: "+\(card.beans)").font(.subheadline.monospacedDigit().weight(.semibold))
                } else {
                    Text(verbatim: card.grade ?? "").font(PixelFont.font(16))
                    Image(systemName: Board.courseSymbol(card.kind))
                    Text(verbatim: "+\(card.gain)").font(.subheadline.monospacedDigit().weight(.semibold))
                }
            }
            if let line = card.line, !line.isEmpty {
                Text(line)
                    .font(.system(.body, design: .serif))
                    .lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            if let egg {
                HStack(spacing: 12) {
                    PetFigure(look: .wild(id: egg.id, caught: true), size: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("新伙伴").font(.caption.weight(.semibold)).foregroundStyle(Paper.soft)
                        Text(verbatim: egg.name).font(.headline)
                    }
                    Spacer(minLength: 0)
                }
                .paperCard(padding: 10)
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            if let land {
                HStack {
                    Spacer()
                    Button("去逛逛") {
                        JournalSound.world("swoosh")
                        go(land)
                    }
                    .mainButtonSmall()
                }
            }
        }
        .padding(24)
        .animation(Motion.base, value: card.line)
        .presentationDetents([.medium])
        .islandPanel()
    }
}
