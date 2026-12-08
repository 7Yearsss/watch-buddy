import PulselingKit
import SwiftUI

/// Where a trip has been (docs/design/35, boards ㊲–㊸): a place to sail to and walk around in. Tap the ground to walk,
/// a resident to say hello (a heart a day; three and it's a friend), the day's keepsake to pick it up.
struct PlaceScene: View {
    @Bindable var model: AppModel
    let land: String
    let close: () -> Void

    @State private var pos = CGPoint.zero
    @State private var face: CGFloat = 1
    @State private var walking = false
    @State private var walk: Task<Void, Never>?
    /// Who's talking, and what's said (a name and hearts).
    @State private var talking: String?
    @State private var talkTask: Task<Void, Never>?
    /// Just met: shown as "new in the dex" for a moment.
    @State private var met: String?
    @State private var heartPing = 0
    @State private var picked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var plan: PlaceMap? { PlaceMap.load(land) }
    private var info: LandInfo? {
        guard let l = model.view?.world?.lands?.first(where: { $0.id == land }) else { return nil }
        return LandInfo(item: l.item, gathered: l.gathered,
                        residents: l.residents.map { .init(species: $0.species, name: $0.name, hearts: $0.hearts, greeted: $0.greeted) })
    }

    private struct LandInfo {
        struct Resident { let species: String, name: String?, hearts: Int, greeted: Bool }
        let item: String, gathered: Bool, residents: [Resident]
    }

    var body: some View {
        GeometryReader { geo in
            if let plan {
                let k = geo.size.width / Double(plan.width)
                ScrollView(.vertical, showsIndicators: false) {
                    map(plan, k)
                        .frame(width: geo.size.width, height: Double(plan.height) * k)
                }
                .defaultScrollAnchor(.bottom)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .ignoresSafeArea()
        .background(Color.black)
        .overlay(alignment: .top) { bar }
        .environment(\.colorScheme, .light)
        .onAppear { if let plan, pos == .zero { pos = plan.start } }
        .onDisappear { walk?.cancel(); talkTask?.cancel() }
        .sensoryFeedback(.success, trigger: heartPing)
    }

    // MARK: The map

    private func map(_ plan: PlaceMap, _ k: Double) -> some View {
        ZStack(alignment: .topLeading) {
            if let ui = UIImage(named: "place-\(land)") {
                Image(uiImage: ui).interpolation(.none).resizable()
                    .frame(width: Double(plan.width) * k, height: Double(plan.height) * k)
                    .onTapGesture(coordinateSpace: .local) { p in go(to: CGPoint(x: p.x / k, y: p.y / k), plan) }
                    .accessibilityHidden(true)
            }
            if let info, !info.gathered && !picked {
                keepsake(info.item, at: plan.gather, k, plan)
            }
            ForEach(plan.residentIDs, id: \.self) { sp in
                if let at = plan.residents[sp] { resident(sp, at: at, k, plan) }
            }
            pet(k)
        }
    }

    private func pet(_ k: Double) -> some View {
        let look = model.view.map { PetFigure.Look($0.display) } ?? .egg("grass")
        let cell = RoomArt.cell(look)
        return ZStack {
            Ellipse().fill(Color.black.opacity(0.16)).frame(width: 22 * k, height: 6 * k)
                .position(x: pos.x * k, y: pos.y * k)
            PetFigure(look: look, size: cell * k, action: walking ? .happy : .idle)
                .scaleEffect(x: face, y: 1)
                .position(x: pos.x * k, y: (pos.y - RoomArt.foot(look) + cell / 2) * k)
        }
        .allowsHitTesting(false)
        .zIndex(Double(pos.y))
    }

    private func resident(_ sp: String, at: CGPoint, _ k: Double, _ plan: PlaceMap) -> some View {
        let name = "wild-\(sp)"
        let cell = Double(WorldArt.cell(name)) * WorldArt.scale(name)
        let foot = Double(WorldArt.footY(name)), top = Double(WorldArt.topY(name))
        let r = info?.residents.first { $0.species == sp }
        let flip: CGFloat = pos.x < at.x ? -1 : 1   // they turn to look at you
        return ZStack {
            Ellipse().fill(Color.black.opacity(0.16)).frame(width: 26 * k, height: 7 * k)
                .position(x: at.x * k, y: at.y * k)
                .allowsHitTesting(false)
            Button { meet(sp, at: at, plan) } label: {
                PetFigure(look: .wild(id: sp, caught: true), size: cell * k)
                    .scaleEffect(x: flip, y: 1)
                    .animation(reduceMotion ? nil : Motion.base, value: flip)
            }
            .buttonStyle(PressScale())
            .position(x: at.x * k, y: (at.y - foot + cell / 2) * k)
            .accessibilityLabel(Text(verbatim: r?.name ?? "？"))
            if talking == sp {
                bubble(r?.name, hearts: r?.hearts ?? 0, line: ResidentLines.say(sp, hearts: r?.hearts ?? 0, pet: petName, steps: model.stepsSoFar))
                    .position(x: min(max(at.x * k, 92), Double(plan.width) * k - 92), y: (at.y - foot + top - 14) * k)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.5, anchor: .bottom).combined(with: .opacity))
            }
        }
        .zIndex(Double(at.y))
        .animation(reduceMotion ? nil : Motion.pop, value: talking)
    }

