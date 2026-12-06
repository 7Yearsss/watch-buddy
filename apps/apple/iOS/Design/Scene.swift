import SwiftUI
import UIKit

/// The sky behind the pet: a mesh gradient whose middle points drift slowly, coloured by the time of day and tinted
/// toward the pet's type. Still when Reduce Motion is on.
struct SkyMesh: View {
    let type: String
    var hour = Calendar.current.component(.hour, from: .now)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [Float(0.5 + 0.08 * sin(t / 5)), Float(0.45 + 0.06 * cos(t / 7))], [1, 0.5],
                    [0, 1], [Float(0.5 + 0.05 * cos(t / 6)), 1], [1, 1],
                ],
                colors: colors
            )
        }
    }

    private var colors: [Color] {
        let tint = Palette.type(type)
        let night = hour < 6 || hour >= 20 || scheme == .dark
        let dusk = hour >= 17 && hour < 20
        if night {
            let top = Color(red: 0.07, green: 0.09, blue: 0.22)
            let mid = Color(red: 0.16, green: 0.18, blue: 0.40)
            return [top, top, Color(red: 0.12, green: 0.12, blue: 0.30), mid, tint.mix(with: mid, by: 0.6), mid, tint.opacity(0.55), mid, tint.opacity(0.45)]
        }
        if dusk {
            let top = Color(red: 0.36, green: 0.42, blue: 0.75)
            let warm = Color(red: 1.0, green: 0.68, blue: 0.55)
            return [top, top, Color(red: 0.55, green: 0.5, blue: 0.8), warm, tint.mix(with: warm, by: 0.5), warm, Color(red: 1, green: 0.85, blue: 0.7), warm, tint.opacity(0.5)]
        }
        let top = Color(red: 0.55, green: 0.78, blue: 1.0)
        let mid = Color(red: 0.80, green: 0.91, blue: 1.0)
        return [top, top, Color(red: 0.65, green: 0.84, blue: 1.0), mid, tint.mix(with: mid, by: 0.7), mid, Color(red: 0.93, green: 0.97, blue: 0.94), mid, tint.mix(with: .white, by: 0.6)]
    }
}

/// A few stars that twinkle at night.
struct Stars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 10, paused: reduceMotion)) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSinceReferenceDate
                for i in 0..<28 {
                    let x = (sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
                    let y = (sin(Double(i) * 78.233) * 12345.678).truncatingRemainder(dividingBy: 1)
                    let p = CGPoint(x: abs(x) * size.width, y: abs(y) * size.height * 0.55)
                    let a = reduceMotion ? 0.6 : 0.35 + 0.35 * (1 + sin(t * 1.3 + Double(i))) / 2
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: 2, height: 2)), with: .color(.white.opacity(a)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The soft hill the pet stands on; it's the page colour, so the content below seems to grow out of the scene.
struct Hill: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.maxY))
        p.addLine(to: CGPoint(x: 0, y: rect.minY + rect.height * 0.55))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.55), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.25))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Section heading on a page: big, rounded, no card chrome. In the journal it's lettered in the pixel font, in ink.
struct SectionHeader: View {
    let title: LocalizedStringKey
    var trailing: String?
    @Environment(\.inJournal) private var inJournal

    var body: some View {
        if inJournal {
            // Lettered in the pixel font with a dotted rule running out to the margin, like a heading in a notebook.
            HStack(alignment: .center, spacing: 10) {
                Text(title).font(PixelFont.font(16)).foregroundStyle(Paper.ink).accessibilityAddTraits(.isHeader)
                DottedRule()
                if let trailing { Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(Paper.soft) }
            }
            .padding(.horizontal, 4)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.title3.weight(.bold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Palette.muted) }
            }
            .padding(.horizontal, 4)
        }
    }
}

extension View {
    /// A quiet surface for grouped content: no border, a little lift, and it eases in as it scrolls into view. In
    /// the journal it's the kit's paper panel instead (the same card as the today and battle pages).
    func surface(padding: CGFloat = 16) -> some View {
        modifier(Surface(padding: padding))
    }
}

private struct Surface: ViewModifier {
    let padding: CGFloat
    @Environment(\.inJournal) private var inJournal

    func body(content: Content) -> some View {
        Group {
            if inJournal {
                content.paperCard(padding: padding)
            } else {
                content.padding(padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.card, in: .rect(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.04), radius: 12, y: 4)
            }
        }
        .scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.6)
                .scaleEffect(phase.isIdentity ? 1 : 0.97)
        }
    }
}

/// Fusion Pixel (OFL, iOS/Fonts): the journal's lettering, the same pixels as the world. Sizes are whole multiples of
/// its 12 px grid in device pixels (16 and 24 pt on a 3x screen) so the strokes stay sharp. Falls back to the
/// rounded system font if it didn't load.
@MainActor
enum PixelFont {
    static let name: String? = UIFont.familyNames
        .first { $0.localizedCaseInsensitiveContains("fusion") }
        .flatMap { UIFont.fontNames(forFamilyName: $0).first }

    static func font(_ size: CGFloat) -> Font {
        name.map { Font.custom($0, size: size, relativeTo: size >= 24 ? .title : .headline) } ?? .system(size: size, weight: .black, design: .rounded)
    }
}

/// A small ring for progress inside glass chips.
struct MiniRing: View {
    let value: Double
    var color: Color = Palette.good
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: 3)
            Circle().trim(from: 0, to: max(0.02, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}
