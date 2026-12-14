import SwiftUI
import UIKit

/// The island's talk button (docs/design/43 §9). Tap: the talk sheet, every line so far. Hold: say it straight to the
/// pet, the way a voice message is held down — what it hears shows above the button as it comes; let go and it is
/// sent, slide up onto the cross first and it is taken back. One way out each: nothing to aim for to send.
/// The answer comes in the pet's own bubble over its head, in its voice.
struct HoldToTalk: View {
    /// It can be held: this phone hears on-device and there are turns left today. Otherwise holding is a tap.
    let canHold: Bool
    let onTap: () -> Void
    let onSend: (String) -> Void

    @State private var voice = VoiceInput()
    @State private var holding = false
    @State private var zone: Zone?
    /// Where the finger is, from where it landed: the button leans after it, the cross grows as it nears.
    @State private var drag = CGSize.zero
    /// The finger is down, from when, and whether it has moved off (no hold then).
    @State private var downAt: Date?
    @State private var drifted = false
    /// The microphone was opened as the finger landed (the permissions were already given).
    @State private var early = false
    /// What was just sent: the same card it was heard on, rising away.
    @State private var sent: String?
    @State private var rising = false
    @State private var touched = 0
    @State private var began = 0
    @State private var finished = 0
    /// The finger is down and it is getting ready to listen: a ring fills over `chargeTime` while the phone ticks
    /// faster and harder, like a pull to refresh, then it thumps as listening starts.
    @State private var charge = false
    @State private var chargeTime = 0.3
    @State private var ticker = Ticker()
    /// How far toward the cross the finger has come, in steps: each new step ticks, firmer the nearer it is.
    @State private var step = 0
    /// Holds that were sent. The first few get the whole ramp, to tell what holding does; after that it is known,
    /// and a thing done every day gets a lighter touch: a few soft ticks and a softer thump.
    @AppStorage("talk.holds") private var holds = 0
    private var learned: Bool { holds >= Self.learnAfter }
    /// Never held yet: its name on a tag over the button, and once in a while the ring fills a little by itself,
    /// as if pressed, so holding is found without being told.
    private var hint: Bool { holds == 0 && canHold }
    @State private var demo: CGFloat = 0
    @GestureState private var down = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Zone { case cancel }

    /// How far up the finger goes to be on the cross (straight up or a little to either side).
    private static let rise: CGFloat = 64
    /// With the permissions given, the microphone opens as the finger lands (like a voice message) and the panel shows
    /// a beat later; let go soon after with nothing said and it was a tap. The first time, it waits `holdAfter` before asking.
    private static let holdAfter = 0.3
    private static let panelAfter = 0.3
    private static let tapUnder = 0.4
    /// How long after the press the microphone opens (ms): the press is on screen by then.
    private static let micAfter = 90
    /// Ticks while it gets ready: this many, closer together and harder toward the end.
    private static let ticks = 9
    private static let ticksLearned = 3
    private static let learnAfter = 5
    /// One spring for every change of the button's state, so pressing, growing and letting go read as one motion,
    /// and a change half-way through carries on from where it is.
    static let spring = Animation.spring(response: 0.3, dampingFraction: 0.72)