    private var petName: String { model.view?.petName ?? model.view?.display.stageName ?? "" }

    /// What it says, then its name (once met) and its hearts out of three.
    private func bubble(_ name: String?, hearts: Int, line: String?) -> some View {
        VStack(spacing: 4) {
            if let line {
                Text(verbatim: line).font(.callout).multilineTextAlignment(.center)
                    .frame(width: 150).fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
            Text(verbatim: name ?? "？").font(PixelFont.font(14))
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    PixelGlyph(kind: .heart, color: i < hearts ? Paper.fire : Paper.well, size: 12)
                }
            }
            .animation(reduceMotion ? nil : Motion.pop, value: hearts)
        }
        .foregroundStyle(Paper.ink)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .pixelBox(fill: Paper.card, notch: 3)
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [name ?? "？", line].compactMap { $0 }.joined(separator: "，")))
        .accessibilityValue(Text("\(hearts) / 3"))
    }

    private func keepsake(_ item: String, at: CGPoint, _ k: Double, _ plan: PlaceMap) -> some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let bob = reduceMotion ? 0 : (sin(ctx.date.timeIntervalSinceReferenceDate * 3) * 1.5).rounded()
            Button { pick(item, at: at, plan) } label: {
                Group {
                    if let ui = UIImage(named: "world-i-\(item)") {
                        Image(uiImage: ui).interpolation(.none).resizable()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 16 * k, height: 16 * k)
                .padding(6 * k)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .position(x: at.x * k, y: (at.y - 9 + bob) * k)
        }
        .zIndex(Double(at.y))
        .transition(reduceMotion ? .opacity : .scale(scale: 1.6).combined(with: .opacity))
        .accessibilityLabel(Text("纪念品"))
    }

    // MARK: The bar

    private var bar: some View {
        let residents = info?.residents ?? []
        let known = residents.filter { $0.name != nil }.count
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button("回家") { close() }.otherButtonSmall()
                Spacer(minLength: 6)
                Text(Trips.name(land)).font(PixelFont.font(18))
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Text("居民").font(.caption.weight(.semibold))
                    Text(verbatim: "\(known)/\(max(3, residents.count))").font(.caption.weight(.heavy).monospacedDigit())
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .pixelBox(fill: Paper.card, notch: 3)
            }
            .foregroundStyle(Paper.ink)
            if let met {
                HStack(spacing: 8) {
                    PetFigure(look: .wild(id: met, caught: true), size: 36)
                    Text("新！记进图鉴").font(PixelFont.font(14))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .pixelBox(fill: Paper.card, notch: 3)
                .foregroundStyle(Paper.ink)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .animation(reduceMotion ? nil : Motion.base, value: met)
        .animation(reduceMotion ? nil : Motion.base, value: known)
    }

    // MARK: Doing things

    /// Walks to a point (the nearest walkable one), then does `then`.
    private func go(to target: CGPoint, _ plan: PlaceMap, then: (@MainActor () -> Void)? = nil) {
        walk?.cancel()
        let route = plan.route(from: pos, to: target)
        guard !route.isEmpty else { walking = false; then?(); return }
        if reduceMotion {
            pos = route.last!
            walking = false
            then?()
            return
        }
        walk = Task { @MainActor in
            walking = true
            let speed = 64.0   // map pixels a second
            var last = Date.now
            for p in route {
                while !Task.isCancelled {
                    let now = Date.now, dt = min(0.05, now.timeIntervalSince(last))
                    last = now
                    let dx = p.x - pos.x, dy = p.y - pos.y, d = hypot(dx, dy)
                    if abs(dx) > 0.5 { face = dx < 0 ? -1 : 1 }
                    if d <= speed * dt { pos = p; break }
                    pos = CGPoint(x: pos.x + dx / d * speed * dt, y: pos.y + dy / d * speed * dt)
                    try? await Task.sleep(for: .milliseconds(16))
                }
                if Task.isCancelled { return }
            }
            walking = false
            then?()
        }
    }

    private func meet(_ sp: String, at: CGPoint, _ plan: PlaceMap) {
        let side: CGFloat = pos.x < at.x ? -18 : 18
        go(to: CGPoint(x: at.x + side, y: at.y + 2), plan) {
            face = pos.x < at.x ? 1 : -1
            let r = info?.residents.first { $0.species == sp }
            talk(sp)
            _ = Babble.speak(r?.name ?? sp, seed: "wild-\(sp)", volume: 0.4)
            guard let r, !r.greeted else { return }
            let first = r.name == nil
            Task {
                guard await model.land(.greet(land: land, species: sp)) else { return }
                heartPing += 1
                JournalSound.world("boop", volume: 0.35)
                talk(sp)
                if first { met = sp; try? await Task.sleep(for: .seconds(2.4)); if met == sp { met = nil } }
            }
        }
    }

    private func talk(_ sp: String) {
        talking = sp
        talkTask?.cancel()
        talkTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.6))
            if !Task.isCancelled { talking = nil }
        }
    }

    private func pick(_ item: String, at: CGPoint, _ plan: PlaceMap) {
        go(to: at, plan) {
            Task {
                guard await model.land(.gather(land: land)) else { return }
                JournalSound.world("pop", volume: 0.4)
                withAnimation(reduceMotion ? nil : Motion.pop) { picked = true }
            }
        }
    }
}

