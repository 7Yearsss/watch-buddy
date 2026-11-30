import PulselingKit
import SwiftUI

/// Stand-in for the pet's sprite until the art is done (docs/design/09): a soft blob in its type's colour that breathes
/// and blinks, sized by stage. Still when Reduce Motion is on.
struct PetFigure: View {
    enum Look: Equatable {
        case egg(String)
        case pet(type: String, accent: String?, stage: String, shiny: Bool)
        case silhouette
    }

    let look: Look
    var size: CGFloat = 120
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch look {
            case .egg(let type): egg(Palette.type(type))
            case .pet(let type, let accent, let stage, let shiny): creature(type: type, accent: accent, stage: stage, shiny: shiny)
            case .silhouette: Ellipse().fill(Palette.faint.opacity(0.5)).frame(width: size * 0.7, height: size * 0.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func egg(_ color: Color) -> some View {
        Ellipse()
            .fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .center) {
                Image(systemName: "sparkle").font(.system(size: size * 0.16)).foregroundStyle(.white.opacity(0.8))
                    .offset(x: size * 0.12, y: -size * 0.12)
            }
            .frame(width: size * 0.62, height: size * 0.78)
            .modifier(Breathe(amount: 0.02, period: 2.4, enabled: !reduceMotion))
    }

    private func creature(type: String, accent: String?, stage: String, shiny: Bool) -> some View {
        let scale: CGFloat = stage == "baby" ? 0.62 : stage == "juvenile" ? 0.78 : 0.92
        let body = Palette.type(type)
        let trim = accent.map(Palette.type) ?? body
        return ZStack {
            if stage != "baby" {
                HStack(spacing: size * scale * 0.36) {
                    ear(trim, flip: false)
                    ear(trim, flip: true)
                }
                .offset(y: -size * scale * 0.38)
            }
            RoundedRectangle(cornerRadius: size * scale * 0.42, style: .continuous)
                .fill(LinearGradient(colors: [body.opacity(0.75), body], startPoint: .top, endPoint: .bottom))
                .frame(width: size * scale, height: size * scale * 0.86)
                .overlay(alignment: .bottom) {
                    Ellipse().fill(.white.opacity(0.25)).frame(width: size * scale * 0.5, height: size * scale * 0.3).offset(y: -size * scale * 0.08)
                }
            Eyes(size: size * scale, blink: !reduceMotion)
                .offset(y: -size * scale * 0.06)
            if shiny {
                Image(systemName: "sparkles").font(.system(size: size * 0.18)).foregroundStyle(.yellow)
                    .offset(x: size * scale * 0.48, y: -size * scale * 0.42)
            }
        }
        .modifier(Breathe(amount: 0.03, period: 3, enabled: !reduceMotion))
    }

    private func ear(_ color: Color, flip: Bool) -> some View {
        Capsule().fill(color)
            .frame(width: size * 0.13, height: size * 0.26)
            .rotationEffect(.degrees(flip ? 18 : -18))
    }
}

/// Slow vertical breathing: scale only, anchored at the feet.
private struct Breathe: ViewModifier {
    let amount: CGFloat
    let period: Double
    let enabled: Bool
    @State private var inhale = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: 1, y: inhale ? 1 + amount : 1, anchor: .bottom)
            .onAppear {
                guard enabled else { return }
                withAnimation(.easeInOut(duration: period / 2).repeatForever(autoreverses: true)) { inhale = true }
            }
    }
}

/// Two eyes that blink every few seconds.
private struct Eyes: View {
    let size: CGFloat
    let blink: Bool

    var body: some View {
        HStack(spacing: size * 0.22) {
            eye
            eye
        }
        .keyframeAnimator(initialValue: 1.0, repeating: blink) { content, open in
            content.scaleEffect(x: 1, y: open)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(1.0, duration: 3.2)
                CubicKeyframe(0.1, duration: 0.08)
                CubicKeyframe(1.0, duration: 0.12)
            }
        }
    }

    private var eye: some View {
        Capsule().fill(Color(white: 0.12)).frame(width: size * 0.09, height: size * 0.14)
    }
}

extension PetFigure.Look {
    init(_ d: PetDisplay) {
        self = .pet(type: d.starter.rawValue, accent: d.adultVariant == "pure" ? nil : d.adultVariant, stage: d.stage.rawValue, shiny: d.shiny)
    }
}
