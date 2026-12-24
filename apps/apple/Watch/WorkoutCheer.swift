import HealthKit
import PulselingKit
import SwiftUI
import UserNotifications
import WatchKit

/// The pet cheers when a workout ends (docs/design/11, 手表 App, "运动结束"). The watch hears about new workouts from
/// HealthKit; if the app is open the cheer plays right there, otherwise a notification brings you to it. Each workout
/// is cheered once.
@MainActor
final class WorkoutWatcher {
    static let shared = WorkoutWatcher()

    /// The app is open and a workout just ended.
    var onFinished: ((WorkoutCheer.Info) -> Void)?

    private let store = HKHealthStore()
    private let workouts = HKObjectType.workoutType()
    /// A workout that ended longer ago than this isn't news any more.
    private let fresh: TimeInterval = 20 * 60
    private var observing = false

    func requestAccess() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await store.requestAuthorization(toShare: [], read: HealthReader.readTypes.union([workouts, HKQuantityType(.stepCount), HKQuantityType(.restingHeartRate)]))
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Wakes the app (in the background too) whenever a workout is saved.
    func startObserving() {
        guard HKHealthStore.isHealthDataAvailable(), !observing else { return }
        observing = true
        let query = HKObserverQuery(sampleType: workouts, predicate: nil) { _, completion, error in
            completion()
            guard error == nil else { return }
            Task { @MainActor in await WorkoutWatcher.shared.workoutSaved() }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: workouts, frequency: .immediate) { _, _ in }
    }

    /// The newest workout if it ended in the last 20 minutes and hasn't been cheered yet; marks it cheered.
    func recentlyFinished() async -> WorkoutCheer.Info? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let since = Date.now.addingTimeInterval(-fresh)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: since, end: nil))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        guard let workout = try? await descriptor.result(for: store).first, workout.endDate >= since else { return nil }
        let id = workout.uuid.uuidString
        guard UserDefaults.standard.string(forKey: "cheeredWorkout") != id else { return nil }
        UserDefaults.standard.set(id, forKey: "cheeredWorkout")
        return WorkoutCheer.Info(kind: .init(workout.workoutActivityType), minutes: max(1, Int((workout.duration / 60).rounded())))
    }

    /// Your latest resting heart rate (the last week), for the heartbeat you feel holding the pet.
    func restingHeartRate() async -> Double? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.restingHeartRate), predicate: HKQuery.predicateForSamples(withStart: .now.addingTimeInterval(-7 * 86400), end: nil))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        return try? await descriptor.result(for: store).first?.quantity.doubleValue(for: .count().unitDivided(by: .minute()))
    }

    private func workoutSaved() async {
        guard let info = await recentlyFinished() else { return }
        if WKApplication.shared().applicationState == .active, let onFinished {
            onFinished(info)
        } else {
            let content = UNMutableNotificationContent()
            content.title = info.title
            content.body = String(localized: "\(info.minutes) 分钟，它全看见了，快来看看它")
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "workout", content: content, trigger: nil))
        }
    }
}

/// Full screen for a moment: the pet jumps in a burst of confetti and says what you just did.
struct WorkoutCheer: View {
    struct Info: Equatable, Sendable {
        enum Kind: Sendable { case run, walk, ride, swim, other }
        let kind: Kind
        let minutes: Int

        var title: String {
            switch kind {
            case .run: String(localized: "跑完啦！")
            case .walk: String(localized: "走完啦！")
            case .ride: String(localized: "骑完啦！")
            case .swim: String(localized: "游完啦！")
            case .other: String(localized: "练完啦！")
            }
        }
    }

    let info: Info
    let look: PetFigure.Look
    let pondTitle: String?
    let done: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [Palette.type("fire"), .black], center: .center, startRadius: 10, endRadius: 200).ignoresSafeArea()
            CheerBurst(look: look)
            VStack(spacing: 2) {
                Spacer()
                Text(pondTitle ?? info.title).font(.headline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.75)
                Text("\(info.minutes) 分钟").font(.footnote.weight(.semibold).monospacedDigit()).opacity(0.8)
            }
            .padding(.bottom, 6)
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)
        }
        .contentShape(.rect)
        .onTapGesture(perform: done)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .task {
            Sound.win.play()
            withAnimation(.smooth(duration: 0.4).delay(0.3)) { shown = true }
            try? await Task.sleep(for: .seconds(7))
            done()
        }
    }
}

extension WorkoutCheer.Info.Kind {
    init(_ type: HKWorkoutActivityType) {
        switch type {
        case .running: self = .run
        case .walking, .hiking: self = .walk
        case .cycling: self = .ride
        case .swimming: self = .swim
        default: self = .other
        }
    }
}
