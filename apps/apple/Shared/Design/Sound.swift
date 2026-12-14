import AVFoundation
import SwiftUI

/// Small sound effects for the big moments (Kenney's CC0 packs, Shared/Sounds, licences alongside). They play as
/// "ambient" audio: the ring/silent switch mutes them and they mix with whatever music is playing, and Settings can
/// turn them off. Short and quiet on purpose; the haptics carry most of the feel.
enum Sound: String, CaseIterable {
    case tap, select, hit, crit, dodge, crack, reveal, star, win, soft, chest
    /// Stroking the pet: a low, dull "mm" (made for it, no licence needed) instead of the interface click.
    case pat
    /// The moves' own sounds (docs/design/50; 80 CC0 RPG SFX and 50 CC0 Sci-Fi SFX by rubberduck, OpenGameArt).
    case fxFire = "fx-fire", fxWater = "fx-water", fxWind = "fx-wind", fxSpell = "fx-spell", fxZap = "fx-zap"
    case fxSlash = "fx-slash", fxRock = "fx-rock"

    static let enabledKey = "sound.on"

    @MainActor
    func play(volume: Float = 0.6) {
        guard UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true else { return }
        SoundBank.shared.play(self, volume: volume)
    }
}

@MainActor
private final class SoundBank {
    static let shared = SoundBank()
    private var players: [Sound: AVAudioPlayer] = [:]
    private var ready = false

    func play(_ sound: Sound, volume: Float) {
        if !ready {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
            #endif
            ready = true
        }
        if players[sound] == nil, let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "m4a") {
            players[sound] = try? AVAudioPlayer(contentsOf: url)
            players[sound]?.prepareToPlay()
        }
        guard let p = players[sound] else { return }
        p.volume = volume
        p.currentTime = 0
        // a player that won't start (the microphone had the session in between) is made again once
        if !p.play(), let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "m4a"), let fresh = try? AVAudioPlayer(contentsOf: url) {
            players[sound] = fresh
            fresh.volume = volume
            fresh.play()
        }
    }
}

extension View {
    /// Plays `sound` whenever `trigger` changes (like sensoryFeedback, for the ear).
    func sound<T: Equatable>(_ sound: Sound, trigger: T, volume: Float = 0.6) -> some View {
        onChange(of: trigger) { sound.play(volume: volume) }
    }
}
