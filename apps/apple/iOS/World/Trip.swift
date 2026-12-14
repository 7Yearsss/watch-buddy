import PulselingKit
import SwiftUI

/// Trips (docs/design/25): pick a place and the steps you walk are its road; it writes home from each third of the way.
enum Trips {
    static let stops = 3

    static func name(_ id: String) -> LocalizedStringKey {
        switch id {
        case "meadow": "花草地"
        case "forest": "森林"
        case "seaside": "海边"
        default: "雪山"
        }
    }

    /// The place's name as plain text (for notifications).
    static func title(_ id: String) -> String {
        switch id {
        case "meadow": String(localized: "花草地")
        case "forest": String(localized: "森林")
        case "seaside": String(localized: "海边")
        default: String(localized: "雪山")
        }
    }

    /// The place's pixel icon.
    static func pixel(_ id: String) -> String {
        switch id {
        case "meadow": "OrbPlant"
        case "forest": "BookPlant"
        case "seaside": "OrbWater"
        default: "Snow"
        }
    }

    static func symbol(_ id: String) -> String {
        switch id {
        case "meadow": "leaf.fill"
        case "forest": "tree.fill"
        case "seaside": "water.waves"
        default: "mountain.2.fill"
        }
    }
}

extension AppModel {
    /// The trip it is on and the road so far: the server's settled days plus today's live steps, less what was walked
    /// before it left (the server counts the same way).
    var trip: (dest: String, goal: Double, road: Double, got: Int)? {
        guard let t = view?.world?.trip else { return nil }
        return (t.dest, Double(t.goal), max(0, Double(t.walked) + (stepsSoFar ?? 0) - Double(t.stepsAt)), t.got)
    }

    /// How many stops the road has reached (0…3).
    var tripStopsReached: Int {
        guard let t = trip else { return 0 }
        return min(Trips.stops, Int(t.road / max(1, t.goal) * Double(Trips.stops)))
    }
}

/// The board's places: where it can go, how far, what it brings back.
struct TripPicker: View {
    @Bindable var model: AppModel
    let places: [(id: String, goal: Int, souvenir: String, beans: Int)]
    let dismiss: () -> Void
    @State private var dest = "meadow"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "旅行")
            VStack(spacing: 8) {
                ForEach(places, id: \.id) { p in
                    let chosen = dest == p.id
                    Button { dest = p.id } label: {
                        HStack(spacing: 12) {
                            Image(systemName: Trips.symbol(p.id)).font(.title3).frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Paper.well.opacity(0.45)))
                            Text(Trips.name(p.id)).font(PixelFont.font(16))
                            Spacer(minLength: 8)
                            HStack(spacing: 3) {
                                Image(systemName: "figure.walk").font(.caption2)
                                Text(verbatim: "\(p.goal / 1000)k").font(.caption.weight(.heavy).monospacedDigit())
                            }
                            .foregroundStyle(Paper.soft)
                            if let ui = UIImage(named: "world-i-\(p.souvenir)") {
                                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 20, height: 20)
                            }
                            HStack(spacing: 3) {
                                BeanIcon(size: 12)
                                Text(verbatim: "\(p.beans)").font(.caption.weight(.heavy).monospacedDigit())
                            }
                            .foregroundStyle(Paper.soft)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Paper.well.opacity(chosen ? 0.7 : 0.3)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(chosen ? Paper.soft.opacity(0.6) : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(PressScale())
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : Motion.pop, value: dest)
            .sensoryFeedback(.selection, trigger: dest)
            HStack {
                Spacer()
                Button("出发") {
                    Task { if await model.travel(.travel(dest: dest, todaySteps: model.stepsSoFar ?? 0)) { dismiss() } }
                }
                .mainButtonSmall()
                .disabled(model.busy != nil)
            }
        }
    }
}

/// On the road: how far it is, the three stops along the way, and calling it home.
struct TripCard: View {
    @Bindable var model: AppModel
    @State private var confirm = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let t = model.trip {
            let share = min(1, t.road / max(1, t.goal))
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: Trips.symbol(t.dest)).font(.title2).frame(width: 52, height: 52)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.well.opacity(0.45)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Trips.name(t.dest)).font(PixelFont.font(16))
                            HStack(spacing: 4) {
                                Image(systemName: "figure.walk").font(.caption).foregroundStyle(Paper.soft)
                                Text(verbatim: "\(Int(t.road)) / \(Int(t.goal))")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .contentTransition(.numericText())
                            }
                        }
                    }
                    RoadBar(share: share, got: t.got)
                }
                .paperCard()
                .animation(reduceMotion ? nil : Motion.slow, value: share)
                Group {
                    if confirm {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("寄回来的明信片会留着。")
                                .font(.subheadline).foregroundStyle(Paper.soft)
                            HStack(spacing: 10) {
                                Spacer()
                                Button("算了") { confirm = false }.otherButtonSmall()
                                Button("叫回来") {
                                    confirm = false
                                    Task { await model.travel(.home) }
                                }
                                .mainButtonSmall()
                                .disabled(model.busy != nil)
                            }
                        }
                        .paperCard()
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)), removal: .opacity))
                    } else {
                        HStack {
                            Spacer()
                            Button("叫回来") { confirm = true }.otherButtonSmall().disabled(model.busy != nil)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : Motion.base, value: confirm)
            }
        }
    }
}

/// A road with a stop at each third: a dot for each (filled once it has written home), a flag at the end.
private struct RoadBar: View {
    let share: Double
    let got: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Paper.well.opacity(0.45)).frame(height: 8)
                Capsule().fill(Paper.good).frame(width: max(8, w * share), height: 8)
                ForEach(1...Trips.stops, id: \.self) { i in
                    let x = w * Double(i) / Double(Trips.stops)
                    let reached = share >= Double(i) / Double(Trips.stops) - 0.0001
                    Group {
                        if i == Trips.stops {
                            Image(systemName: "flag.fill").font(.caption).foregroundStyle(reached ? Paper.good : Paper.soft)
                        } else {
                            Circle().fill(reached ? Paper.good : Paper.well).overlay(Circle().strokeBorder(Paper.soft.opacity(0.5), lineWidth: 1.5)).frame(width: 14, height: 14)
                        }
                    }
                    .position(x: min(x, w - 7), y: 4)
                    .offset(y: i == Trips.stops ? -8 : 0)
                }
            }
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text("\(got) / \(Trips.stops)"))
    }
}

/// The road's side of the journal: a card it sent is kept on the phone (and its words asked for), and a stop the road
/// has reached is collected without anyone pressing anything. A modifier of its own so the journal's body stays small.
struct TripMail: ViewModifier {
    @Bindable var model: AppModel
    let view: PetView
    @AppStorage("trip.mailSeen") private var mailSeen = 0.0

    func body(content: Content) -> some View {
        content
            .onChange(of: view.world?.mail?.at, initial: true) { _, at in
                guard let at, at > mailSeen, let m = view.world?.mail else { return }
                mailSeen = at
                Postcards.add(trip: m.dest, stop: m.stop, at: m.at, beans: m.beans, souvenir: m.souvenir, egg: m.egg)
                Task { await model.writePostcard(m.at) }
            }
            .onChange(of: model.tripStopsReached) { _, _ in Task { await model.collectMail() } }
    }
}
