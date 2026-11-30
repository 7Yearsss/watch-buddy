import Pow
import PulselingKit
import SwiftUI

/// 图鉴: every wild species. Unknown ones are a question mark, seen-but-not-caught ones a shadow. Tapping one zooms
/// its page out of the tile.
struct DexScreen: View {
    let view: PetView
    @Namespace private var zoom
    @State private var filled = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12)]

    var body: some View {
        let captured = view.roster.filter(\.captured).count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(filled ? captured : 0)").font(.system(size: 44, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(filled ? captured : 0)))
                        .changeEffect(.rise(origin: .top) { Image(systemName: "sparkle").foregroundStyle(Palette.good) }, value: filled)
                    Text("/ \(view.roster.count) 已收服").font(.headline).foregroundStyle(Palette.muted)
                }
                ProgressBar(value: filled ? Double(captured) / Double(max(1, view.roster.count)) : 0, color: Palette.good, height: 10)
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(view.roster, id: \.id) { sp in
                        NavigationLink {
                            DexDetail(id: sp.id, name: sp.name, element: sp.element, typeName: sp.typeName, stars: sp.rarityStars, seen: sp.seen, caught: sp.captured)
                                .navigationTransition(.zoom(sourceID: sp.id, in: zoom))
                        } label: {
                            tile(sp.id, name: sp.name, element: sp.element, stars: sp.rarityStars, seen: sp.seen, caught: sp.captured)
                        }
                        .buttonStyle(PressScale())
                        .disabled(!sp.seen)
                        .matchedTransitionSource(id: sp.id, in: zoom)
                    }
                }
            }
            .padding(16)
        }
        .background(Palette.bg)
        .navigationTitle("图鉴")
        .onAppear { withAnimation(.smooth(duration: 0.9).delay(0.1)) { filled = true } }
    }

    private func tile(_ id: String, name: String?, element: String, stars: Int, seen: Bool, caught: Bool) -> some View {
        VStack(spacing: 6) {
            if seen {
                PetFigure(look: .wild(id: id, caught: caught), size: 68)
                    .shimmer(caught && stars >= 3)
            } else {
                Image(systemName: "questionmark").font(.title2.weight(.semibold)).foregroundStyle(Palette.faint).frame(width: 68, height: 68)
            }
            Text(caught ? (name ?? "") : seen ? String(localized: "剪影") : "？？？")
                .font(.caption.weight(.semibold))
                .foregroundStyle(caught ? Palette.ink : Palette.muted)
                .lineLimit(1)
            Text(String(repeating: "★", count: stars)).font(.caption2).foregroundStyle(.yellow)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(caught ? Palette.type(element).opacity(0.13) : Palette.card, in: .rect(cornerRadius: 20, style: .continuous))
        .scrollTransition(.interactive, axis: .vertical) { content, phase in
            content.opacity(phase.isIdentity ? 1 : 0.5).scaleEffect(phase.isIdentity ? 1 : 0.92)
        }
    }
}

/// One species: big on its type's sky, what it is and how to meet it.
struct DexDetail: View {
    let id: String
    let name: String?
    let element: String
    let typeName: String
    let stars: Int
    let seen: Bool
    let caught: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ZStack(alignment: .bottom) {
                    SkyMesh(type: element, hour: 12)
                    Hill().fill(Palette.bg).frame(height: 70)
                    PetFigure(look: .wild(id: id, caught: caught), size: 190).padding(.bottom, 30)
                }
                .frame(height: 360)
                Text(caught ? (name ?? "") : "？？？").font(.largeTitle.weight(.bold))
                HStack(spacing: 8) {
                    Pill(text: typeName, color: Palette.type(element))
                    Text(String(repeating: "★", count: stars)).foregroundStyle(.yellow)
                }
                if caught {
                    Image(systemName: "checkmark.seal.fill").font(.title).foregroundStyle(Palette.good)
                        .symbolEffect(.bounce, options: .nonRepeating, value: caught)
                        .accessibilityLabel(Text("已收服"))
                }
            }
            .padding(.bottom, 32)
        }
        .background(Palette.bg)
        .ignoresSafeArea(.container, edges: .top)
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
