import PulselingKit
import SwiftUI

/// A letter is opened by its date (`.sheet(item:)` on a `String?` in JournalToday).
extension String: @retroactive Identifiable {
    public var id: String { self }
}

/// The mailbox: each letter an envelope. Unread ones are still closed under a wax seal; read ones lie open with the
/// paper peeking out.
struct LettersSection: View {
    struct Row: Hashable {
        let date: String
        let read: Bool
    }

    let letters: [Row]
    /// Plus letters are sealed in wax; the plain ones are just folded.
    var plus = false
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "来信", trailing: letters.contains { !$0.read } ? String(localized: "未读") : nil)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(letters.prefix(6), id: \.date) { letter in
                        Button { open(letter.date) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                EnvelopeArt(width: 100, flap: letter.read ? 1 : 0, flapBehind: letter.read, sealed: plus && !letter.read, rise: letter.read ? 0.3 : 0)
                                    .animation(Motion.slow, value: letter.read)
                                Text("\(Self.monthDay(letter.date)) 的周信").font(.subheadline.weight(.semibold))
                            }
                            .frame(width: 128, alignment: .leading)
                            .surface(padding: 14)
                        }
                        .buttonStyle(PressScale())
                        .accessibilityValue(letter.read ? Text(verbatim: "") : Text("未读"))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }

    static func monthDay(_ date: String) -> String {
        String(date.dropFirst(5)).replacingOccurrences(of: "-", with: "/")
    }
}

/// A letter, opened in front of you: the seal pops, the flap lifts, the paper slides out and unfolds, and the words
/// come onto it line by line, signed at the bottom by the pet itself. A tap anywhere skips to the whole letter.
struct LetterSheet: View {
    let date: String
    let text: String
    /// Who signs it (its sprite at the bottom).
    var look: PetFigure.Look?
    /// Plus: sealed in wax, and written fresh by the pet (`words` is asked for as it opens; the template `text` stands in).
    var plus = false
    var words: (() async -> String?)?
    @State private var aiText: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var paperSpace
    @State private var sealBroken = false
    @State private var flapOpen = false
    @State private var flapBehind = false
    @State private var paperOut = false
    @State private var unfolded = false
    @State private var written = 0.0
    @State private var signed = false
    @State private var skipped = false

