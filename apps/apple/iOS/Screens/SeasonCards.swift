import PulselingKit
import SwiftUI

/// The year's book (docs/design/39 §6.2): the year and six numbers, each with its name, and the same as a picture
/// (the pet over the numbers) to share. Only in December and January.
struct YearCard: View {
    let year: String
    let activeDays: Int
    let steps: Int
    let goalWeeks: Int
    let caught: Int
    let litDays: Int
    let bestMonth: Int
    let look: PetFigure.Look

    @Environment(\.displayScale) private var displayScale
    @State private var picture: Image?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PixelHead(icon: "Calendar", title: Text(verbatim: year))
            grid
            if let picture {
                ShareLink(item: picture, preview: SharePreview(Text(verbatim: year), image: picture)) {
                    Label("分享", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(LeatherButtonStyle())
                .transition(.opacity)
            }
        }
        .surface()
        .task(id: "\(year)-\(activeDays)") {
            let r = ImageRenderer(content: poster.environment(\.colorScheme, .light))
            r.scale = displayScale
            if let ui = r.uiImage { withAnimation(Motion.base) { picture = Image(uiImage: ui) } }
        }
    }

    private var month: String {
        guard (1...12).contains(bestMonth) else { return "—" }
        return Calendar.current.shortMonthSymbols[bestMonth - 1]
    }

    private var cells: [(String, LocalizedStringKey)] {
        [
            ("\(activeDays)", "活跃天"),
            (steps.formatted(.number.notation(.compactName)), "步数"),
            ("\(goalWeeks)", "达标周"),
            ("\(caught)", "新伙伴"),
            ("\(litDays)", "地标亮"),
            (month, "最勤的月"),
        ]
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 12) {
            ForEach(cells.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Text(verbatim: cells[i].0).font(PixelFont.font(22).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                    Text(cells[i].1).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The shared picture: the year, the pet, the numbers, on paper.
    private var poster: some View {
        VStack(spacing: 14) {
            Text(verbatim: year).font(PixelFont.font(44).monospacedDigit())
            PetFigure(look: look, size: 110, action: .happy)
            grid.frame(width: 300)
            Text(verbatim: "Pulseling").font(.caption2).foregroundStyle(.secondary)
        }
        .foregroundStyle(Paper.ink)
        .padding(30)
        .background(Paper.card)
    }
}

/// This winter's snowman (§6.1): the snowballs so far and its three stages, the reached ones lit.
struct SnowRow: View {
    let balls: Int
    let stage: Int
    let next: Int?

    private static let stages: [(String, Int)] = [("⛄", 7), ("🧣", 21), ("⛄⛄", 45)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "Snow", title: Text("雪人"), right: String(localized: "雪球 \(balls)"))
            HStack(spacing: 8) {
                ForEach(Self.stages.indices, id: \.self) { i in
                    VStack(spacing: 2) {
                        Text(verbatim: Self.stages[i].0).font(.title3)
                        Text(verbatim: "\(Self.stages[i].1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .opacity(stage > i ? 1 : 0.35)
                    .grayscale(stage > i ? 0 : 1)
                }
            }
            .animation(Motion.base, value: stage)
            if let next { Text("还要 \(next)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary) }
        }
        .surface()
    }
}

/// The lighthouse everyone lights together (§6.3): this week's lights against the target, and this player's.
struct BeaconRow: View {
    let lights: Int
    let target: Int
    let lit: Bool
    let mine: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "OrbLight", title: Text("灯塔"), right: "\(lights)/\(target)")
            PixelBar(value: min(1, Double(lights) / Double(max(1, target))), color: lit ? Paper.fire : Paper.good)
            HStack {
                Text("我").foregroundStyle(.secondary)
                Text(verbatim: "\(mine)").monospacedDigit()
                Spacer()
                if lit { Text("亮了").foregroundStyle(Paper.fire).transition(.opacity) }
            }
            .font(.footnote)
            .animation(Motion.base, value: lit)
        }
        .surface()
    }
}