/// Which place is open over the world (AppModel.landShown).
struct LandVisit: Identifiable, Hashable { let id: String }

/// The board's boat: the places a trip has reached, any time, free.
struct BoatRow: View {
    let lands: [String]
    let go: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "坐船去")
            HStack(spacing: 8) {
                ForEach(lands, id: \.self) { id in
                    Button { go(id) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: Trips.symbol(id)).font(.title3).frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.45)))
                            Text(Trips.name(id)).font(PixelFont.font(14)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Paper.well.opacity(0.3)))
                    }
                    .buttonStyle(PressScale())
                }
            }
        }
    }
}

/// A place's map (scripts/places/build_places.py writes places.json beside the pictures): where you start, where each
/// resident lives, where the keepsake lies, and which 16-pixel tiles can be walked on.
struct PlaceMap: Decodable {
    let width: Int, height: Int, tile: Int
    private let start_: [Double], gather_: [Double]
    private let residents_: [String: [Double]]
    let walk: [String]

    enum CodingKeys: String, CodingKey {
        case width, height, tile, walk
        case start_ = "start", gather_ = "gather", residents_ = "residents"
    }

    var start: CGPoint { CGPoint(x: start_[0], y: start_[1]) }
    var gather: CGPoint { CGPoint(x: gather_[0], y: gather_[1]) }
    var residents: [String: CGPoint] { residents_.mapValues { CGPoint(x: $0[0], y: $0[1]) } }
    /// Top to bottom, so the ones further back are drawn first.
    var residentIDs: [String] { residents_.keys.sorted { residents_[$0]![1] < residents_[$1]![1] } }

