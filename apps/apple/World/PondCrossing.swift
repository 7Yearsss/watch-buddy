import SwiftUI
import PulselingKit

struct PondArt: View {
    let name: String
    var body: some View {
        if let sheet = WorldArt.sheet(name) {
            Image(decorative: sheet, scale: 1)
                .interpolation(.none).resizable().scaledToFit()
        }
    }
}

/// Rows run from the near shore to the far shore. Lanes 0 and 2 have landings.
struct Crossing: Equatable {
    var lane = 1
    var row = 0
    var grounded = false
    var swung = false
    var trimmed = false
    var destination: String? {
        guard row == 4, lane != 1 else { return nil }
        return lane == 0 ? "reeds" : "inlet"
    }

    func drift(_ pond: PondState) -> Int {
        if row == 0 && pond.leaf == "wide" { return 0 }
        return [1, -1, 1, 0, 0][row]
    }

    func next(_ stroke: Int, pond: PondState) -> Crossing {
        var result = self
        result.grounded = false
        let swing = abs(stroke) == 2
        var laneAfter = swing ? (stroke < 0 ? 0 : 2) : lane + stroke + drift(pond)
        if pond.rope == "stern" { laneAfter = min(2, max(0, laneAfter)) }
        var advance = 1
        if !trimmed && stroke == 0 && pond.leaf == "curl" {
            advance = 2
            result.trimmed = true
        }
        let rowAfter = min(4, row + advance)
        let shallow = rowAfter == 2 && laneAfter == 1
        if !(0...2).contains(laneAfter) || shallow || (rowAfter == 4 && laneAfter == 1) {
            result = self
            result.grounded = true
            return result
        }
        result.swung = swung || swing
        result.row = rowAfter
        result.lane = laneAfter
        return result
    }

    /// Find a route on the same board when the player hands the paddle to the pet.
    func route(to end: String, pond: PondState) -> [Int]? {
        if row == 4 { return destination == end ? [] : nil }
        for stroke in [0, -1, 1] {
            let step = next(stroke, pond: pond)
            if !step.grounded, let rest = step.route(to: end, pond: pond) { return [stroke] + rest }
        }
        return nil
    }
}

struct PondScene: View {
    let pond: PondState
    let look: PetFigure.Look
    let personality: String
    let course: Crossing
    let sailing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme

    private var passenger: Bool {
        sailing && pond.rope != nil && pond.outings >= 3 && pond.deliveries.isMultiple(of: 2)
    }

    private var cargo: Bool {
        sailing && pond.dock != nil && !pond.deliveries.isMultiple(of: 2)
    }

