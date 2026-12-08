import Foundation
import ImageIO
import PulselingKit
import SwiftUI
#if canImport(Pow)
import Pow
#endif

/// The pet and the wild monsters in the prototype's own pixel art (apps/web/src/sprites.ts), exported as sprite
/// sheets into Shared/Sprites: one PNG per look and action, 48×48 frames side by side. Played frame by frame like the
/// watch's pixel screen (docs/design/07 §0.2); a still frame when Reduce Motion is on.
struct PetFigure: View {
    enum Look: Equatable {
        case egg(String)
        /// `variant` names the adult's sheets: its form ("capybara"), or for older data its path ("flying"), which
        /// draws that path's first form (`PetFigure.adultKey`).
        case pet(starter: String, stage: String, variant: String?, shiny: Bool)
        case wild(id: String, caught: Bool)
    }

    /// Frame counts come from the art spec (apps/web/src/sprites.ts ACTION_FRAMES).
    enum Action: String {
        case idle, happy, sleep, talk, attack, hit, bored, sleepy
        var frames: Int {
            switch self {
            case .idle, .happy: 4
            case .attack: 3
            case .sleep, .talk, .hit, .bored, .sleepy: 2
            }
        }
        var fps: Double {
            switch self {
            case .sleep: 1.5
            case .sleepy, .bored: 2
            case .attack, .hit: 8
            default: 4
            }
        }
    }

    let look: Look
    var size: CGFloat = 120
    var action: Action = .idle
    /// A form not reached yet: drawn as its shadow.
    var dim = false

    var body: some View {
        SpriteAnimation(sheet: sheet, frames: frames, fps: isPet || wildActs ? action.fps : 4, size: size)
            .modifier(Silhouette(on: dim || look == .wild(id: wildID, caught: false)))
            .overlay(alignment: .topTrailing) {
                if case .pet(_, _, _, true) = look {
                    Image(systemName: "sparkles").font(.system(size: size * 0.16)).foregroundStyle(.yellow)
                }
            }
            .accessibilityHidden(true)
    }

    private var wildID: String {
        if case .wild(let id, _) = look { return id }
        return ""
    }

    private var sheet: String {
        switch look {
        case .egg(let type): "egg-\(type)"
        case .pet(let starter, let stage, let variant, _):
            stage == "adult" ? "pet-\(starter)-adult-\(Self.adultKey(variant))-\(action.rawValue)" : "pet-\(starter)-\(stage)-\(action.rawValue)"
        case .wild(let id, _): wildActs ? "wild-\(id)-\(action.rawValue)" : "wild-\(id)"
        }
    }

    /// A wild sheet with this action drawn too (the bosses' attacks); otherwise wild ones only idle.
    private var wildActs: Bool {
        guard case .wild(let id, _) = look, action != .idle else { return false }
        return SpriteSheets.has("wild-\(id)-\(action.rawValue)")
    }

    /// Each path's first form (packages/engine/src/forms.ts ADULT_FORMS): what an adult looks like when only its path
    /// is known.
    nonisolated static let firstForm = ["pure": "leafcat", "flying": "tit", "fighting": "bear", "ground": "rhino", "dragon": "tidedragon",
                            "electric": "voltfox", "shadow": "shadewolf"]
    /// The adult sheets' name part for a form or a path.
    nonisolated static func adultKey(_ formOrPath: String?) -> String {
        guard let v = formOrPath else { return "leafcat" }
        return firstForm[v] ?? v
    }

    private var isPet: Bool {
        if case .pet = look { return true }
        return false
    }

    private var frames: Int { isPet || wildActs ? action.frames : 4 }
}

extension PetFigure.Look {
    /// A weekly boss's type (`.wild(id: "boss-fire")` → "fire").
    var bossType: String? {
        guard case .wild(let id, _) = self, id.hasPrefix("boss-") else { return nil }
        return String(id.dropFirst(5))
    }

    init(_ d: PetDisplay) {
        self = .pet(starter: d.starter.rawValue, stage: d.stage.rawValue, variant: d.adultForm ?? d.adultVariant, shiny: d.shiny)
    }
}

/// Seen-but-not-caught: a flat shadow of the monster.
private struct Silhouette: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.colorMultiply(.black).opacity(0.28)
        } else {
            content
        }
    }
}