    @MainActor private static var all: [String: PlaceMap]?

    @MainActor static func load(_ land: String) -> PlaceMap? {
        if all == nil {
            all = Bundle.main.url(forResource: "places", withExtension: "json")
                .flatMap { try? Data(contentsOf: $0) }
                .flatMap { try? JSONDecoder().decode([String: PlaceMap].self, from: $0) } ?? [:]
        }
        return all?[land]
    }

    private var cols: Int { width / tile }
    private var rows: Int { height / tile }

    private func open(_ c: Int, _ r: Int) -> Bool {
        guard r >= 0, r < walk.count, c >= 0, c < cols else { return false }
        let row = walk[r]
        return row[row.index(row.startIndex, offsetBy: c)] == "."
    }

    private func cell(_ p: CGPoint) -> (Int, Int) {
        (min(cols - 1, max(0, Int(p.x) / tile)), min(rows - 1, max(0, Int(p.y - 0.01) / tile)))
    }

    /// The open tile nearest a point.
    private func nearestOpen(_ p: CGPoint) -> (Int, Int)? {
        let (c0, r0) = cell(p)
        if open(c0, r0) { return (c0, r0) }
        var best: (Int, Int)?, bestD = Double.infinity
        for r in 0..<rows { for c in 0..<cols where open(c, r) {
            let d = hypot(Double(c * tile + tile / 2) - p.x, Double(r * tile + tile / 2) - p.y)
            if d < bestD { bestD = d; best = (c, r) }
        } }
        return best
    }

    /// The points to walk through, tile by tile (eight ways, never cutting a blocked corner), ending at the target if
    /// it can be stood on, else at the nearest tile that can.
    func route(from: CGPoint, to: CGPoint) -> [CGPoint] {
        guard let goal = nearestOpen(to) else { return [] }
        let startCell = nearestOpen(from) ?? cell(from)
        let key = { (c: Int, r: Int) in r * cols + c }
        var prev = [Int: Int](), queue = [startCell], seen: Set<Int> = [key(startCell.0, startCell.1)], i = 0
        while i < queue.count {
            let (c, r) = queue[i]; i += 1
            if c == goal.0 && r == goal.1 { break }
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let n = (c + dc, r + dr)
                guard open(n.0, n.1), !seen.contains(key(n.0, n.1)) else { continue }
                if dc != 0 && dr != 0 && !(open(c + dc, r) && open(c, r + dr)) { continue }
                seen.insert(key(n.0, n.1)); prev[key(n.0, n.1)] = key(c, r); queue.append(n)
            }
        }
        guard seen.contains(key(goal.0, goal.1)) else { return [] }
        var cells = [goal], k = key(goal.0, goal.1)
        while let p = prev[k] { cells.append((p % cols, p / cols)); k = p }
        cells.reverse()
        var points = cells.dropFirst().dropLast().map { CGPoint(x: Double($0.0 * tile + tile / 2), y: Double($0.1 * tile + tile / 2 + 4)) }
        let (gc, gr) = cell(to)
        points.append(gc == goal.0 && gr == goal.1 ? to : CGPoint(x: Double(goal.0 * tile + tile / 2), y: Double(goal.1 * tile + tile / 2 + 4)))
        return points
    }
}