    var body: some View {
        NavigationStack {
            ScrollView {
                ZStack(alignment: .top) {
                    if unfolded {
                        letter
                            .matchedGeometryEffect(id: "paper", in: paperSpace)
                            .transition(.opacity)
                    } else {
                        EnvelopeArt(width: 240, flap: flapOpen ? 1 : 0, flapBehind: flapBehind, sealed: plus && !sealBroken,
                                    rise: paperOut ? 1 : 0, space: paperSpace)
                            .padding(.top, 24)
                            .frame(maxWidth: .infinity)
                            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .bottom).combined(with: .opacity)))
                    }
                }
                .padding(16)
                .contentShape(.rect)
                .onTapGesture(perform: skip)
            }
            .navigationTitle(Text("\(LettersSection.monthDay(date)) 的周信"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("好") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
        .sensoryFeedback(.impact(weight: .light), trigger: sealBroken)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: unfolded)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.6), trigger: signed)
        // The seal stamped open (a plain letter just gives), then the paper unfolding. Reduce Motion: it's simply there.
        .onChange(of: sealBroken) { _, on in
            guard on, !reduceMotion else { return }
            plus ? JournalSound.stamp() : JournalSound.page()
        }
        .onChange(of: unfolded) { _, on in
            guard on, !reduceMotion else { return }
            JournalSound.page()
        }
        .task { await play() }
    }

    private var bodyText: String { aiText ?? text }

    private var letter: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(bodyText)
                .font(.system(.body, design: .serif))
                .lineSpacing(8)
                .foregroundStyle(Tone.ink)
                .textRenderer(WriteOut(progress: written, byLine: true))
                .frame(maxWidth: .infinity, alignment: .leading)
            // The signature: a pen stroke, and the pet on it.
            ZStack(alignment: .bottom) {
                Swash()
                    .trim(from: 0, to: signed ? 1 : 0)
                    .stroke(Palette.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 96, height: 16)
                if signed, let look {
                    PetFigure(look: look, size: 56, action: .happy)
                        .padding(.bottom, 6)
                        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: 72, alignment: .bottom)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
        }
        .padding(24)
        .background {
            ZStack {
                PaperLook.paper
                PaperGrain()
            }
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
        }
    }

    /// The opening, beat by beat. Reduce Motion: the letter is just there.
    private func play() async {
        // Its own words are already on the way while the envelope opens (kept on the phone after the first time).
        let fresh = Task { await words?() }
        guard !reduceMotion else {
            if let t = await fresh.value { aiText = t }
            // Set as the sheet comes up, without the morph: the letter is simply there.
            written = 1
            sealBroken = true
            unfolded = true
            signed = true
            return
        }
        guard await beat(0.35) else { return }
        withAnimation(Motion.pop) { sealBroken = true }
        guard await beat(0.12) else { return }
        withAnimation(.spring(duration: 0.5, bounce: 0.15)) { flapOpen = true }
        guard await beat(0.45) else { return }
        flapBehind = true
        withAnimation(.spring(duration: 0.55, bounce: 0.2)) { paperOut = true }
        guard await beat(0.55) else { return }
        withAnimation(.spring(duration: 0.6, bounce: 0.12)) { unfolded = true }
        guard await beat(0.45) else { return }
        if let t = await fresh.value, !skipped { aiText = t }
        let time = min(5, max(1.2, Double(bodyText.count) * 0.03))
        withAnimation(.linear(duration: time)) { written = 1 }
        guard await beat(time) else { return }
        withAnimation(Motion.pop) { signed = true }
    }

    private func beat(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && !skipped
    }

    private func skip() {
        guard !signed else { return }
        skipped = true
        flapBehind = true
        withAnimation(Motion.base) {
            sealBroken = true
            flapOpen = true
            paperOut = true
            unfolded = true
            // Past 1 (drawn the same as 1), so a write-out already heading for 1 is overtaken rather than left to run.
            written = 1.001
            signed = true
        }
    }
}

/// An envelope, seen from the back: the inside, the paper, the pocket in front of it, the flap on top (it lifts on
/// its top edge and, once open, drops behind the paper) and the wax seal on the flap's tip.
struct EnvelopeArt: View {
    let width: CGFloat
    /// 0 closed, 1 open.
    var flap: Double = 0
    var flapBehind = false
    var sealed = true
    /// 0 tucked in, 1 slid out.
    var rise: Double = 0
    /// Ties the paper to the full letter it unfolds into.
    var space: Namespace.ID?

    var body: some View {
        let h = width * 0.6
        let room = h * 0.72
        let flapH = h * 0.66
        let corner = RoundedRectangle(cornerRadius: width * 0.05, style: .continuous)
        ZStack {
            corner.fill(PaperLook.inside)
                .frame(width: width, height: h)
                .position(x: width / 2, y: room + h / 2)
            paper
                .frame(width: width * 0.86, height: h * 0.84)
                .position(x: width / 2, y: room + h * 0.5 - rise * h * 0.62)
                .zIndex(1)
            EnvelopePocket()
                .fill(PaperLook.envelope)
                .overlay { EnvelopePocket().stroke(PaperLook.edge, style: StrokeStyle(lineWidth: 1, lineJoin: .round)) }
                .clipShape(corner)
                .frame(width: width, height: h)
                .position(x: width / 2, y: room + h / 2)
                .zIndex(2)
            EnvelopeFlap()
                .fill(PaperLook.flap)
                .overlay { EnvelopeFlap().stroke(PaperLook.edge, style: StrokeStyle(lineWidth: 1, lineJoin: .round)) }
                .brightness(flap > 0.5 ? -0.04 : 0)
                .frame(width: width, height: flapH)
                .rotation3DEffect(.degrees(flap * 180), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.35)
                .position(x: width / 2, y: room + flapH / 2)
                .zIndex(flapBehind ? 0.5 : 3)
            if sealed {
                WaxSeal(size: width * 0.17)
                    .position(x: width / 2, y: room + flapH * 0.92)
                    .zIndex(4)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
            }
        }
        .frame(width: width, height: room + h)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var paper: some View {
        let sheet = RoundedRectangle(cornerRadius: 4, style: .continuous).fill(PaperLook.paper)
        if let space {
            sheet.matchedGeometryEffect(id: "paper", in: space)
        } else {
            sheet
        }
    }
}

/// The flap: a triangle hanging from the top edge.
struct EnvelopeFlap: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// The front pocket: everything below a V from the top corners, open above it.
struct EnvelopePocket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.62))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A red wax seal with a heart pressed into it.
struct WaxSeal: View {
    var size: CGFloat = 24
    static let wax = Color(light: 0xC2413A, dark: 0xD9574E)

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Self.wax.mix(with: .white, by: 0.3), Self.wax, Self.wax.mix(with: .black, by: 0.25)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            Circle().strokeBorder(.black.opacity(0.18), lineWidth: max(1, size * 0.06)).padding(size * 0.14)
            Image(systemName: "heart.fill").font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.black.opacity(0.22))
        }
        .frame(width: size, height: size)
        .shadow(color: Self.wax.opacity(0.35), radius: 3, y: 1.5)
    }
}