    var body: some View {
        Color.clear
            .frame(width: 52, height: 52)
            .overlay { knob }
            .overlay(alignment: .bottom) { panel }
            .overlay(alignment: .top) { tag }
            .task(id: hint) { await showHold() }
            .contentShape(Circle())
            .gesture(press)
            .onChange(of: down) { _, isDown in
                guard !isDown else { return }
                // A lifted finger has ended it by now; still holding means the touch was taken away (a system
                // prompt, a call): nothing is sent.
                Task {
                    try? await Task.sleep(for: .milliseconds(80))
                    downAt = nil
                    if holding { end(.none) } else { voice.stop() }
                }
            }
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: touched)
            .sensoryFeedback(.impact(weight: learned ? .medium : .heavy, intensity: learned ? 0.7 : 1), trigger: began)
            .sensoryFeedback(.success, trigger: finished)
            .onAppear { ticker.prepare() }
            .onDisappear { voice.stop() }
            .accessibilityElement()
            .accessibilityLabel(Text("说话"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
    }

    /// The button: sinks under the finger, swells into listening, breathes with your voice, leans after the finger.
    /// The sinking, the swelling and the ring are Core Animation's (PressLayer), run by the render server: the moment
    /// the finger lands is also when the microphone and the audio session start, and they may hold the main thread for
    /// a frame; the press must not wait for them.
    private var knob: some View {
        let still = reduceMotion
        let scale: CGFloat = still ? 1 : holding ? 1.16 : (down || downAt != nil) ? 0.9 : 1
        return ZStack {
            // your voice, as a soft halo (its own view: the level changes twenty times a second, and only it redraws)
            Halo(voice: voice, holding: holding, still: still)
            // the hint's ring, filling a little now and then while it has never been held (nothing else is going on then)
            Circle()
                .trim(from: 0, to: demo)
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 60, height: 60)
                .opacity(demo > 0 && downAt == nil ? 1 : 0)
            PressLayer(scale: scale, charging: charge && !holding, chargeTime: chargeTime, ring: UIColor(Palette.accent), still: still, key: [holding, still]) {
                // both drawn from the start and crossed over, so nothing new is built the moment it starts listening
                ZStack {
                    Image(systemName: "waveform")
                        .font(.title3.weight(.bold))
                        .symbolEffect(.variableColor.iterative, isActive: holding && !still)
                        .foregroundStyle(Palette.accent)
                        .scaleEffect(holding || still ? 1 : 0.5)
                        .opacity(holding ? 1 : 0)
                    PixelIcon(name: "Talk", size: 30)
                        .scaleEffect(!holding || still ? 1 : 0.6)
                        .opacity(holding ? 0 : 1)
                }
                .frame(width: 52, height: 52)
                .glassCircle()
                .animation(Self.spring, value: holding)
            }
            .frame(width: 52, height: 52)
        }
        .offset(still ? .zero : lean)
        .animation(Self.spring, value: holding)
    }

    /// The finger's way, held back: it follows a little and less the further it goes.
    private var lean: CGSize {
        guard holding else { return .zero }
        let pull = { (v: CGFloat) in (v < 0 ? -1 : 1) * 18 * (1 - exp(-abs(v) / 70)) }
        return CGSize(width: pull(drag.width), height: pull(drag.height))
    }

    /// 0…1: how near the finger is to the cross (1 is on it).
    private func near(_ z: Zone) -> CGFloat {
        guard !reduceMotion else { return 0 }
        return reach(z)
    }

    /// 0…1 toward the cross, for the ticks (felt even with reduced motion); the first bit up is free, so a finger
    /// that only shifts while talking doesn't start it.
    private func reach(_ z: Zone) -> CGFloat {
        guard holding else { return 0 }
        return min(1, max(0, (-drag.height - 12) / (Self.rise - 12)))
    }

    /// "按住说话" on a paper tag above the button, until the first hold.
    private var tag: some View {
        Text("按住说话")
            .font(.caption2.weight(.bold))
            .foregroundStyle(ChipPaper.ink)
            .fixedSize()
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(Paper.card))
            .overlay(Capsule().strokeBorder(ChipPaper.rim, lineWidth: 1))
            .offset(y: -24)
            .opacity(hint && !holding && downAt == nil ? 1 : 0)
            .animation(Motion.base, value: hint && !holding && downAt == nil)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// While it has never been held: every so often the ring fills part way and runs back, like a press.
    private func showHold() async {
        guard hint, !reduceMotion else { return }
        while hint, !Task.isCancelled {
            try? await Task.sleep(for: .seconds(4))
            guard hint, downAt == nil, !Task.isCancelled else { continue }
            withAnimation(.easeInOut(duration: 0.5)) { demo = 0.7 }
            try? await Task.sleep(for: .seconds(0.55))
            withAnimation(.easeOut(duration: 0.35)) { demo = 0 }
            try? await Task.sleep(for: .seconds(6))
        }
        demo = 0
    }

