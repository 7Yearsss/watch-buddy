import SwiftUI

/// The island's talk button (docs/design/43 §9). Tap: the talk sheet, every line so far. Hold: say it straight to the
/// pet, the way a voice message is held down — what it hears shows above the button as it comes; slide up-left to
/// take it back, up-right to send it; let go where you are and the words go into the sheet's box to be fixed first.
/// The answer comes in the pet's own bubble over its head, in its voice.
struct HoldToTalk: View {
    /// It can be held: this phone hears on-device and there are turns left today. Otherwise holding is a tap.
    let canHold: Bool
    let onTap: () -> Void
    let onSend: (String) -> Void
    let onDraft: (String) -> Void

    @State private var voice = VoiceInput()
    @State private var holding = false
    @State private var zone: Zone?
    /// The finger is down, from when, and whether it has moved off (no hold then).
    @State private var downAt: Date?
    @State private var drifted = false
    /// What was just sent, rising away from the button.
    @State private var flown: String?
    @State private var began = 0
    @State private var finished = 0
    @GestureState private var down = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Zone { case cancel, send }

    /// How far up and to the side the finger goes to be in a corner.
    private static let rise: CGFloat = 40
    private static let side: CGFloat = 28
    private static let holdAfter = 0.28

    var body: some View {
        PixelIcon(name: "Talk", size: 30)
            .opacity(holding ? 0 : 1)
            .overlay {
                if holding {
                    Image(systemName: "waveform")
                        .font(.title3.weight(.bold))
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion)
                        .foregroundStyle(Palette.accent)
                        .transition(.opacity)
                }
            }
            .frame(width: 52, height: 52)
            .glassCircle()
            .scaleEffect(holding && !reduceMotion ? 1.18 : down && !holding && !reduceMotion ? 0.92 : 1)
            .animation(Motion.press, value: down)
            .animation(Motion.pop, value: holding)
            .overlay(alignment: .bottom) { panel }
            .contentShape(Circle())
            .gesture(press)
            .onChange(of: down) { _, isDown in
                guard !isDown else { return }
                // A lifted finger has ended it by now; still holding means the touch was taken away (a system
                // prompt, a call): nothing is sent.
                Task {
                    try? await Task.sleep(for: .milliseconds(80))
                    downAt = nil
                    if holding { end(.none) }
                }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: began)
            .sensoryFeedback(.selection, trigger: zone)
            .sensoryFeedback(.success, trigger: finished)
            .onDisappear { voice.stop() }
            .accessibilityElement()
            .accessibilityLabel(Text("说话"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
    }

    // MARK: The touch

    private var press: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($down) { _, d, _ in d = true }
            .onChanged { g in
                if downAt == nil {
                    downAt = .now
                    drifted = false
                    Task {
                        try? await Task.sleep(for: .seconds(Self.holdAfter))
                        if down, !drifted, !holding, canHold { begin() }
                    }
                }
                let t = g.translation
                if !holding, hypot(t.width, t.height) > 12 { drifted = true }
                guard holding else { return }
                let z: Zone? = t.height < -Self.rise && abs(t.width) > Self.side ? (t.width < 0 ? .cancel : .send) : nil
                if z != zone { withAnimation(Motion.fast) { zone = z } }
            }
            .onEnded { g in
                defer { downAt = nil }
                if holding {
                    end(zone.map { $0 == .send ? .send : .cancel } ?? .draft)
                } else if !drifted {
                    onTap()
                }
            }
    }

    private enum End { case send, cancel, draft, none }

    private func begin() {
        withAnimation(Motion.pop) { holding = true }
        zone = nil
        began += 1
        Task {
            // the first hold asks for the microphone; if it can't listen, the sheet's box is the way to say it
            if await voice.start() == false, holding {
                withAnimation(Motion.base) { holding = false }
                onTap()
            }
        }
    }

    private func end(_ how: End) {
        let words = voice.heard.trimmingCharacters(in: .whitespacesAndNewlines)
        voice.stop()
        switch how {
        case .send where !words.isEmpty:
            finished += 1
            withAnimation(reduceMotion ? nil : Motion.base) { flown = words }
            Task {
                try? await Task.sleep(for: .milliseconds(30))
                withAnimation(reduceMotion ? Motion.base : .timingCurve(0.4, 0, 1, 1, duration: 0.5)) { flown = nil }
            }
            onSend(words)
        case .draft where !words.isEmpty:
            onDraft(words)
        default:
            break
        }
        withAnimation(Motion.base) {
            holding = false
            zone = nil
        }
    }

    // MARK: What shows while holding

    @ViewBuilder
    private var panel: some View {
        ZStack(alignment: .bottom) {
            if holding {
                VStack(spacing: 18) {
                    heard
                    HStack {
                        corner(.cancel, icon: "xmark", name: "撤销")
                        Spacer()
                        corner(.send, icon: "arrow.up", name: "发送")
                    }
                    .frame(width: 236)
                }
                .padding(.bottom, 76)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
            }
            if let flown {
                card(flown)
                    .padding(.bottom, 150)
                    .transition(.asymmetric(insertion: .identity, removal: reduceMotion ? .opacity : .offset(y: -140).combined(with: .opacity)))
            }
        }
        .frame(width: 320, height: 300, alignment: .bottom)
        .allowsHitTesting(false)
    }

    /// What it has heard so far, on paper like the pet's own bubble; dots until the first word.
    private var heard: some View {
        card(voice.heard.isEmpty ? "···" : voice.heard)
            .opacity(zone == .cancel ? 0.45 : 1)
            .animation(Motion.fast, value: voice.heard)
    }

    private func card(_ text: String) -> some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(Paper.ink)
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .contentTransition(.interpolate)
            .frame(maxWidth: 260)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 1.5))
    }

    /// One of the two corners: grows and fills when the finger is over it.
    private func corner(_ z: Zone, icon: String, name: LocalizedStringKey) -> some View {
        let on = zone == z
        return VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(on ? .white : ChipPaper.ink)
                .frame(width: 56, height: 56)
                .background {
                    if on {
                        Circle().fill(z == .send ? Palette.accent : Palette.bad)
                    } else {
                        PaperChip(shape: Circle(), tint: nil)
                    }
                }
                .scaleEffect(on && !reduceMotion ? 1.18 : 1)
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .animation(Motion.pop, value: on)
    }
}
