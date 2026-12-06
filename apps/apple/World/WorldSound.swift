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

    private var pools: [String: [AVAudioPlayer]] = [:]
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

    private func prepare() {
        guard !ready else { return }
        ready = true
        #if !os(watchOS)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    private func player(_ file: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: file, withExtension: "m4a"), let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.enableRate = true
        p.prepareToPlay()
        return p
    }

    /// A one-shot effect; several of the same can overlap.
    func play(_ name: String, volume: Float = 0.5, rate: Float = 1) {
        guard enabled else { return }
        prepare()
        let file = "world-\(name)"
        var pool = pools[file] ?? []
        let p: AVAudioPlayer
        if let free = pool.first(where: { !$0.isPlaying }) {
            p = free
        } else if pool.count < 4, let made = player(file) {
            p = made
            pool.append(made)
            pools[file] = pool
        } else if let oldest = pool.first {
            p = oldest
        } else { return }
        p.volume = volume
        p.rate = rate * Float.random(in: 0.96...1.04)
        p.currentTime = 0
        p.play()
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
        rainLoop?.volume = Float(level * 0.35)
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
        p.setVolume(Self.musicVolume, fadeDuration: 1.4)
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