    // MARK: The touch

    private var press: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($down) { _, d, _ in d = true }
            .onChanged { g in
                if downAt == nil {
                    downAt = .now
                    drifted = false
                    touched += 1
                    demo = 0
                    let quick = canHold && VoiceInput.ready
                    early = quick
                    // listening almost at once, so nothing said is lost; but a beat after the press has been drawn,
                    // since opening the microphone switches the audio session and that can hold up the frame it's in
                    if quick {
                        Task {
                            try? await Task.sleep(for: .milliseconds(Self.micAfter))
                            guard downAt != nil, !drifted else { return }
                            _ = await voice.start()
                        }
                    }
                    if canHold { charging(for: quick ? Self.panelAfter : Self.holdAfter) }
                }
                let t = g.translation
                if !holding, hypot(t.width, t.height) > 12, !drifted {
                    drifted = true
                    charge = false
                }
                guard holding else { return }
                drag = t
                let z: Zone? = t.height < -Self.rise ? .cancel : nil
                // on the way to the cross: a tick each step, firmer as it nears; landing on it, the firmest
                let p = reach(.cancel)
                let s = Int(p * 6)
                if z == nil, s != step {
                    if s > step { ticker.tick(0.3 + 0.5 * p) }
                    step = s
                }
                if z != zone {
                    if z != nil { ticker.tick(1) }
                    withAnimation(Self.spring) { zone = z }
                }
            }
            .onEnded { _ in
                let held = downAt.map { Date.now.timeIntervalSince($0) } ?? 0
                defer { downAt = nil }
                let said = !voice.heard.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if holding, held >= Self.tapUnder || said {
                    end(zone == .cancel ? .cancel : .send)
                } else {
                    // a tap, a little long (nothing said yet), or a slide off before it was a hold: whatever the
                    // microphone caught is dropped and the sheet opens
                    if holding { end(.none) } else { voice.stop() }
                    if !drifted { onTap() }
                }
            }
    }

    private enum End { case send, cancel, none }

    /// The finger is down and it can be held: the ring fills over `time` while the phone ticks, faster and harder
    /// toward the end; a lift or a slide stops it, and the full ring is the hold beginning.
    private func charging(for time: Double) {
        ticker.prepare()
        chargeTime = time
        charge = true
        Task {
            let n = learned ? Self.ticksLearned : Self.ticks
            let soft: CGFloat = learned ? 0.5 : 1
            // gaps shrink toward the end (the last ones come close together): the k-th tick at time·(k/n)^0.7
            var at = 0.0
            for k in 1...n {
                let next = time * pow(Double(k) / Double(n), 0.7)
                try? await Task.sleep(for: .seconds(next - at))
                at = next
                guard down, !drifted, !holding else { break }
                ticker.tick((0.25 + 0.6 * CGFloat(k) / CGFloat(n)) * soft)
            }
            if down, !drifted, !holding, canHold { begin() } else if !holding { charge = false }
        }
    }

    private func begin() {
        step = 0
        charge = false
        drag = .zero
        zone = nil
        sent = nil
        rising = false
        withAnimation(Self.spring) { holding = true }
        began += 1
        // already opened as the finger landed; otherwise the first hold asks for the microphone, and if it can't
        // listen, the sheet's box is the way to say it
        guard !early else { return }
        Task {
            if await voice.start() == false, holding {
                withAnimation(Self.spring) { holding = false }
                onTap()
            }
        }
    }

    private func end(_ how: End) {
        let words = voice.heard.trimmingCharacters(in: .whitespacesAndNewlines)
        voice.stop()
        if case .send = how, !words.isEmpty {
            finished += 1
            if holds < Self.learnAfter { holds += 1 }
            onSend(words)
            // the card it was heard on stays where it is and rises away; the cross and the button settle under it
            sent = words
            rising = false
            withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .timingCurve(0.35, 0, 0.85, 0.6, duration: 0.45)) { rising = true }
            Task {
                try? await Task.sleep(for: .milliseconds(460))
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) {
                    sent = nil
                    rising = false
                }
            }
        }
        withAnimation(Self.spring) {
            holding = false
            zone = nil
            drag = .zero
        }
        charge = false
        step = 0
    }

    // MARK: What shows while holding

    @ViewBuilder
    private var panel: some View {
        let shown = holding || sent != nil
        ZStack(alignment: .bottom) {
            // always there, hidden until held: the moment it starts listening only shows it, nothing is built then
            VStack(spacing: 18) {
                    heard
                        .offset(y: rising && !reduceMotion ? -130 : 0)
                        .scaleEffect(rising && !reduceMotion ? 0.9 : 1, anchor: .bottom)
                        .opacity(rising ? 0 : 1)
                    corner(.cancel, icon: "xmark", name: "撤销")
                    .opacity(holding ? 1 : 0)
                    .scaleEffect(holding || reduceMotion ? 1 : 0.9, anchor: .bottom)
                }
                .padding(.bottom, 76)
                .opacity(shown ? 1 : 0)
                .scaleEffect(shown || reduceMotion ? 1 : 0.88, anchor: .bottom)
                .animation(Self.spring, value: shown)
        }
        .frame(width: 320, height: 300, alignment: .bottom)
        .allowsHitTesting(false)
    }

    /// The cross: grows as the finger comes up, fills when it is on it.
    private func corner(_ z: Zone, icon: String, name: LocalizedStringKey) -> some View {
        let on = zone == z
        return VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(on ? .white : ChipPaper.ink)
                .frame(width: 56, height: 56)
                .background {
                    if on {
                        Circle().fill(Palette.bad)
                    } else {
                        PaperChip(shape: Circle(), tint: nil)
                    }
                }
                // grows as the finger nears, the last bit with a spring as it lands in it
                .scaleEffect(reduceMotion ? 1 : on ? 1.2 : 1 + 0.12 * near(z))
            // on a paper tag, so it reads over snow, grass or night alike
            Text(name)
                .font(.caption.weight(.bold))
                .foregroundStyle(on ? .white : ChipPaper.ink)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(on ? Palette.bad : Paper.card))
                .overlay(Capsule().strokeBorder(on ? .clear : ChipPaper.rim, lineWidth: 1))
        }
        .animation(Self.spring, value: on)
    }

    /// What it has heard so far, on paper like the pet's own bubble; dots until the first word.
    /// Once sent, the same card keeps the words and rises away with them.
    private var heard: some View {
        HeardCard(voice: voice, sent: sent)
            .opacity(sent != nil ? 1 : zone == .cancel ? 0.45 : 1 - 0.4 * near(.cancel))
    }
}

