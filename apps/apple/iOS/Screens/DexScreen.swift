import PulselingKit
import SwiftUI

/// 图鉴: every wild species. Unknown ones are a question mark, seen-but-not-caught ones a silhouette.
struct DexScreen: View {
    let view: PetView
    @State private var selected: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 12)]

    var body: some View {
        let captured = view.roster.filter(\.captured).count
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(captured)").font(.largeTitle.weight(.bold).monospacedDigit())
                    Text("/ \(view.roster.count) 已收服").foregroundStyle(Palette.muted)
                }
                ProgressBar(value: Double(captured) / Double(max(1, view.roster.count)), color: Palette.good)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(view.roster, id: \.id) { sp in
                        Button { selected = sp.id } label: {
                            VStack(spacing: 6) {
                                if sp.seen {
                                    PetFigure(look: sp.captured ? .pet(type: sp.element, accent: nil, stage: "juvenile", shiny: sp.shiny) : .silhouette, size: 64)
                                } else {
                                    Image(systemName: "questionmark").font(.title2).foregroundStyle(Palette.faint).frame(width: 64, height: 64)
                                }
                                Text(sp.captured ? (sp.name ?? "") : sp.seen ? String(localized: "剪影") : "？？？")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(sp.captured ? Palette.ink : Palette.muted)
                                    .lineLimit(1)
                                Text(String(repeating: "★", count: sp.rarityStars)).font(.caption2).foregroundStyle(.yellow)
                            }
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                            .background(Palette.card, in: .rect(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressScale())
                        .disabled(!sp.seen)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("图鉴")
        .sheet(item: $selected) { id in
            if let sp = view.roster.first(where: { $0.id == id }) {
                VStack(spacing: 12) {
                    PetFigure(look: sp.captured ? .pet(type: sp.element, accent: nil, stage: "juvenile", shiny: sp.shiny) : .silhouette, size: 120)
                    Text(sp.name ?? "").font(.title2.weight(.semibold))
                    Pill(text: sp.typeName, color: Palette.type(sp.element))
                    (sp.captured ? Text("已收服") : Text("见过，还没收服。多做和它同属性的事，它会更常出现。"))
                        .multilineTextAlignment(.center).foregroundStyle(Palette.muted)
                }
                .padding(24)
                .presentationDetents([.height(300)])
            }
        }
    }
}

/// Press feedback for tappable tiles: a quick shrink that springs back.
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.pop, value: configuration.isPressed)
    }
}
