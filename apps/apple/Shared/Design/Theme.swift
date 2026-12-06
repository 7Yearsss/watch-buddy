import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The prototype's palette (apps/web/src/style.css :root), light and dark. Content sits on solid surfaces; Liquid Glass
/// is only for the controls floating above it (docs/design/07 §0.2).
enum Palette {
    static let bg = Color(light: 0xF4F2EE, dark: 0x141312)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E1D1B)
    static let ink = Color(light: 0x1F1D1A, dark: 0xF1EEE8)
    static let muted = Color(light: 0x6F6A62, dark: 0xA29B90)
    static let faint = Color(light: 0xC4BDB0, dark: 0x5D584F)
    static let line = Color(light: 0xE2DDD4, dark: 0x34312D)
    static let chip = Color(light: 0xEFECE6, dark: 0x2A2825)
    static let highlight = Color(light: 0xFFFBEA, dark: 0x2B2614)
    static let highlightLine = Color(light: 0xF2C94C, dark: 0x8A6D1F)
    static let accent = Color(light: 0x3F7BE0, dark: 0x5F95F0)
    static let good = Color(light: 0x2F9E57, dark: 0x4CC47A)
    static let bad = Color(light: 0xD0545A, dark: 0xEF7A7F)

    /// One colour per element type, for the pet, pills and the dex.
    static func type(_ id: String) -> Color {
        switch id {
        case "grass": Color(light: 0x4FA65B, dark: 0x6CC478)
        case "water": Color(light: 0x3F86D9, dark: 0x67A6EE)
        case "fire": Color(light: 0xE0663A, dark: 0xF2875E)
        case "electric": Color(light: 0xD9A915, dark: 0xF0C53F)
        case "ground": Color(light: 0xA9804E, dark: 0xC79D6B)
        case "fighting": Color(light: 0xC2473F, dark: 0xE0675F)
        case "flying": Color(light: 0x6E9BD6, dark: 0x93B8EA)
        case "shadow": Color(light: 0x6B5BA8, dark: 0x9585D0)
        case "dragon": Color(light: 0x4C5FC4, dark: 0x7A8AE6)
        default: muted
        }
    }
}

extension Color {
    /// Follows light / dark on iPhone. The watch is always dark.
    init(light: UInt32, dark: UInt32) {
        #if os(iOS)
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
        #else
        self.init(red: Double((dark >> 16) & 0xFF) / 255, green: Double((dark >> 8) & 0xFF) / 255, blue: Double(dark & 0xFF) / 255)
        #endif
    }
}

/// The prototype's motion tokens (style.css --ease, --t-*), so the same kind of change moves the same way everywhere.
enum Motion {
    /// Press / hover: repeated all the time, so the quickest.
    static let press = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.09)
    /// Swaps, small reveals.
    static let fast = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.16)
    /// Sheets, bars, page slides.
    static let base = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.24)
    /// Story beats (each step of the morning card).
    static let slow = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.36)
    /// Things leaving.
    static let exit = Animation.timingCurve(0.4, 0, 1, 1, duration: 0.16)
    /// Small things that land with a little give.
    static let pop = Animation.spring(duration: 0.36, bounce: 0.3)
}

extension View {
    /// A content card: solid surface, soft edge. Not glass (glass is for controls).
    func card(highlight: Bool = false) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(highlight ? Palette.highlight : Palette.card, in: .rect(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(highlight ? Palette.highlightLine.opacity(0.6) : Palette.line.opacity(0.6), lineWidth: 1)
            }
    }

    /// A chip for a control floating over a scene. On the phone it's the journal's paper (docs/design/21: no system
    /// glass in the game's own screens); on the watch, Liquid Glass (a material before watchOS 26).
    @ViewBuilder
    func glassCapsule(interactive: Bool = false, tint: Color? = nil) -> some View {
        #if os(iOS)
        foregroundStyle(ChipPaper.ink).background { PaperChip(shape: Capsule(), tint: tint) }
        #else
        if #available(iOS 26, watchOS 26, *) {
            glassEffect(interactive ? .regular.tint(tint).interactive() : .regular.tint(tint), in: .capsule)
        } else {
            background(.ultraThinMaterial, in: .capsule)
        }
        #endif
    }

    /// The same, round, for a single icon button.
    @ViewBuilder
    func glassCircle() -> some View {
        #if os(iOS)
        foregroundStyle(ChipPaper.ink).background { PaperChip(shape: Circle(), tint: nil) }
        #else
        if #available(iOS 26, watchOS 26, *) {
            glassEffect(.regular.interactive(), in: .circle)
        } else {
            background(.ultraThinMaterial, in: .circle)
        }
        #endif
    }

    /// The main action on a screen.
    @ViewBuilder
    func primaryButton() -> some View {
        if #available(iOS 26, watchOS 26, *) {
            buttonStyle(.glassProminent).controlSize(.large)
        } else {
            buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    /// A secondary action next to a primary one.
    @ViewBuilder
    func secondaryButton() -> some View {
        if #available(iOS 26, watchOS 26, *) {
            buttonStyle(.glass).controlSize(.large)
        } else {
            buttonStyle(.bordered).controlSize(.large)
        }
    }
}

/// Section title inside a card.
struct CardTitle: View {
    let text: LocalizedStringKey
    var trailing: String?

    init(_ text: LocalizedStringKey, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.headline)
            Spacer()
            if let trailing { Text(trailing).font(.subheadline).foregroundStyle(Palette.muted) }
        }
    }
}

/// A small rounded label: type, personality, "unread".
struct Pill: View {
    let text: String
    var color: Color = Palette.muted

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: .capsule)
    }
}

/// A progress bar that grows with scaleEffect (no layout per frame), animating whenever `value` changes.
struct ProgressBar: View {
    var value: Double
    var color: Color = Palette.accent
    var height: CGFloat = 8

    var body: some View {
        Capsule()
            .fill(Palette.chip)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(color)
                    .scaleEffect(x: max(0.001, min(1, value)), y: 1, anchor: .leading)
            }
            .frame(height: height)
            .accessibilityElement()
            .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}

/// Glass shapes that sit together blend and morph as one (GlassEffectContainer on iOS 26+).
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, watchOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

#if os(iOS)
/// The journal's paper as a chip (docs/design/21): cream paper, an inked rim, a hard shadow a pixel or two down, like
/// the kit's parts. In dark mode too: it's paper.
struct PaperChip<S: InsettableShape>: View {
    let shape: S
    let tint: Color?

    var body: some View {
        shape.fill(ChipPaper.paper)
            .overlay { if let tint { shape.fill(tint.opacity(0.28)) } }
            .overlay { shape.strokeBorder(ChipPaper.rim, lineWidth: 2) }
            .background { shape.fill(ChipPaper.rim.opacity(0.45)).offset(y: 2) }
    }
}

/// The chip's paper, rim and ink.
enum ChipPaper {
    static let ink = Color(red: 0.24, green: 0.16, blue: 0.1)
    static let paper = Color(red: 0.97, green: 0.92, blue: 0.8)
    static let rim = Color(red: 0.36, green: 0.23, blue: 0.14)
}
#endif