/// Your voice as a soft halo round the button while it listens. Reads the level itself, so the twenty-a-second
/// changes redraw this circle and nothing else.
private struct Halo: View {
    let voice: VoiceInput
    let holding: Bool
    let still: Bool

    var body: some View {
        Circle()
            .fill(Palette.accent.opacity(0.2))
            .scaleEffect(holding ? (still ? 1.2 : 1.12 + voice.level * 0.5) : 0.7)
            .opacity(holding ? 1 : 0)
            .animation(.easeOut(duration: 0.12), value: voice.level)
            .animation(HoldToTalk.spring, value: holding)
    }
}

/// What it has heard so far, on paper like the pet's own bubble; dots until the first word. Reads the words itself,
/// so each new word redraws only this card.
private struct HeardCard: View {
    let voice: VoiceInput
    let sent: String?

    var body: some View {
        card(sent ?? (voice.heard.isEmpty ? "···" : voice.heard))
            .animation(Motion.fast, value: voice.heard)
    }

    private func card(_ text: String) -> some View {
        Hug(maxWidth: 260) {
            Text(text)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(Paper.ink)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .contentTransition(.interpolate)
        }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Paper.card))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 1.5))
    }
}

/// The press, the swell and the ready ring of a button, animated by Core Animation (the render server), with SwiftUI
/// drawn inside: they keep their frames while the main thread is busy. `scale` springs to its new value from wherever
/// it is; the ring fills over `chargeTime` while `charging`, and fades the moment it stops.
struct PressLayer<Content: View>: UIViewRepresentable {
    var scale: CGFloat
    var charging: Bool
    var chargeTime: Double
    var ring: UIColor
    var still: Bool
    /// What the content depends on: it is handed over again only when this changes (handing it over makes the hosted
    /// view rebuild, and the button is redrawn on every touch move and every word).
    var key: AnyHashable
    @ViewBuilder var content: Content

