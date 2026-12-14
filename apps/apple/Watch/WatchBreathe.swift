import HealthKit
import PulselingKit
import SwiftUI
import WatchKit

/// One minute of breathing with the pet (docs/design/39 §4.3): six breaths, in for four seconds and out for six; the
/// pet swells and settles with them, a tap on the wrist at each turn. Finished, it's written to Health as a mindful
/// minute (which lights the stone lantern). Stopped, or the wrist dropped, nothing is written.
struct BreathePage: View {
    let look: PetFigure.Look

    enum Phase: Equatable { case idle, breathing(inhale: Bool, left: Int), done }

    @State private var phase: Phase = .idle
    @State private var full = false
    @State private var run: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    static let inhale = 4.0, exhale = 6.0, breaths = 6

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(full ? 0.32 : 0.12))
                    .scaleEffect(reduceMotion ? 1 : (full ? 1.1 : 0.7))
                    .frame(width: 96, height: 96)
                PetFigure(look: look, size: 62, action: phase == .done ? .happy : .idle)
                    .scaleEffect(reduceMotion ? 1 : (full ? 1.14 : 0.9))
            }
            .frame(height: 104)
            label
                .font(.headline)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.3), value: phase)
        }
        .contentShape(Rectangle())
        .onTapGesture { if case .breathing = phase { stop() } }
        .onChange(of: scenePhase) { _, p in if p != .active, case .breathing = phase { stop() } }
        .onDisappear { if case .breathing = phase { stop() } }
    }

    @ViewBuilder private var label: some View {
        switch phase {
        case .idle:
            Button(action: start) {
                HStack(spacing: 4) {
                    Image(systemName: "wind")
                    Text("呼吸 · 1 分")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accent)
            .padding(.horizontal, 10)
        case let .breathing(inhale, left):
            HStack(spacing: 6) {
                Text(inhale ? "吸" : "呼")
                Text(verbatim: "\(left)").foregroundStyle(.secondary).monospacedDigit()
            }
        case .done:
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.good)
                Text("正念 +1 分").monospacedDigit()
            }
        }
    }

    private func start() {
        run?.cancel()
        run = Task { @MainActor in
            // The one permission, asked before the first breath rather than after the last.
            await Mindful.ask()
            if Task.isCancelled { return }
            let begin = Date.now
            for i in 0..<Self.breaths {
                let left = Self.breaths - i
                phase = .breathing(inhale: true, left: left)
                WKInterfaceDevice.current().play(.directionUp)
                withAnimation(.easeInOut(duration: Self.inhale)) { full = true }
                try? await Task.sleep(for: .seconds(Self.inhale))
                if Task.isCancelled { return }
                phase = .breathing(inhale: false, left: left)
                WKInterfaceDevice.current().play(.directionDown)
                withAnimation(.easeInOut(duration: Self.exhale)) { full = false }
                try? await Task.sleep(for: .seconds(Self.exhale))
                if Task.isCancelled { return }
            }
            WKInterfaceDevice.current().play(.success)
            phase = .done
            await Mindful.save(from: begin, to: .now)
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { phase = .idle }
        }
    }

    private func stop() {
        run?.cancel()
        run = nil
        withAnimation(.smooth(duration: 0.4)) { full = false }
        phase = .idle
    }
}

/// Writes the breath to Health as a mindful session; that one permission is asked before the first breath.
enum Mindful {
    private static let store = HKHealthStore()

    private static let type = HKCategoryType(.mindfulSession)

    static func ask() async {
        guard HKHealthStore.isHealthDataAvailable(), store.authorizationStatus(for: type) == .notDetermined else { return }
        try? await store.requestAuthorization(toShare: [type], read: [])
    }

    static func save(from start: Date, to end: Date) async {
        guard HKHealthStore.isHealthDataAvailable(), store.authorizationStatus(for: type) == .sharingAuthorized else { return }
        let sample = HKCategorySample(type: type, value: HKCategoryValue.notApplicable.rawValue, start: start, end: end)
        try? await store.save(sample)
    }
}
