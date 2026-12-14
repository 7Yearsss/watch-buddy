import AVFoundation
import Foundation

/// The small world's sounds (iOS/World/Sound, phone only): Ninja Adventure and Kenney effects (CC0), footsteps by what's
/// underfoot, a rain loop that follows the rain, and background music by Abstraction (Music Loop Bundle, CC0).
/// Music rotates through a short playlist for the time of day: a track loops until it has played about a minute
/// and a half, then crossfades into the next. Ambient audio: the silent switch mutes it and it mixes with your own
/// music. Settings' sound switch turns it all off.
@MainActor
final class WorldSound {
    enum Mood: String { case dawn, day, night, journal }

    private static let playlists: [Mood: [String]] = [
        .dawn: ["sketch-1107", "seaside", "homesteading"],
        .day: ["bird-explore", "homesteading", "bird-cute", "sketch-1120"],
        .night: ["bird-menu", "sketch-1107", "seaside"],
        // the open journal: a quieter tune of its own
        .journal: ["bird-decorate"],
    ]
    private static let musicVolume: Float = 0.32

    private var track: AVAudioPlayer?
    private var mood: Mood?
    private var position: [Mood: Int] = [:]
    private var lastTime: TimeInterval = 0
    private var played: TimeInterval = 0
    private var rainLoop: AVAudioPlayer?
    private var ready = false

    var enabled: Bool {
        #if os(watchOS)
        false  // the watch's window is silent: its sounds stay on the phone
        #else
        UserDefaults.standard.object(forKey: Sound.enabledKey) as? Bool ?? true
        #endif
    }

    /// The effects walking and the first touches use, made ready on a background queue as the world opens, so none of
    /// them is built in the middle of a frame (a footstep every 0.27 s used to hitch the camera).
    private static let common = [
        "step-water", "step-cloth-0", "step-cloth-1",
        "step-dirt-0", "step-dirt-1", "step-dirt-2", "step-dirt-3", "step-dirt-4",
        "step-grass-0", "step-grass-1", "step-grass-2", "step-grass-3", "step-grass-4",
        "hop", "pop", "tap", "rustle", "boop", "bird", "swoosh",
    ]