/// Steps through a horizontal sprite sheet at a fixed rate, crisp pixels (no smoothing).
struct SpriteAnimation: View {
    let sheet: String
    let frames: Int
    var fps: Double = 4
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1 / fps)) { context in
            let frame = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * fps) % max(1, frames)
            if let image = SpriteSheets.frame(sheet, index: frame, of: frames) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: size, height: size)
            } else {
                Color.clear.frame(width: size, height: size)
            }
        }
    }
}

/// Loads each sheet once and cuts frames out of it.
@MainActor
enum SpriteSheets {
    private static var sheets: [String: CGImage] = [:]
    private static var frames: [String: CGImage] = [:]

    static func frame(_ name: String, index: Int, of count: Int) -> CGImage? {
        let key = "\(name)#\(index)"
        if let cached = frames[key] { return cached }
        guard let sheet = load(name) else { return nil }
        let w = sheet.width / max(1, count)
        let cut = sheet.cropping(to: CGRect(x: w * index, y: 0, width: w, height: sheet.height))
        frames[key] = cut
        return cut
    }

    static func has(_ name: String) -> Bool { load(name) != nil }

    private static func load(_ name: String) -> CGImage? {
        if let cached = sheets[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        sheets[name] = image
        return image
    }
}

/// The pet as something you can touch (design board "交互反馈"): a soft shadow under its feet; a tap makes it happy
/// with a little burst of hearts; press and hold to stroke it — it stays happy, hearts keep rising and the phone
/// purrs with light taps — and when you let go it gives a little jump.
struct LivePet: View {
    let look: PetFigure.Look
    var size: CGFloat = 150
    /// What it's doing when you're not touching it (its mood: idle, sleepy, bored, asleep, happy).
    var mood: PetFigure.Action = .idle
    /// Jumps up to greet you when it appears.
    var greet = false
    /// Idle moves it has learned (stretch, hop, spin, wave, dance): now and then, left alone, it does one.
    var moves: [String] = []
    /// Bumped from outside (the phone shaken): it spins itself dizzy.
    var shaken = 0
    /// Bumped from outside (a screenshot taken): it beams and waves for the camera.
    var posed = 0
    /// Held a while, the purring turns into a heartbeat at this rate (yours, resting): the phone thumps lub-dub
    /// and it swells in time. Nil: it just purrs.
    var heartRate: Double?
    /// A move to show off as soon as it appears (just learned).
    var showOff: String?
    @State private var happy = false
    @State private var sx: CGFloat = 1
    @State private var sy: CGFloat = 1
    @State private var tilt: Double = 0
    @State private var spin: Double = 0
    @State private var dx: CGFloat = 0
    @State private var dy: CGFloat = 0
    @State private var stroking = false
    @State private var hearts = 0
    @State private var purr = 0
    @State private var hop = false
    /// Recent taps, for the secret: tap it fast enough and it spins itself dizzy.
    @State private var taps: [Date] = []
    @State private var dizzy = 0
    @State private var lub = 0
    @State private var dub = 0
    @State private var beat = false
    /// A move (learned or a little idle fidget) is playing on sx/sy/tilt/dx/dy: others wait their turn.
    @State private var performing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            PetFigure(look: look, size: size, action: happy || stroking ? .happy : mood)
                .scaleEffect(stroking ? 1.04 : 1, anchor: .bottom)
                .scaleEffect(beat ? 1.035 : 1, anchor: .bottom)
                .scaleEffect(x: sx, y: sy, anchor: .bottom)
                .rotationEffect(.degrees(tilt), anchor: .bottom)
                .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0))
                .offset(x: dx, y: dy)
                .offset(y: hop ? -size * 0.08 : 0)
                .background(alignment: .bottom) {
                    Ellipse()
                        .fill(.black.opacity(0.14))
                        .frame(width: size * 0.5, height: size * 0.07)
                        .blur(radius: 2)
                        .offset(y: -size * 0.06)
                }
            heartEffects(on: Color.clear.frame(width: size, height: size * 0.6).offset(y: -size * 0.15))
            if dizzy > 0 {
                Particles(style: .sparkles([.yellow, .white]), trigger: dizzy)
                    .frame(width: size * 1.3, height: size)
                    .allowsHitTesting(false)
            }
        }
        .sensoryFeedback(.warning, trigger: dizzy)
        .onChange(of: shaken) { spinDizzy() }
        .onChange(of: posed) {
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { happy = true }
            Task {
                if !reduceMotion { await perform("wave") }
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.smooth) { happy = false }
            }
        }
        .contentShape(.rect)
        .onTapGesture { tap() }
        .onLongPressGesture(minimumDuration: 0.35, maximumDistance: 60) {
            withAnimation(.spring(duration: 0.3, bounce: 0.3)) { stroking = true }
            Task { await purring() }
        } onPressingChanged: { pressing in
            if !pressing && stroking { release() }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: hearts)
        .sound(.pat, trigger: hearts, volume: 0.5)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.45), trigger: purr)
        .sensoryFeedback(.impact(weight: .heavy, intensity: 0.9), trigger: lub)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.5), trigger: dub)
        .accessibilityElement()
        .accessibilityLabel(Text("摸摸它"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap() }
        .accessibilityAction(named: Text("摸摸它")) { strokeBriefly() }
        .task {
            guard greet else { return }
            try? await Task.sleep(for: .milliseconds(350))
            tap()
            withAnimation(.spring(duration: 0.28, bounce: 0.5)) { hop = true }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.spring(duration: 0.4, bounce: 0.4)) { hop = false }
        }
        .task {
            guard let showOff, !reduceMotion else { return }
            try? await Task.sleep(for: .milliseconds(700))
            await perform(showOff)
        }
        .task(id: moves) {
            // Left alone, every so often it does one of the moves it has learned.
            guard !moves.isEmpty, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 12...22)))
                guard !stroking, !happy, !performing, mood != .sleep, let move = moves.randomElement() else { continue }
                await perform(move)
            }
        }
        .task(id: mood) {
            // Every pet, learned moves or not, fidgets a little when left alone: blinks, glances around, yawns
            // when sleepy, bounces when happy. Small and rare; skipped while you're touching it or a move plays.
            guard !reduceMotion, mood != .sleep else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 8...15)))
                guard !Task.isCancelled, !stroking, !happy, !performing, !beat else { continue }
                await fidget()
            }
        }
        .task {
            // Demo recordings: pet it every few seconds so the reaction shows up on video.
            guard UserDefaults.standard.bool(forKey: "autoTap") else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                tap()
            }
        }
    }

    /// A tap sprays a handful of hearts; stroking sends one up with every purr (Pow's spray and rise on the phone,
    /// our own particles on the watch).
    @ViewBuilder
    private func heartEffects(on anchor: some View) -> some View {
        #if canImport(Pow)
        anchor
            .changeEffect(.spray(origin: .top) { Image(systemName: "heart.fill").foregroundStyle(.pink) }, value: hearts, isEnabled: !reduceMotion)
            .changeEffect(.rise(origin: .top) { Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink.opacity(0.85)) }, value: purr, isEnabled: !reduceMotion && stroking)
            .allowsHitTesting(false)
        #else
        ZStack {
            HeartBurst(trigger: hearts)
            HeartBurst(trigger: purr, count: 2)
        }
        .frame(width: size * 1.4, height: size * 1.4)
        .allowsHitTesting(false)
        #endif
    }

    /// One learned move, played with springs on the sprite (no new frames needed).
    private func perform(_ move: String) async {
        performing = true
        defer { performing = false }
        let s = { (seconds: Double) in try? await Task.sleep(for: .seconds(seconds)) }
        switch move {
        case "stretch":
            withAnimation(.spring(duration: 0.5, bounce: 0.2)) { sx = 0.92; sy = 1.12 }
            await s(0.6)
            withAnimation(.spring(duration: 0.5, bounce: 0.5)) { sx = 1; sy = 1 }
        case "hop":
            for _ in 0..<2 {
                withAnimation(.spring(duration: 0.22, bounce: 0.3)) { dy = -size * 0.14; sy = 1.05 }
                await s(0.22)
                withAnimation(.spring(duration: 0.3, bounce: 0.5)) { dy = 0; sy = 1 }
                await s(0.3)
            }
        case "spin":
            withAnimation(.easeInOut(duration: 0.7)) { spin += 360 }
            await s(0.75)
        case "wave":
            for angle in [-8.0, 8, -6, 6, 0] {
                withAnimation(.spring(duration: 0.18, bounce: 0.3)) { tilt = angle }
                await s(0.18)
            }
        default: // dance
            for (i, x) in [-0.08, 0.08, -0.08, 0.08, 0].enumerated() {
                withAnimation(.spring(duration: 0.2, bounce: 0.4)) { dx = size * x; dy = i % 2 == 0 ? -size * 0.06 : 0; tilt = x * 60 }
                await s(0.22)
            }
            withAnimation(.spring(duration: 0.3)) { dx = 0; dy = 0; tilt = 0 }
        }
    }

    /// A small built-in idle fidget (no learned move needed): a blink-like squash, a glance to one side, a yawn
    /// when sleepy, a bounce when happy. Always ends back at rest, even if cancelled midway.
    private func fidget() async {
        performing = true
        defer { performing = false }
        let s = { (seconds: Double) in try? await Task.sleep(for: .seconds(seconds)) }
        var options = ["blink", "blink", "glance"]
        if mood == .sleepy { options += ["yawn", "yawn"] }
        if mood == .happy { options += ["bounce", "bounce"] }
        switch options.randomElement() ?? "blink" {
        case "glance":
            let side: Double = Bool.random() ? 1 : -1
            withAnimation(.spring(duration: 0.35, bounce: 0.2)) { dx = size * 0.025 * CGFloat(side); tilt = 4 * side }
            await s(Double.random(in: 0.7...1.1))
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { dx = 0; tilt = 0 }
            await s(0.45)
        case "yawn":
            withAnimation(.easeInOut(duration: 0.7)) { sx = 0.95; sy = 1.07; tilt = -2 }
            await s(0.9)
            withAnimation(.easeInOut(duration: 0.6)) { sx = 1.03; sy = 0.97; tilt = 0 }
            await s(0.6)
            withAnimation(.spring(duration: 0.5, bounce: 0.2)) { sx = 1; sy = 1 }
            await s(0.5)
        case "bounce":
            withAnimation(.spring(duration: 0.2, bounce: 0.3)) { dy = -size * 0.04; sy = 1.03 }
            await s(0.2)
            withAnimation(.spring(duration: 0.3, bounce: 0.5)) { dy = 0; sy = 1 }
            await s(0.3)
        default: // blink
            withAnimation(.easeOut(duration: 0.08)) { sx = 1.03; sy = 0.94 }
            await s(0.09)
            withAnimation(.spring(duration: 0.25, bounce: 0.3)) { sx = 1; sy = 1 }
            await s(0.25)
        }
    }

    /// The VoiceOver way to stroke it (holding isn't possible there): it's stroked for a few seconds — purring,
    /// then the heartbeat if we have one — and let go with the same little jump.
    private func strokeBriefly() {
        guard !stroking else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { stroking = true }
        Task { await purring() }
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            if stroking { release() }
        }
    }

    private func tap() {
        happy = true
        hearts += 1
        let now = Date.now
        taps = taps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        if taps.count >= 7 {
            taps = []
            spinDizzy()
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            happy = false
        }
    }

    private func spinDizzy() {
        guard !reduceMotion else { return }
        dizzy += 1
        withAnimation(.easeInOut(duration: 0.9)) { spin += 720 }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            for t in [9.0, -8, 6, -4, 2, 0] {
                withAnimation(.easeInOut(duration: 0.16)) { tilt = t }
                try? await Task.sleep(for: .milliseconds(160))
            }
        }
    }

    private func purring() async {
        var n = 0
        while stroking && !Task.isCancelled {
            n += 1
            // After a few seconds of holding, it calms down and you feel its heart (beating with yours).
            if n > 7, let bpm = heartRate {
                let period = 60 / min(max(bpm, 40), 120)
                lub += 1
                purr += 1
                if !reduceMotion { withAnimation(.easeOut(duration: 0.1)) { beat = true } }
                try? await Task.sleep(for: .milliseconds(150))
                guard stroking else { break }
                dub += 1
                if !reduceMotion { withAnimation(.easeInOut(duration: 0.35)) { beat = false } }
                try? await Task.sleep(for: .seconds(max(0.3, period - 0.15)))
            } else {
                purr += 1
                try? await Task.sleep(for: .milliseconds(380))
            }
        }
        beat = false
    }

    private func release() {
        withAnimation(.smooth(duration: 0.25)) { stroking = false }
        hearts += 1
        withAnimation(.spring(duration: 0.28, bounce: 0.5)) { hop = true }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.spring(duration: 0.4, bounce: 0.4)) { hop = false }
        }
    }
}
