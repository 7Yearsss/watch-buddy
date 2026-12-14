import AVFoundation
import QuartzCore
import Observation
import Speech

/// Saying it instead of typing it (docs/design/43 §7): Apple's speech recognition, on the phone only (nothing is sent
/// anywhere to be heard), the words going into the talk box as they come so they can be fixed before sending. Phones
/// that can't recognise on-device in this language don't show the button.
@MainActor
@Observable
final class VoiceInput {
    private(set) var listening = false
    /// What it has heard so far.
    private(set) var heard = ""
    /// How loud you are right now, 0…1 (about twenty times a second), so the button can breathe with your voice.
    private(set) var level = 0.0
    private var session: SpeechSession?
    /// Still wanted: let go before the microphone was up, and it is shut as soon as it is.
    private var wanted = false

    /// This phone can recognise speech in its language without the network (asked once: making a recogniser isn't free,
    /// and the island asks on every redraw).
    static let available: Bool = SFSpeechRecognizer()?.supportsOnDeviceRecognition == true

    /// Both permissions already given: it can start the moment a finger is down, without a prompt.
    static var ready: Bool {
        // asked on the press itself: once both are given (they stay given while the app runs) it's not asked again
        if granted { return true }
        granted = SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
        return granted
    }
    private static var granted = false

    /// Starts listening (asking for the microphone and speech recognition the first time); false if it can't.
    func start() async -> Bool {
        guard !listening else { return false }
        wanted = true
        guard Self.available, await Self.allowed(), wanted else { return false }
        heard = ""
        level = 0
        let s = SpeechSession(
            onText: { [weak self] text in Task { @MainActor in self?.heard = text } },
            onLevel: { [weak self] v in Task { @MainActor in self?.level = v } }
        )
        do {
            // the audio session and the engine take a moment to start: off the main thread, so the hold's panel
            // pops at once instead of waiting for them; the island's music goes quiet once the session has switched
            // (touching its players mid-switch would wait on the audio daemon)
            try await Self.onAudio {
                try s.start()
                NotificationCenter.default.post(name: WorldSound.duck, object: true)
            }
        } catch {
            Self.shut(s)
            return false
        }
        guard wanted else {
            // let go while it was starting
            Self.shut(s)
            return false
        }
        session = s
        listening = true
        return true
    }

    func stop() {
        wanted = false
        guard listening else { return }
        if let s = session { Self.shut(s) }
        session = nil
        listening = false
        level = 0
    }

    /// The audio session and engine take tens of milliseconds to start or stop, enough to catch a frame: all of it on
    /// one queue of its own, in order (a stop is done before the next start begins), never on the main thread.
    nonisolated private static let audio = DispatchQueue(label: "voice.audio", qos: .userInitiated)

    nonisolated private static func onAudio(_ work: @escaping @Sendable () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            audio.async {
                do { try work(); c.resume() } catch { c.resume(throwing: error) }
            }
        }
    }

    nonisolated private static func shut(_ s: SpeechSession) {
        audio.async {
            s.stop()
            restoreAudio()
            // the music comes back up once the session is the island's again, and the pet's voice starts afresh in it
            NotificationCenter.default.post(name: WorldSound.duck, object: false)
            Task { @MainActor in Babble.reset() }
        }
    }

    /// Off the main actor: Speech answers on a queue of its own, and a callback written in a main-actor function
    /// would be held to the main actor and stop the app when called from there (Swift 6 checks it).
    nonisolated private static func allowed() async -> Bool {
        // already allowed (every time after the first): no round trip to ask again
        if SFSpeechRecognizer.authorizationStatus() == .authorized, AVAudioApplication.shared.recordPermission == .granted { return true }
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in c.resume(returning: status == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Back to the island's own sound: quiet, mixing with whatever else plays (Babble, WorldSound).
    /// The session can still be busy the moment the microphone lets go: tried again a little later, up to three times.
    nonisolated private static func restoreAudio() {
        let session = AVAudioSession.sharedInstance()
        for attempt in 0..<3 {
            do {
                try session.setCategory(.ambient, options: .mixWithOthers)
                try session.setActive(true)
                return
            } catch {
                if attempt < 2 { Thread.sleep(forTimeInterval: 0.15) }
            }
        }
    }
}

/// The microphone, the recogniser and their buffers: owned by one VoiceInput, touched by the audio thread.
private final class SpeechSession: @unchecked Sendable {
    // made on the audio queue as it starts, not on the main thread as the finger lands
    private var engine: AVAudioEngine?
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task: SFSpeechRecognitionTask?
    private let onText: @Sendable (String) -> Void
    private let onLevel: @Sendable (Double) -> Void

    init(onText: @escaping @Sendable (String) -> Void, onLevel: @escaping @Sendable (Double) -> Void) {
        self.onText = onText
        self.onLevel = onLevel
    }

    func start() throws {
        guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition else { throw CancellationError() }
        let engine = AVAudioEngine()
        self.engine = engine
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        let audio = AVAudioSession.sharedInstance()
        // mixing, not taking over: the island's music keeps playing (WorldSound turns it down), sound stays on the speaker
        try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try audio.setActive(true, options: .notifyOthersOnDeactivation)
        let input = engine.inputNode
        nonisolated(unsafe) let request = self.request
        let onLevel = self.onLevel
        nonisolated(unsafe) var lastLevel = 0.0
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
            // loudness, in decibels mapped to 0…1 (-50 dB quiet room … -10 dB speaking up), at most every 50 ms
            let now = CACurrentMediaTime()
            guard now - lastLevel > 0.05, let ch = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            lastLevel = now
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += ch[i] * ch[i] }
            let db = 20 * log10(max(1e-7, sqrt(sum / Float(buffer.frameLength))))
            onLevel(Double(max(0, min(1, (db + 50) / 40))))
        }
        engine.prepare()
        try engine.start()
        let onText = self.onText
        let words = Transcript()
        task = recognizer.recognitionTask(with: request) { result, _ in
            guard let result else { return }
            onText(words.add(result.bestTranscription.formattedString, final: result.isFinal))
        }
    }

    func stop() {
        guard let engine else { return }
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request.endAudio()
        task?.finish()
        task = nil
    }
}

/// Everything said while held, across pauses. After a pause the recogniser starts over with a new piece (sometimes
/// marking the last one final, sometimes not): the pieces before it are kept and the new one goes after them.
private final class Transcript: @unchecked Sendable {
    private var done = ""
    private var piece = ""

    func add(_ text: String, final: Bool) -> String {
        // a new piece: the old one was final, or this one doesn't go on from it and is shorter (it started over)
        if !piece.isEmpty, !text.hasPrefix(String(piece.prefix(2))), text.count < piece.count {
            done = Self.join(done, piece)
        }
        piece = text
        if final {
            done = Self.join(done, piece)
            piece = ""
            return done
        }
        return Self.join(done, piece)
    }

    /// Two pieces of speech as one line: a comma between Chinese or Japanese ones without an end mark, a space
    /// between words.
    private static func join(_ a: String, _ b: String) -> String {
        guard let last = a.last, !b.isEmpty else { return a + b }
        if last.isPunctuation { return last.isASCII ? a + " " + b : a + b }
        let wide = last.unicodeScalars.first.map { (0x3040...0x9FFF).contains($0.value) || (0xAC00...0xD7AF).contains($0.value) } ?? false
        return wide ? a + "，" + b : a + " " + b
    }
}
