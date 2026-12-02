import PulselingKit
import SwiftUI

/// The share image (docs/design/07, 分享图): 9:16 like a story, the pet's colour as a gradient, the pixel pet blown
/// up in the middle, one big line to show off, the app name in the corner. No health numbers.
struct ShareCard: View {
    enum Kind { case pet, boss(BattleReplay), dex(caught: Int, of: Int) }

    let view: PetView
    let kind: Kind

    private var d: PetDisplay { view.display }
    private var tint: Color { Palette.type(d.types.last ?? d.starter.rawValue) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [tint.mix(with: .white, by: 0.25), tint, tint.mix(with: .black, by: 0.35)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 40) {
                Spacer()
                PetFigure(look: .init(d), size: 720, action: .happy)
                    .topper(view.topper, size: 720)
                    .shadow(color: .black.opacity(0.18), radius: 30, y: 24)
                VStack(spacing: 18) {
                    Text(headline).font(.system(size: 92, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                    if let sub = subline {
                        Text(sub).font(.system(size: 44, weight: .bold, design: .rounded)).opacity(0.85)
                    }
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                Spacer()
            }
            .padding(80)
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text(verbatim: "Pulseling").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(64)
        }
        .frame(width: 1080, height: 1920)
    }

    private var name: String { view.petName ?? d.stageName.localizedCapitalized }

    private var headline: String {
        switch kind {
        case .pet: name
        case .boss(let b): b.won ? String(localized: "打赢了 \(b.opponentName)！") : String(localized: "差一点！")
        case .dex(let caught, let of): "\(caught) / \(of)"
        }
    }

    private var subline: String? {
        switch kind {
        case .pet:
            [d.stageName.localizedCapitalized, d.variantName, String(localized: "第 \(view.dayNumber) 天")].compactMap { $0 }.joined(separator: " · ")
        case .boss(let b):
            b.log.filter { $0.side.rawValue == "pet" }.max { $0.damage < $1.damage }.map { "\($0.skillName) −\(Int($0.damage.rounded()))" }
        case .dex: name
        }
    }

    /// Renders the card to an image for the share sheet.
    @MainActor
    static func image(view: PetView, kind: Kind, festive: String? = nil) -> Image? {
        // The renderer has its own environment: the event's festive topper goes in by hand.
        let renderer = ImageRenderer(content: ShareCard(view: view, kind: kind).environment(\.festiveTopper, festive))
        renderer.scale = 1
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// A share button that renders its card when tapped (so it's always current).
struct ShareCardButton: View {
    let view: PetView
    let kind: ShareCard.Kind
    @State private var image: Image?
    @Environment(\.festiveTopper) private var festive

    var body: some View {
        Group {
            if let image {
                ShareLink(item: image, preview: SharePreview(Text(verbatim: "Pulseling"), image: image)) {
                    Image(systemName: "square.and.arrow.up").font(.body.weight(.bold)).frame(width: 40, height: 40)
                }
            } else {
                Image(systemName: "square.and.arrow.up").font(.body.weight(.bold)).frame(width: 40, height: 40).opacity(0.4)
            }
        }
        .task(id: "\(view.dayNumber)|\(view.topper ?? "")|\(festive ?? "")") { image = ShareCard.image(view: view, kind: kind, festive: festive) }
        .accessibilityLabel(Text("分享"))
    }
}
