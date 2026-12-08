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

    /// This phone can recognise speech in its language without the network.
    static var available: Bool { SFSpeechRecognizer()?.supportsOnDeviceRecognition == true }

    /// Starts listening (asking for the microphone and speech recognition the first time); false if it can't.
    func start() async -> Bool {
        guard !listening, Self.available, await Self.allowed() else { return false }
        heard = ""
        let s = SpeechSession { [weak self] text in
            Task { @MainActor in self?.heard = text }
        }
        do {
            try s.start()
        } catch {
            s.stop()
            Self.restoreAudio()
            return false
        }
        session = s
        listening = true
        return true
    }

    func stop() {
        guard listening else { return }
        session?.stop()
        session = nil
        listening = false
        Self.restoreAudio()
    }

    /// Off the main actor: Speech answers on a queue of its own, and a callback written in a main-actor function
    /// would be held to the main actor and stop the app when called from there (Swift 6 checks it).
    nonisolated private static func allowed() async -> Bool {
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
        try audio.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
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
