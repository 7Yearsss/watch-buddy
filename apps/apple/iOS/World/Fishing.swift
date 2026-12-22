import PulselingKit
import SwiftUI

/// Night fishing (board ㊽): the line goes down at the pond while it sleeps; in the morning a rod waits in the top bar
/// and one tap brings it in. The first of each kind swims in the room's tank; the rest go to the pocket as fish.
enum Fish {
    static let all = ["minnow", "carp", "perch", "trout", "koi", "puffer", "eel", "moonfish"]

    static func name(_ id: String) -> LocalizedStringKey {
        switch id {
        case "minnow": "小鲦鱼"
        case "carp": "鲫鱼"
        case "perch": "鲈鱼"
        case "trout": "鳟鱼"
        case "koi": "锦鲤"
        case "puffer": "河豚"
        case "eel": "旗鱼"
        default: "月光鱼"
        }
    }

    static func image(_ id: String) -> UIImage? { UIImage(named: "world-f-\(id)") }
}

/// What came up: shown once it's reeled in.
struct FishCatch: Identifiable, Equatable {
    let fish: String
    let first: Bool
    var id: String { fish }
}

/// The rod in the top bar, while last night's line is still down. Bobs harder the better the night.
struct RodButton: View {
    let tier: Int
    let reel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: reel) {
            Image(systemName: "figure.fishing").font(.headline).frame(width: 40, height: 40)
                .symbolEffect(.bounce, options: reduceMotion ? .nonRepeating : .repeat(.periodic(delay: max(0.8, 2.4 - Double(tier) * 0.6))), value: tier)
        }
        .buttonStyle(.plain)
        .glassCircle()
        .transition(.scale(scale: 0.5).combined(with: .opacity))
        .accessibilityLabel(Text("收竿"))
        .nameTag("收竿", id: "rod")
    }
}

/// The catch, big, with its name and where it went.
struct FishCatchSheet: View {
    let catch_: FishCatch
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            if let ui = Fish.image(catch_.fish) {
                Image(uiImage: ui).interpolation(.none).resizable().frame(width: 112, height: 112)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.4)
                    .offset(y: shown || reduceMotion ? 0 : 40)
                    .rotationEffect(.degrees(shown || reduceMotion ? 0 : -25))
            }
            Text(Fish.name(catch_.fish)).font(PixelFont.font(20))
            HStack(spacing: 6) {
                if catch_.first {
                    Text("新！").font(.subheadline.weight(.bold)).foregroundStyle(Paper.fire)
                    Image(systemName: "fish.fill")
                    Text("鱼缸")
                } else {
                    Image(systemName: "bag.fill")
                    Text(verbatim: "+1")
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Paper.soft)
        }
        .foregroundStyle(Paper.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
        .presentationDetents([.height(300)])
        .islandPanel()
        .sensoryFeedback(.success, trigger: shown)
        .onAppear { withAnimation(Motion.pop) { shown = true } }
        .accessibilityElement(children: .combine)
    }
}

/// The room's tank: the fish caught so far, one of each, swimming slowly back and forth.
struct FishTank: View {
    let fish: [String]
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Array(fish.enumerated()), id: \.element) { i, f in
                    let phase = Double(i) * 1.7
                    let swim = reduceMotion ? sin(phase) : sin(t * 0.5 + phase)
                    let x = (swim * 10).rounded() * scale
                    let dir: CGFloat = reduceMotion || cos(t * 0.5 + phase) >= 0 ? -1 : 1
                    if let ui = Fish.image(f) {
                        Image(uiImage: ui).interpolation(.none).resizable()
                            .frame(width: 8 * scale, height: 8 * scale)
                            .scaleEffect(x: dir)
                            .offset(x: x, y: (Double(i % 3) * 2 - 4) * scale)
                    }
                }
            }
            .frame(width: 32 * scale, height: 18 * scale)
            .pixelBox(fill: Color(red: 0.49, green: 0.70, blue: 0.74), border: Color(red: 0.31, green: 0.26, blue: 0.19), notch: scale)
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: "\(fish.count)/\(Fish.all.count)")
                    .font(.system(size: 3.5 * scale, weight: .bold, design: .monospaced))
                    .foregroundStyle(Paper.card)
                    .padding(.horizontal, scale)
                    .background(Paper.ink)
                    .padding(scale)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("鱼缸"))
        .accessibilityValue(Text(verbatim: "\(fish.count)/\(Fish.all.count)"))
    }
}