    private var action: PetFigure.Action {
        if course.grounded { return .hit }
        if course.destination != nil { return .happy }
        if sailing { return course.row == 0 ? .idle : .attack }
        if pond.dock != nil { return .happy }
        if pond.leaf != nil { return .talk }
        switch personality {
        case "genki": return .happy
        case "chill": return .sleepy
        case "chuuni": return .attack
        case "tsundere": return .bored
        default: return .idle
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let unit = min(w, h)
            let x = w * (0.22 + 0.28 * CGFloat(course.lane))
            let y = h * (0.81 - 0.134 * CGFloat(course.row))
            ZStack {
                Canvas { context, size in
                    let dx = size.width / 96, dy = size.height / 72
                    func block(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: Color) {
                        let rect = CGRect(x: CGFloat(x)*dx, y: CGFloat(y)*dy, width: CGFloat(width)*dx, height: CGFloat(height)*dy)
                        context.fill(Path(rect), with: .color(color))
                    }
                    let dark = scheme == .dark
                    block(0, 0, 96, 72, dark ? Color(red: 0.07, green: 0.32, blue: 0.4) : Color(red: 0.29, green: 0.74, blue: 0.79))
                    for i in 0..<44 {
                        block((i * 43) % 95, 9 + (i * 31) % 54, 2 + i % 4, 1, .white.opacity(i % 3 == 0 ? 0.45 : 0.2))
                    }
                    for i in 0..<24 {
                        let edge = [7,8,8,7,6,6,5,5,6,7,8,8][i % 12]
                        for shore in [0, 72-edge] {
                            block(i*4, shore, 4, edge, Color(red: 0.49, green: 0.31, blue: 0.21))
                            block(i*4, shore == 0 ? 0 : shore+2, 4, edge-2, dark ? Color(red: 0.16, green: 0.38, blue: 0.27) : Color(red: 0.58, green: 0.76, blue: 0.28))
                            block(i*4, shore == 0 ? edge-3 : shore+2, 4, 1, .yellow.opacity(0.38))
                        }
                    }
                    for lane in 0...2 {
                        for row in 0...4 {
                            let px = [21,48,75][lane], py = 58 - row*10
                            if lane == 1 && (row == 2 || row == 4) {
                                block(px-5, py-1, 10, 3, .brown)
                                block(px-3, py-3, 6, 3, .gray)
                                block(px-2, py-3, 3, 1, .white)
                            } else if sailing {
                                block(px-1, py, 2, 1, .white.opacity(0.7))
                            }
                        }
                    }
                    if let dock = pond.dock {
                        let start = dock == "reeds" ? 16 : 70
                        for i in 0..<5 {
                            block(start, 5+i*2, 11, 2, .brown)
                            block(start, 5+i*2, 11, 1, .orange)
                        }
                    }
                }
                PondArt(name: "world-lily")
                    .frame(width: unit * 0.16).position(x: w*0.09, y: h*0.37)
                PondArt(name: "world-lily")
                    .frame(width: unit * 0.11).position(x: w*0.91, y: h*0.69)
                if !passenger {
                    PetFigure(look: .wild(id: "leafcat", caught: true), size: unit * 0.21, action: pond.rope == "branch" ? .happy : .idle)
                        .position(x: w*0.22, y: h*0.12)
                }
                if !cargo {
                    PondArt(name: pond.rope == "stern" ? "world-i-star" : "world-i-crate")
                        .frame(width: unit * 0.14)
                        .position(x: w*0.78, y: h*0.12)
                }
                ZStack {
                    if pond.leaf != nil {
                        PondArt(name: "world-boat")
                            .frame(width: unit * (pond.leaf == "wide" ? 0.36 : 0.31))
                            .offset(y: unit*0.042)
                    }
                    PetFigure(look: look, size: unit * 0.26, action: action)
                        .offset(x: passenger || cargo ? -unit*0.066 : 0, y: -unit*0.042)
                    if passenger {
                        PetFigure(look: .wild(id: "leafcat", caught: true), size: unit * 0.19, action: course.destination == nil ? .idle : .happy)
                            .offset(x: unit*0.073, y: -unit*0.035)
                    } else if cargo {
                        PondArt(name: "world-i-crate").frame(width: unit*0.11)
                            .offset(x: unit*0.076, y: -unit*0.02)
                    }
                    if pond.rope == "stern" {
                        Image(systemName: "flag.fill").foregroundStyle(.orange)
                            .offset(x: unit*0.13, y: -unit*0.085)
                    }
                }
                .rotationEffect(.degrees(course.grounded && !reduced ? -14 : 0))
                .position(x: x, y: y)
                .animation(reduced ? nil : .spring(duration: 0.35, bounce: 0.16), value: course)
            }
        }
        #if os(watchOS)
        .aspectRatio(2.05, contentMode: .fit)
        #else
        .aspectRatio(1.38, contentMode: .fit)
        #endif
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(passenger ? "载着小家伙，中间有浅滩" : cargo ? "载着包裹，中间有浅滩" : "左岸是居民，右岸有宝箱，中间有浅滩"))
        .accessibilityValue(Text("第 \(course.row + 1) 排，第 \(course.lane + 1) 道"))
    }
}
