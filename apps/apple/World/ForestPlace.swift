import SwiftUI

/// Use the same pixel fields and aspect ratio as the trial, including on the wrist.
struct ForestPlace: View {
    let place: Int

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(red: 0.06, green: 0.19, blue: 0.25)
                if let sheet = WorldArt.sheet("battle-field-\(1 + place % 3)") {
                    Image(decorative: sheet, scale: 1)
                        .interpolation(.none).resizable().scaledToFill()
                        .frame(width: g.size.width, height: g.size.height)
                        .clipped()
                }
                LinearGradient(colors: [.black.opacity(0.65), .black.opacity(0.2), .black.opacity(0.08), .black.opacity(0.72)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct KeepsakeSprite: View {
    let activity: String
    let phase: Int
    let reduced: Bool

    private var item: String {
        switch activity {
        case "play": return "world-i-star"
        case "nest": return "world-i-blanket"
        default: return "world-i-berry"
        }
    }

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            let moving = phase > 0 && !reduced
            let turn = phase == 1 ? 0.64 : 0.47
            let tx = moving ? turn : 0.84
            let ty = moving ? (phase == 1 ? 0.25 : 0.65) : 0.65
            ZStack {
                if activity == "sing" && phase > 0 {
                    Image(systemName: "music.note.list").font(.headline).foregroundStyle(.yellow)
                        .position(x: g.size.width * 0.68, y: h * 0.24)
                }
                PondArt(name: item)
                    .frame(width: h * 0.27)
                    .rotationEffect(.degrees(moving && activity == "play" ? -135 : 0))
                    .position(x: g.size.width * CGFloat(tx), y: h * CGFloat(ty))
            }
            .animation(reduced ? nil : .easeInOut(duration: 0.31), value: phase)
        }
        .accessibilityHidden(true)
    }
}
