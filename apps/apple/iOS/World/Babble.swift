import AVFoundation
import Foundation

/// The pet's voice (docs/design/28): not speech but babble, the way Animal Crossing's villagers "talk" — one short,
/// high blip for each character, pitched by the character, so a line sounds like it's being said without a word being
/// readable. Made here, on the spot, from sine waves (nothing recorded, nothing licensed). The same line always
/// sounds the same; each species sits a few semitones from the others. Ambient audio: the silent switch mutes it, and
/// Settings' sound switch (and its own) turn it off.
@MainActor
enum Babble {
    static let enabledKey = "voice.enabled"
    private static let rate = 44100.0
    private static let engine = AVAudioEngine()
    private static let node = AVAudioPlayerNode()
    private static var wired = false

    static var enabled: Bool {
        let d = UserDefaults.standard
        return (d.object(forKey: Sound.enabledKey) as? Bool ?? true) && (d.object(forKey: enabledKey) as? Bool ?? true)
    }

    /// Says `text` in the voice of `seed` (the pet's species). A new line cuts the old one off. Returns how long it lasts.
    @discardableResult
    static func speak(_ text: String, seed: String, volume: Float = 0.5) -> Double {
        guard enabled, let buffer = synth(text, seed: seed), wire() else { return 0 }
        node.stop()
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: .interrupts)
        node.play()
        return Double(buffer.frameLength) / rate
    }

    /// Stops whatever it is saying (its bubble was waved away).
    static func hush() {
        guard wired else { return }
        node.stop()
    }

    /// After the microphone had the audio session: the engine is stopped, so the next line starts it afresh in the
    /// island's session (one kept running through the switch can stay silent).
    static func reset() {
        guard wired else { return }
        node.stop()
        engine.stop()
    }

    private static func wire() -> Bool {
        if !wired {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
            try? AVAudioSession.sharedInstance().setActive(true)
            guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return false }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            wired = true
        }
        if !engine.isRunning {
            do { try engine.start() } catch { return false }
        }
        return true
    }

    // MARK: making the sound

    /// A five-note scale over two octaves: whatever the letters, it stays pleasant.
    private static let scale = [0, 2, 4, 7, 9, 12, 14]
    private static let stops: Set<Character> = ["，", "、", ",", "。", "！", "？", "!", "?", "…", "～", "~", "."]
    private static let questions: Set<Character> = ["？", "?"]

    private static func hash(_ s: String) -> UInt64 {
        var h: UInt64 = 14695981039346656037
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }

    private static func synth(_ text: String, seed: String) -> AVAudioPCMBuffer? {
        let semitones = Double(Int(hash(seed) % 8) - 3)
        let base = 520.0 * pow(2, semitones / 12)
        let asks = text.last.map { questions.contains($0) } ?? false
        var samples: [Float] = []
        let letters = Array(text)
        for (i, ch) in letters.enumerated() {
            if samples.count > Int(rate * 3) { break }
            if ch.isWhitespace { samples += silence(0.06); continue }
            if stops.contains(ch) { samples += silence(ch == "，" || ch == "、" || ch == "," ? 0.09 : 0.16); continue }
            let degree = scale[Int(hash(String(ch)) % UInt64(scale.count))]
            let wide = (ch.unicodeScalars.first?.value ?? 0) > 0x2E80
            let last = asks && i >= letters.count - 2
            samples += blip(base * pow(2, Double(degree) / 12), wide ? 0.085 : 0.06, glide: last ? 0.4 : 0.1)
            samples += silence(0.014)
        }
        guard !samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (i, s) in samples.enumerated() { channel[i] = s }
        return buffer
    }

    private static func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * rate)) }

    /// One short chirp: a sine with a touch of its octave and twelfth, a quick attack, a fast fade, sliding up a little.
    private static func blip(_ frequency: Double, _ seconds: Double, glide: Double) -> [Float] {
        let n = Int(seconds * rate)
        var phase = 0.0
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let p = Double(i) / Double(n)
            phase += 2 * Double.pi * frequency * (1 + glide * p) / rate
            let envelope = min(1, Double(i) / (0.006 * rate)) * exp(-3.2 * p)
            let tone = sin(phase) + 0.4 * sin(2 * phase) + 0.15 * sin(3 * phase)
            out[i] = Float(0.3 * envelope * tone)
        }
        return out
    }
}
