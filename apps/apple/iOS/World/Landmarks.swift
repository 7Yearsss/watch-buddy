import PulselingKit
import SwiftUI

/// Landmarks in the shop (docs/design/39 §3): built with beans, lit by the body. Each card: its look, price, and what
/// lights it. Building one first shows the pet's note for the data it will ask for, then asks once.
struct LandmarkShop: View {
    @Bindable var model: AppModel
    let landmarks: [Item]
    let beans: Int
    struct Item: Hashable { let id: String; let price: Int; let built: Bool; let lit: Bool }

    @State private var asking: Item?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("地标").font(PixelFont.font(16))
            ForEach(landmarks, id: \.id) { l in
                Button { if !l.built { asking = l } } label: { card(l) }
                    .buttonStyle(PressScale())
                    .disabled(l.built)
            }
        }
        .sheet(item: $asking) { l in
            note(l)
                .presentationDetents([.height(300)])
                .presentationBackground(Paper.card)
        }
    }

    private func card(_ l: Item) -> some View {
        HStack(spacing: 12) {
            LandmarkGlyph(id: l.id, lit: l.lit || !l.built).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.name(l.id)).font(.subheadline.weight(.bold))
                HStack(spacing: 4) {
                    Image(systemName: Self.icon(l.id)).font(.caption2.weight(.bold))
                    Text(Self.need(l.id)).font(.caption.weight(.semibold).monospacedDigit())
                }
                .foregroundStyle(Paper.soft)
            }
            Spacer()
            if l.built {
                Text(l.lit ? "亮着" : "已建").font(.caption.weight(.bold)).foregroundStyle(l.lit ? Paper.good : Paper.soft)
            } else {
                HStack(spacing: 3) {
                    BeanIcon(size: 13)
                    Text(verbatim: "\(l.price)").font(.subheadline.weight(.heavy).monospacedDigit())
                }
                .opacity(beans >= l.price ? 1 : 0.4)
            }
        }
        .foregroundStyle(Paper.ink)
        .paperCard(padding: 10)
        .accessibilityElement(children: .combine)
    }

    /// The pet's note before building: what it's for, in one line, and the build button.
    private func note(_ l: Item) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                PetFigure(look: model.view.map { PetFigure.Look($0.display) } ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false), size: 64, action: .talk)
                LandmarkGlyph(id: l.id, lit: true).frame(width: 56, height: 56)
            }
            Text(Self.line(l.id)).font(.headline).multilineTextAlignment(.center).foregroundStyle(Paper.ink)
            HStack(spacing: 4) {
                Image(systemName: Self.icon(l.id))
                Text(Self.need(l.id)).monospacedDigit()
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Paper.soft)
            Button {
                let id = l.id
                asking = nil
                Task { await model.build(id) }
            } label: {
                HStack(spacing: 6) {
                    Text("建")
                    BeanIcon(size: 14)
                    Text(verbatim: "\(l.price)").monospacedDigit()
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Capsule().fill(Paper.ink))
                .foregroundStyle(Paper.card)
            }
            .buttonStyle(PressScale())
            .disabled(beans < l.price)
            .opacity(beans < l.price ? 0.4 : 1)
        }
        .padding(22)
    }

    static func name(_ id: String) -> LocalizedStringKey {
        switch id {
        case "sunflower": "向日葵田"
        case "lantern": "石灯笼"
        default: "风向标"
        }
    }
    static func icon(_ id: String) -> String {
        switch id {
        case "sunflower": "sun.max.fill"
        case "lantern": "brain.head.profile"
        default: "heart.text.square.fill"
        }
    }
    static func need(_ id: String) -> LocalizedStringKey {
        switch id {
        case "sunflower": "日光 30 分"
        case "lantern": "正念 3 分 · 心情"
        default: "心率恢复"
        }
    }
    static func line(_ id: String) -> LocalizedStringKey {
        switch id {
        case "sunflower": "晒够太阳，花就跟着转"
        case "lantern": "静下来几分钟，灯就会亮"
        default: "练完心跳落得快，它就转得快"
        }
    }
}

extension LandmarkShop.Item: Identifiable {}

/// A landmark drawn small in SwiftUI for the shop (the island draws its own in pixels).
struct LandmarkGlyph: View {
    let id: String
    let lit: Bool

    var body: some View {
        Canvas { ctx, size in
            let u = size.width / 16
            func px(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ c: Color) {
                ctx.fill(Path(CGRect(x: x * u, y: y * u, width: w * u, height: h * u)), with: .color(c))
            }
            switch id {
            case "sunflower":
                px(7, 8, 2, 8, Color(red: 0.3, green: 0.6, blue: 0.25))
                px(9, 11, 3, 2, Color(red: 0.35, green: 0.68, blue: 0.3))
                let petal = lit ? Color(red: 0.98, green: 0.78, blue: 0.15) : Color(red: 0.75, green: 0.62, blue: 0.3)
                px(5, 1, 6, 2, petal); px(4, 3, 8, 4, petal); px(5, 7, 6, 1, petal)
                px(6, 3, 4, 4, Color(red: 0.45, green: 0.28, blue: 0.12))
            case "lantern":
                let stone = Color(red: 0.62, green: 0.6, blue: 0.56)
                px(4, 2, 8, 2, stone); px(6, 1, 4, 1, stone)
                px(5, 4, 6, 5, stone)
                px(6, 5, 4, 3, lit ? Color(red: 1, green: 0.82, blue: 0.35) : Color(red: 0.3, green: 0.28, blue: 0.26))
                px(7, 9, 2, 4, stone); px(4, 13, 8, 2, stone)
            default:
                let iron = Color(red: 0.3, green: 0.28, blue: 0.3)
                px(7, 4, 2, 12, iron)
                px(3, 3, 10, 1, iron); px(11, 2, 2, 3, Color(red: 0.85, green: 0.3, blue: 0.25)); px(2, 2, 2, 3, iron)
                px(6, 6, 4, 1, iron)
                if lit { px(9, 7, 4, 3, Color(red: 0.95, green: 0.45, blue: 0.3)) }
            }
        }
        .accessibilityHidden(true)
    }
}
