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
        case "eel": "鳗鱼"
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(red: 0.55, green: 0.8, blue: 0.9).opacity(0.55))
                RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Color.white.opacity(0.7), lineWidth: 2)
                ForEach(Array(fish.enumerated()), id: \.element) { i, f in
                    let phase = Double(i) * 1.7
                    let x = reduceMotion ? 0 : sin(t * 0.5 + phase) * 26
                    let dir: CGFloat = reduceMotion || cos(t * 0.5 + phase) >= 0 ? -1 : 1
                    if let ui = Fish.image(f) {
                        Image(uiImage: ui).interpolation(.none).resizable().frame(width: 22, height: 22)
                            .scaleEffect(x: dir, y: 1)
                            .offset(x: x, y: Double(i % 4) * 9 - 13 + (reduceMotion ? 0 : sin(t * 1.3 + phase) * 1.5))
                    }
                }
            }
        }
        .frame(width: 86, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("鱼缸"))
        .accessibilityValue(Text(verbatim: "\(fish.count)/\(Fish.all.count)"))
    }
}
