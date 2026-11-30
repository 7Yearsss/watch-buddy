import SwiftUI
#if canImport(Vortex)
import Vortex
#endif
#if canImport(Inferno)
import Inferno
#endif

// Third-party effects behind small wrappers, so screens say what they want ("confetti", "fireworks", "shimmer")
// and the library can be swapped later. Vortex (MIT, twostraws/Vortex) runs on phone and watch; Inferno (MIT,
// twostraws/Inferno) is phone only and falls back to nothing elsewhere. All of it is skipped with Reduce Motion.

/// Confetti that fires once on appear and again whenever `trigger` changes.
struct ConfettiBurst: View {
    var trigger: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if canImport(Vortex)
        if !reduceMotion {
            VortexViewReader { proxy in
                VortexView(.confetti.makeUniqueCopy()) {
                    Rectangle().fill(.white).frame(width: 12, height: 12).tag("square")
                    Circle().fill(.white).frame(width: 12).tag("circle")
                }
                .onAppear { proxy.burst() }
                .onChange(of: trigger) { proxy.burst() }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        #else
        Particles(style: .confetti(), trigger: trigger)
        #endif
    }
}

/// Fireworks behind a big reveal (evolution).
struct Fireworks: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if canImport(Vortex)
        if !reduceMotion {
            VortexView(.fireworks.makeUniqueCopy()) {
                Circle().fill(.white).frame(width: 64).blur(radius: 8).blendMode(.plusLighter).tag("circle")
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        #else
        Particles(style: .sparkles(), trigger: 1)
        #endif
    }
}

/// Fireflies drifting up: night scenes.
struct Fireflies: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if canImport(Vortex)
        if !reduceMotion {
            VortexView(.fireflies.makeUniqueCopy()) {
                Circle().fill(.white).frame(width: 24).blur(radius: 3).blendMode(.plusLighter).tag("circle")
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        #endif
    }
}

/// A ring of sparkles flying outwards: something is ready (evolution ready, a rare find).
struct MagicRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if canImport(Vortex)
        if !reduceMotion {
            VortexView(.magic.makeUniqueCopy()) {
                Image(systemName: "sparkle").font(.system(size: 18)).foregroundStyle(.white).blendMode(.plusLighter).tag("sparkle")
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        #endif
    }
}

extension View {
    /// A band of light sweeping across: shiny and rare pets, a freshly evolved form (Inferno's shimmer shader).
    @ViewBuilder
    func shimmer(_ active: Bool = true, period: Double = 2.2) -> some View {
        #if canImport(Inferno)
        if active {
            modifier(ShimmerFX(period: period))
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if canImport(Inferno)
private struct ShimmerFX: ViewModifier {
    let period: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            TimelineView(.animation) { context in
                let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                content.visualEffect { [time, period] view, proxy in
                    view.colorEffect(
                        InfernoShaderLibrary.shimmer(
                            .float2(proxy.size), .float(time), .float(period), .float(0.16), .float(1.3)
                        )
                    )
                }
            }
        }
    }
}
#endif