/// Letter paper: warm, a little darker at night.
enum PaperLook {
    static let paper = Color(light: 0xFBF7EE, dark: 0x2A2621)
    static let envelope = Color(light: 0xF1E6D0, dark: 0x3B342A)
    static let flap = Color(light: 0xE8DABD, dark: 0x463E32)
    static let inside = Color(light: 0xD6C3A0, dark: 0x27221C)
    static let edge = Color(light: 0xD5C5A6, dark: 0x564C3D)
}

/// The paper's grain: fine specks and a few fibres, the same every time (a fixed seed).
struct PaperGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
            func next() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 11) * 0x1p-53
            }
            let area = size.width * size.height
            let specks = min(2400, Int(area / 140))
            for _ in 0..<specks {
                let d = 0.4 + next() * 0.9
                let dot = CGRect(x: next() * size.width, y: next() * size.height, width: d, height: d)
                ctx.fill(Path(ellipseIn: dot), with: .color(Palette.ink.opacity(0.02 + next() * 0.04)))
            }
            for _ in 0..<min(160, specks / 12) {
                let x = next() * size.width, y = next() * size.height
                let angle = next() * .pi * 2, length = 3 + next() * 7
                var fibre = Path()
                fibre.move(to: CGPoint(x: x, y: y))
                fibre.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                ctx.stroke(fibre, with: .color(Palette.ink.opacity(0.035)), lineWidth: 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A pen flourish under the signature.
struct Swash: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.2))
        p.addCurve(to: CGPoint(x: r.midX, y: r.midY),
                   control1: CGPoint(x: r.minX + r.width * 0.2, y: r.maxY),
                   control2: CGPoint(x: r.minX + r.width * 0.35, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.midY - r.height * 0.2),
                   control1: CGPoint(x: r.minX + r.width * 0.65, y: r.maxY),
                   control2: CGPoint(x: r.minX + r.width * 0.85, y: r.minY))
        return p
    }
}

/// Writes text out as `progress` goes 0 → 1, without moving the layout: glyph by glyph (each one fading and settling
/// into place), or line by line for a letter.
struct WriteOut: TextRenderer {
    var progress: Double
    var byLine = false

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        guard progress < 1 else {
            for line in layout { ctx.draw(line) }
            return
        }
        if byLine {
            let count = Double(layout.count)
            for (i, line) in layout.enumerated() {
                let t = min(1, max(0, progress * (count + 1) - Double(i)))
                guard t > 0 else { continue }
                var c = ctx
                c.opacity = t
                c.translateBy(x: 0, y: (1 - t) * 6)
                c.draw(line)
            }
        } else {
            let slices = layout.flatMap { line in line }.flatMap { run in run }
            let spread = 4.0
            let count = Double(slices.count)
            for (i, slice) in slices.enumerated() {
                let t = min(1, max(0, (progress * (count + spread) - Double(i)) / spread))
                guard t > 0 else { continue }
                var c = ctx
                c.opacity = t
                c.translateBy(x: 0, y: (1 - t) * 3)
                c.draw(slice)
            }
        }
    }
}