    func makeUIView(context: Context) -> Host { Host(AnyView(content), key: key) }

    func updateUIView(_ v: Host, context: Context) {
        if v.key != key {
            v.key = key
            v.host.rootView = AnyView(content)
        }
        v.ring.strokeColor = ring.resolvedColor(with: v.traitCollection).cgColor
        v.scale(to: scale, still: still)
        v.charge(charging, over: chargeTime)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Host, context: Context) -> CGSize? { CGSize(width: 52, height: 52) }

    final class Host: UIView {
        let host: UIHostingController<AnyView>
        let ring = CAShapeLayer()
        private let face = UIView()
        private var scaled: CGFloat = 1
        private var charging = false
        var key: AnyHashable

        init(_ root: AnyView, key: AnyHashable) {
            self.key = key
            host = UIHostingController(rootView: root)
            super.init(frame: CGRect(x: 0, y: 0, width: 52, height: 52))
            host.sizingOptions = []
            host.safeAreaRegions = []
            host.view.backgroundColor = .clear
            face.addSubview(host.view)
            addSubview(face)
            ring.fillColor = nil
            ring.lineWidth = 3
            ring.lineCap = .round
            ring.strokeEnd = 0
            ring.opacity = 0
            layer.addSublayer(ring)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable) required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            face.bounds = bounds
            face.center = CGPoint(x: bounds.midX, y: bounds.midY)
            host.view.frame = face.bounds
            ring.frame = bounds
            ring.path = UIBezierPath(arcCenter: CGPoint(x: bounds.midX, y: bounds.midY), radius: 30, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
        }

        func scale(to s: CGFloat, still: Bool) {
            guard s != scaled else { return }
            scaled = s
            let layer = face.layer
            let from = layer.presentation()?.transform ?? layer.transform
            let to = CATransform3DMakeScale(s, s, 1)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.transform = to
            CATransaction.commit()
            guard !still else { return }
            // the same spring as the rest of the button (SwiftUI's response 0.3, damping 0.72)
            let a = CASpringAnimation(perceptualDuration: 0.3, bounce: 0.28)
            a.keyPath = "transform"
            a.fromValue = NSValue(caTransform3D: from)
            a.toValue = NSValue(caTransform3D: to)
            a.duration = a.settlingDuration
            layer.add(a, forKey: "scale")
        }

        func charge(_ on: Bool, over time: Double) {
            guard on != charging else { return }
            charging = on
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if on {
                ring.removeAllAnimations()
                ring.strokeEnd = 1
                ring.opacity = 1
                let fill = CABasicAnimation(keyPath: "strokeEnd")
                fill.fromValue = 0
                fill.toValue = 1
                fill.duration = time
                ring.add(fill, forKey: "fill")
            } else {
                let shown = ring.presentation()?.opacity ?? ring.opacity
                ring.opacity = 0
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = shown
                fade.toValue = 0
                fade.duration = 0.15
                ring.add(fade, forKey: "fade")
                // the stroke stays where it was until it has faded, then goes back to empty
                let end = ring.presentation()?.strokeEnd ?? ring.strokeEnd
                ring.removeAnimation(forKey: "fill")
                ring.strokeEnd = end
            }
            CATransaction.commit()
        }
    }
}

/// Short, crisp taps whose strength can change from one to the next (a ramp of them reads as "getting there").
@MainActor
final class Ticker {
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)

    func prepare() { rigid.prepare() }

    func tick(_ intensity: CGFloat) {
        rigid.impactOccurred(intensity: min(1, max(0.1, intensity)))
        rigid.prepare()
    }
}
