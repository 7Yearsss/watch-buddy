import AVFoundation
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
    private var session: SpeechSession?
    /// Still wanted: let go before the microphone was up, and it is shut as soon as it is.
    private var wanted = false

    /// This phone can recognise speech in its language without the network (asked once: making a recogniser isn't free,
    /// and the island asks on every redraw).
    static let available: Bool = SFSpeechRecognizer()?.supportsOnDeviceRecognition == true

    /// Both permissions already given: it can start the moment a finger is down, without a prompt.
    static var ready: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    /// Starts listening (asking for the microphone and speech recognition the first time); false if it can't.
    func start() async -> Bool {
        guard !listening else { return false }
        wanted = true
        guard Self.available, await Self.allowed(), wanted else { return false }
        heard = ""
        let s = SpeechSession { [weak self] text in
            Task { @MainActor in self?.heard = text }
        }
        // Ducks the island's music now, so it's already quieter as the microphone opens.
        NotificationCenter.default.post(name: WorldSound.duck, object: true)
        do {
            // the audio session and the engine take a moment to start: off the main thread, so the hold's panel
            // pops at once instead of waiting for them
            try await Task.detached(priority: .userInitiated) { try s.start() }.value
        } catch {
            NotificationCenter.default.post(name: WorldSound.duck, object: false)
            s.stop()
            Self.restoreAudio()
            return false
        }
        guard wanted else {
            // let go while it was starting
            s.stop()
            Self.restoreAudio()
            NotificationCenter.default.post(name: WorldSound.duck, object: false)
            return false
        }
        session = s
        listening = true
        return true
    }

    func stop() {
        wanted = false
        guard listening else { return }
        session?.stop()
        session = nil
        listening = false
        Self.restoreAudio()
        NotificationCenter.default.post(name: WorldSound.duck, object: false)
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
    private static func restoreAudio() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}

/// The microphone, the recogniser and their buffers: owned by one VoiceInput, touched by the audio thread.
private final class SpeechSession: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private let recognizer = SFSpeechRecognizer()
    private var task: SFSpeechRecognitionTask?
    private let onText: @Sendable (String) -> Void

    init(onText: @escaping @Sendable (String) -> Void) {
        self.onText = onText
    }

    func start() throws {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else { throw CancellationError() }
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        let audio = AVAudioSession.sharedInstance()
        // mixing, not taking over: the island's music keeps playing (WorldSound turns it down), sound stays on the speaker
        try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try audio.setActive(true, options: .notifyOthersOnDeactivation)
        let input = engine.inputNode
        nonisolated(unsafe) let request = self.request
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        try engine.start()
        let onText = self.onText
        task = recognizer.recognitionTask(with: request) { result, _ in
            if let result { onText(result.bestTranscription.formattedString) }
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request.endAudio()
        task?.finish()
        task = nil
    }
}