    init() {
        if enabled { OneShots.shared.warm(Self.common.map { "world-\($0)" }) }
        #if !os(watchOS)
        // A call, Siri or another app's audio stops the players; once it's over, the loops carry on where they were.
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init) == .ended
            guard ended else { return }
            MainActor.assumeIsolated { self?.resumeAfterInterruption() }
        }
        ducking = NotificationCenter.default.addObserver(forName: Self.duck, object: nil, queue: .main) { [weak self] note in
            let on = note.object as? Bool ?? false
            MainActor.assumeIsolated { self?.setDucked(on) }
        }
        #endif
    }

    private var interruption: NSObjectProtocol?
    private var ducking: NSObjectProtocol?

    /// Posted with `true` while the microphone listens (VoiceInput), `false` after: the music and rain fade right out
    /// and come back up. Right out, not just down: listening switches the session to one the silent switch doesn't
    /// mute, so on a silenced phone a quieter tune would suddenly be heard while everything else stays silent.
    nonisolated static let duck = Notification.Name("world.sound.duck")
    private var ducked = false

    private func setDucked(_ on: Bool) {
        guard on != ducked else { return }
        ducked = on
        // Off the main thread: this comes while the microphone switches the audio session, and a player call then
        // waits on the audio daemon long enough to drop the talk button's frames.
        let players = Players(track: track, rain: rainLoop)
        let volume = on ? 0 : Self.musicVolume
        Self.mixer.async {
            if let t = players.track {
                if !t.isPlaying { t.play() }
                t.setVolume(volume, fadeDuration: on ? 0.25 : 0.8)
            }
            if let r = players.rain {
                if !r.isPlaying { r.play() }
                // back up with the rain itself (rain() sets it every frame)
                if on { r.setVolume(0, fadeDuration: 0.25) }
            }
        }
        // back from the microphone: the effects get fresh players, made in the island's own session again
        if !on, enabled { OneShots.shared.renew(Self.common.map { "world-\($0)" }) }
    }

    /// The loops, handed to `mixer` (only touched there while ducking).
    private struct Players: @unchecked Sendable { let track: AVAudioPlayer?; let rain: AVAudioPlayer? }
    nonisolated private static let mixer = DispatchQueue(label: "world.sound.mixer", qos: .userInitiated)

    private func resumeAfterInterruption() {
        #if !os(watchOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        if let track, !track.isPlaying { track.play() }
        if let rainLoop, !rainLoop.isPlaying { rainLoop.play() }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        _ = OneShots.session
    }

    private func player(_ file: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.enableRate = true
        p.prepareToPlay()
        return p
    }

    /// A one-shot effect; several of the same can overlap. Played off the main thread: starting a player is a call
    /// to the audio daemon, and making one reads and decodes a file, neither of which may sit inside a frame.
    func play(_ name: String, volume: Float = 0.5, rate: Float = 1) {
        guard enabled else { return }
        OneShots.shared.play("world-\(name)", volume: volume, rate: rate * Float.random(in: 0.96...1.04))
    }

    // MARK: the recurring ones

    func step(_ ground: WorldMap.Ground) {
        switch ground {
        case .water: play("step-water", volume: 0.18, rate: Float.random(in: 0.9...1.2))
        case .cloth: play("step-cloth-\(Int.random(in: 0...1))", volume: 0.18, rate: Float.random(in: 1.15...1.35))
        case .dirt: play("step-dirt-\(Int.random(in: 0...4))", volume: 0.18, rate: Float.random(in: 1.15...1.35))
        case .grass: play("step-grass-\(Int.random(in: 0...4))", volume: 0.22, rate: Float.random(in: 1.15...1.35))
        }
    }

    func bird() { play("bird", volume: Float.random(in: 0.12...0.2), rate: Float.random(in: 0.9...1.2)) }

    /// The rain loop, as loud as it's raining (0…1).
    func rain(_ level: Double) {
        guard enabled, level > 0.01 else {
            rainLoop?.stop()
            rainLoop = nil
            return
        }
        if rainLoop == nil {
            prepare()
            rainLoop = player("world-rain")
            rainLoop?.numberOfLoops = -1
            rainLoop?.volume = 0
            rainLoop?.play()
        }
        rainLoop?.volume = ducked ? 0 : Float(level * 0.35)
    }

    // MARK: music

    /// Plays the playlist for `mood`, or fades out (nil). Call every frame: it also rotates the tracks.
    func music(_ next: Mood?) {
        let next = enabled ? next : nil
        if next != mood {
            mood = next
            if let next { start(next) } else { fadeOut() }
            return
        }
        // a wrap of the loop counts as one more play-through
        guard let m = track, let mood else { return }
        if m.currentTime + 0.05 < lastTime {
            played += m.duration
            if played >= 90, let list = Self.playlists[mood], list.count > 1 {
                position[mood] = ((position[mood] ?? 0) + 1) % list.count
                start(mood)
                return
            }
        }
        lastTime = m.currentTime
    }

    private func start(_ mood: Mood) {
        guard let list = Self.playlists[mood] else { return }
        prepare()
        fadeOut()
        let name = list[(position[mood] ?? 0) % list.count]
        guard let p = player("world-music-\(name)") else { return }
        p.numberOfLoops = -1
        p.volume = 0
        p.play()
        p.setVolume(ducked ? 0 : Self.musicVolume, fadeDuration: 1.4)
        track = p
        lastTime = 0
        played = 0
    }

    private func fadeOut() {
        guard let old = track else { return }
        track = nil
        old.setVolume(0, fadeDuration: 0.9)
        Task { try? await Task.sleep(for: .seconds(1)); old.stop() }
    }

    /// Everything off at once (the app went to the background).
    func stopAll() {
        track?.stop()
        track = nil
        mood = nil
        rainLoop?.stop()
        rainLoop = nil
    }
}

/// The one-shot effects' players, made and started on their own queue (only that queue touches `pools`). One shared
/// set for the whole app, so the world, a friend's island and the journal reuse the same ready players.
private final class OneShots: @unchecked Sendable {
    static let shared = OneShots()
    private let queue = DispatchQueue(label: "world.sound.oneshots", qos: .userInitiated)
    private var pools: [String: [AVAudioPlayer]] = [:]

    /// The ambient session (the silent switch mutes it, your own music keeps playing), set up once.
    static let session: Void = {
        #if !os(watchOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }()

    /// Makes one ready player for each of `files` that has none yet.
    func warm(_ files: [String]) {
        queue.async { [self] in
            _ = Self.session
            for file in files where pools[file] == nil {
                if let p = Self.make(file) { pools[file] = [p] }
            }
        }
    }

    /// Drops every player and warms `files` again: after the microphone had the session, players made before it can
    /// stay silent.
    func renew(_ files: [String]) {
        queue.async { [self] in
            for p in pools.values.joined() where p.isPlaying { p.stop() }
            pools = [:]
        }
        warm(files)
    }

    func play(_ file: String, volume: Float, rate: Float) {
        queue.async { [self] in
            _ = Self.session
            var pool = pools[file] ?? []
            let p: AVAudioPlayer
            if let free = pool.first(where: { !$0.isPlaying }) {
                p = free
            } else if pool.count < 4, let made = Self.make(file) {
                p = made
                pool.append(made)
                pools[file] = pool
            } else if let oldest = pool.first {
                p = oldest
            } else { return }
            p.volume = volume
            p.rate = rate
            p.currentTime = 0
            // one that won't start (the session changed under it) is made again once
            if !p.play(), let fresh = Self.make(file) {
                pools[file] = (pools[file] ?? []).filter { $0 !== p } + [fresh]
                fresh.volume = volume
                fresh.rate = rate
                fresh.play()
            }
        }
    }

    private static func make(_ file: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.enableRate = true
        p.prepareToPlay()
        return p
    }
}
