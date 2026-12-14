import SwiftUI

/// The controls that float over the island and everything opened on it: the name and steps bar along the top, the
/// book in the bottom-left corner, the pocket in the bottom-right. Anything drawn underneath them (the room, a
/// visit) keeps its own buttons out of these bands instead of guessing a padding, so two buttons never land on the
/// same spot again (docs/design/07, 不重叠).
enum Chrome {
    /// The top bar: 4 pt down from the safe area, 40 pt tall, and a gap.
    static let top: CGFloat = 4 + 40 + 8
    /// The book (60 pt, 12 pt up from the safe area) and a gap.
    static let bottom: CGFloat = 12 + 60 + 8
}

/// Every floating control reports where it is; in debug builds two that overlap are outlined in red and logged,
/// so an overlap shows up the first time the screen is opened, not in someone's hands.
struct ChromeFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a floating control for the overlap check (`shown` false: faded out, so it doesn't count).
    func chrome(_ id: String, shown: Bool = true) -> some View {
        background {
            GeometryReader { g in
                Color.clear.preference(key: ChromeFrames.self, value: shown ? [id: g.frame(in: .global)] : [:])
            }
        }
    }

    /// At the root of a screen with floating controls: outlines (debug builds only) any that overlap.
    func chromeOverlapCheck() -> some View {
        modifier(ChromeOverlapCheck())
    }
}

private struct ChromeOverlapCheck: ViewModifier {
    @State private var clashes: [CGRect] = []

    func body(content: Content) -> some View {
        #if DEBUG
        content
            .onPreferenceChange(ChromeFrames.self) { frames in
                let live = frames.filter { $0.value.width > 1 && $0.value.height > 1 }.sorted { $0.key < $1.key }
                var hits: [CGRect] = []
                for (i, a) in live.enumerated() {
                    for b in live.dropFirst(i + 1) where a.value.insetBy(dx: 1, dy: 1).intersects(b.value.insetBy(dx: 1, dy: 1)) {
                        hits.append(a.value.intersection(b.value))
                        print("⚠️ Chrome overlap: \(a.key) and \(b.key)")
                    }
                }
                clashes = hits
            }
            .overlay {
                GeometryReader { g in
                    let origin = g.frame(in: .global).origin
                    ForEach(Array(clashes.enumerated()), id: \.offset) { _, r in
                        Rectangle().strokeBorder(.red, lineWidth: 2)
                            .frame(width: r.width, height: r.height)
                            .position(x: r.midX - origin.x, y: r.midY - origin.y)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        #else
        content
        #endif
    }
}
