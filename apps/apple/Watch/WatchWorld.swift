import PulselingKit
import SwiftUI

/// The watch's main screen (docs/design/14): a window onto the same island as the phone, the pet in the middle and
/// today's steps at the bottom. The flowers open along the path as you walk, the fire lights at the goal, the light
/// follows the clock. Tap the ground and it walks there, tap it and it hops, tap the basket and it has a snack.
/// What's put down and the garden show, but are tended on the phone. Always On: the picture stops and dims.
struct WatchWorldPage: View {
    let model: WatchModel
    var openFriends: () -> Void = {}

    @State private var engine: WorldEngine?
    @State private var hopped = 0
    /// The first look at the world sets the pet's place (out or home); after that it walks off or back.
    @State private var primed = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var state: CompanionDay? {
        model.view.map { CompanionDay(view: $0, row: model.today) }
    }

    private var steps: Double? { state?.steps.map(Double.init) ?? (model.demo ? model.stepsSoFar : nil) }
    private var bloom: Double {
        guard let steps else { return 0 }
        let target = Double(state?.goal ?? 7000)
        return min(1, steps / max(1, target))
    }
    private var waved: Bool { model.view?.waves.isEmpty == false && model.friends?.friends.isEmpty == false }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: scenePhase != .active || dimmed)) { context in
                if let engine, let img = render(engine, context.date, geo.size) {
                    Image(decorative: img, scale: 1)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: CGFloat(img.width) * WorldEngine.scale / engine.density, height: CGFloat(img.height) * WorldEngine.scale / engine.density)
                        .offset(x: -engine.shift.width, y: -engine.shift.height)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                        .clipped()
                } else {
                    Color(cgColor: WorldMap.Theme(season: WorldEngine.season(.now)).grass)
                }
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { v in
                engine?.tap(at: v.location)
                hopped += 1
            })
        }
        .ignoresSafeArea()
        .overlay { if dimmed { Color.black.opacity(0.45).ignoresSafeArea().allowsHitTesting(false) } }
        .overlay(alignment: .bottom) {
            if !dimmed, let state, state.view.world != nil || model.demo {
                Button { model.page = 9 } label: {
                    HStack(spacing: 4) {
                        Image(systemName: state.symbol)
                        Text(state.pond?.plan == nil ? steps.map { Int($0).formatted() } ?? state.title : state.title)
                            .monospacedDigit().lineLimit(2).minimumScaleFactor(0.78)
                    }
                    .font(.footnote.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 9).frame(minHeight: 34)
                    .background(.black.opacity(0.62), in: Capsule())
                }
                .buttonStyle(.plain).padding(.leading, 44).padding(.trailing, 6)
            } else if let steps {
                Text(Int(steps), format: .number).font(.headline.monospacedDigit()).foregroundStyle(.white)
            }
        }
        // its level, small, in the bottom corner (docs/design/51 W1)
        .overlay(alignment: .bottomLeading) {
            if let lv = model.view?.display.level {
                Text(verbatim: "Lv \(lv.value)")
                    .font(.system(.caption2, design: .rounded).weight(.heavy).monospacedDigit())
                    .contentTransition(.numericText(value: Double(lv.value)))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.black.opacity(0.35), in: Capsule())
                    .padding(.leading, 18).padding(.bottom, 6)
                    .opacity(dimmed ? 0.6 : 1)
                    .animation(.smooth(duration: 0.4), value: lv.value)
                    .accessibilityLabel(Text(verbatim: "Lv \(lv.value)"))
            }
        }
        .overlay(alignment: .topLeading) {
            if waved, !dimmed {
                Button(action: openFriends) {
                    Image(systemName: "hand.wave.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.orange)
                        .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 1.5)))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
                .transition(.scale.combined(with: .opacity))
            }
        }
        // walking drops (docs/design/53): the bag of what it picked up on the way
        .overlay(alignment: .topTrailing) {
            if model.dropsReady > 0, !dimmed, model.picked.isEmpty {
                WalkBag(count: model.dropsReady, busy: model.foraging) { Task { await model.forage() } }
                    .padding(.trailing, 4)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay {
            if !model.picked.isEmpty {
                WalkReveal(finds: model.picked) { withAnimation(.smooth(duration: 0.25)) { model.picked = [] } }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let o = model.view?.world?.outing, !dimmed {
                OutingTimer(kind: o.kind.rawValue, id: o.id, start: o.start, end: o.end)
                    .padding(.top, 2)
                    .transition(.scale(scale: 0.8, anchor: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 2) {
                if model.sitting, !dimmed {
                    Image(systemName: "figure.stand")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.green)
                        .symbolEffect(.bounce, options: .repeating)
                        .transition(.scale.combined(with: .opacity))
                }
                StatusGlyph(offline: model.offline, stale: model.stale, since: model.glance.updatedAt)
            }
            .padding(.trailing, 8)
            .padding(.bottom, 4)
        }
        .animation(.smooth(duration: 0.4), value: dimmed)
        .animation(.smooth(duration: 0.35), value: model.sitting)
        .animation(.smooth(duration: 0.3), value: model.dropsReady > 0)
        .animation(.smooth(duration: 0.35), value: model.view?.world?.outing != nil)
        .sensoryFeedback(.impact(weight: .light), trigger: hopped)
        .onAppear(perform: setUp)
        .onChange(of: model.view) { _, _ in apply() }
        .onChange(of: model.today) { _, _ in apply() }
        .onChange(of: steps) { _, _ in apply() }
        .onChange(of: model.view?.aura) { _, _ in apply() }
        .onChange(of: model.view?.snacks) { _, n in engine?.snacks = n ?? 0 }
        .onChange(of: model.view?.feedsLeft) { _, n in engine?.feedsLeft = n ?? 0 }
        .onChange(of: model.petLook) { _, l in engine?.pet.sheet = WorldEngine.sheetBase(l) }
        .onChange(of: reduceMotion) { _, on in engine?.reduceMotion = on }
        .onChange(of: scenePhase) { _, p in if p != .active { engine?.pause() } }
        .onDisappear { engine?.pause() }
        // steps keep up while it's looked at, so the bag fills as you walk
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await model.refreshSteps()
                try? await Task.sleep(for: .seconds(30))
            }
        }
        .navigationTitle(model.glance.petName.map { Text(verbatim: $0) } ?? Text("第 \(model.glance.dayNumber) 天"))
        .containerBackground(Color(cgColor: WorldMap.Theme(season: WorldEngine.season(.now)).grass).gradient, for: .tabView)
    }

    private func setUp() {
        if engine == nil {
            let e = WorldEngine(petSheet: WorldEngine.sheetBase(model.petLook))
            // Two bitmap pixels a world pixel, as on the phone: the adult forms' sheets are drawn at that size.
            e.density = 2
            e.lookOnly = true
            e.onSnack = { Task { await model.feedSnack() } }
            engine = e
        }
        engine?.reduceMotion = reduceMotion
        engine?.snacks = model.view?.snacks ?? 0
        engine?.feedsLeft = model.view?.feedsLeft ?? 0
        apply()
    }

    /// Today's flowers and fire, and the world's things as the server keeps them.
    private func apply() {
        guard let engine else { return }
        engine.pondLanding = model.view?.world?.pond?.dock
        engine.companion = state
        engine.bloom = bloom
        engine.goalMet = bloom >= 1
        // yesterday's motes round the pet, as on the phone (docs/design/49 §C1, 51 W1)
        if engine.body.aura != model.view?.aura ?? nil {
            var b = engine.body
            b.aura = model.view?.aura ?? nil
            engine.setBody(b)
        }
        guard let w = model.view?.world else { return }
        let out = w.outing != nil
        if !primed {
            primed = true
            engine.setAway(out)
        } else if out != engine.away && !engine.onTheWay {
            if out { engine.leave() } else { engine.comeBack() }
        }
        let today = steps ?? 0
        engine.growSteps = Double(w.growSteps)
        engine.setThings(
            digs: [],
            placed: w.placed.map { .init(id: $0.id, item: $0.item, x: $0.x, y: $0.y) },
            beds: w.plots.map { .init(crop: $0.crop, at: $0.at, seed: $0.seed ?? false) }
        )
        engine.walked = w.walked + today
        engine.setGrowth(w.grown + WorldEngine.growth(today), stageSteps: w.stageSteps, seen: nil)
    }

    private func render(_ engine: WorldEngine, _ date: Date, _ size: CGSize) -> CGImage? {
        engine.time = WorldEngine.timeOfDay(date)
        return engine.frame(at: date, size: size)
    }
}

/// While it's out: what it's doing and how long still, the same countdown as the notice board on the phone.
private struct OutingTimer: View {
    let kind: String
    let id: String
    let start: Double
    let end: Double

    private var symbol: String {
        if kind == "work" {
            switch id {
            case "courier": "envelope.fill"
            case "shop": "bag.fill"
            case "porter": "shippingbox.fill"
            default: "map.fill"
            }
        } else {
            switch id {
            case "hp": "heart.fill"
            case "recovery": "leaf.fill"
            case "attack": "flame.fill"
            case "speed": "hare.fill"
            default: "shield.fill"
            }
        }
    }

    var body: some View {
        let from = Date(timeIntervalSince1970: start / 1000), to = Date(timeIntervalSince1970: max(start + 1000, end) / 1000)
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption.weight(.bold))
            Text(timerInterval: from...to, countsDown: true)
                .font(.system(.caption, design: .rounded).weight(.bold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(.black.opacity(0.4), in: .capsule)
        .accessibilityElement(children: .combine)
    }
}
