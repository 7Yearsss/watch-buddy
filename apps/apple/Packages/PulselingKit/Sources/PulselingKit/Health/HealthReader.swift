#if canImport(HealthKit) && (os(iOS) || os(watchOS))
import Foundation
import HealthKit

/// Reads one day from HealthKit into a `DayInput` (read only, never writes). The rules live in `DayRules`, so this
/// file only asks HealthKit questions and converts dates to "minutes since the day's midnight".
public final class HealthReader: @unchecked Sendable { // HKHealthStore is documented as thread-safe.
    public let store = HKHealthStore()
    public let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Everything DayRules uses. Listed on the onboarding screen and in the privacy policy, field by field.
    public static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.stepCount),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.flightsClimbed),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.appleExerciseTime),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.heartRate),
        HKQuantityType(.heartRateVariabilitySDNN),
        HKCategoryType(.appleStandHour),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
        HKQuantityType(.respiratoryRate),
        HKQuantityType(.vo2Max),
    ]

    /// Asked only when a landmark that needs them is built (docs/design/39 §3), so nobody is asked up front.
    public enum Extra: String, Sendable { case daylight, mindful, recovery, cycle }
    /// The settings switch for easy days: period data is read only while it's on.
    public static let cycleKey = "health.cycle"
    public static func types(_ e: Extra) -> Set<HKObjectType> {
        switch e {
        case .daylight: [HKQuantityType(.timeInDaylight)]
        case .mindful: [HKCategoryType(.mindfulSession), HKSampleType.stateOfMindType()]
        case .recovery: [HKQuantityType(.heartRateRecoveryOneMinute)]
        case .cycle: [HKCategoryType(.menstrualFlow)]
        }
    }
    public func requestAccess(_ e: Extra) async throws {
        try await store.requestAuthorization(toShare: [], read: Self.types(e))
    }

    /// True when some of `readTypes` have never been asked for (a newer version reads more): ask again, in context.
    public func needsAsking() async -> Bool {
        (try? await store.statusForAuthorizationRequest(toShare: [], read: Self.readTypes)) == .shouldRequest
    }

    /// Shows the Health permission sheet once. HealthKit never says what was denied; a denied type just reads empty.
    public func requestAccess() async throws {
        try await store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    /// `date` is "YYYY-MM-DD" in this calendar's time zone.
    public func dayInput(for date: String) async throws -> DayInput {
        guard let midnight = Self.midnight(of: date, calendar: calendar),
              let dayEnd = calendar.date(byAdding: .day, value: 1, to: midnight),
              let nightEnd = calendar.date(byAdding: .hour, value: 12, to: dayEnd),
              let nightStart = calendar.date(byAdding: .hour, value: 18, to: midnight)
        else { throw HealthReaderError.badDate(date) }

        let minute = { (d: Date) in d.timeIntervalSince(midnight) / 60 }
        let manual = { (s: HKSample) in (s.metadata?[HKMetadataKeyWasUserEntered] as? Bool) == true }
        let day = HKQuery.predicateForSamples(withStart: midnight, end: dayEnd, options: .strictStartDate)
        let night = HKQuery.predicateForSamples(withStart: nightStart, end: nightEnd)

        var input = DayInput(date: date)
        input.steps = try await sum(.stepCount, .count(), day)
        input.activeEnergyKcal = try await sum(.activeEnergyBurned, .kilocalorie(), day)
        input.flightsClimbed = try await sum(.flightsClimbed, .count(), day)
        input.distanceKm = try await sum(.distanceWalkingRunning, .meterUnit(with: .kilo), day)
        input.exerciseMinutes = try await sum(.appleExerciseTime, .minute(), day)
        input.restingHr = try await average(.restingHeartRate, .count().unitDivided(by: .minute()), day)

        let stand = try await categorySamples(.appleStandHour, day)
        let stood = stand.filter { $0.value == HKCategoryValueAppleStandHour.stood.rawValue }.count
        input.standHours = stand.isEmpty ? nil : Double(stood)

        input.heartRate = try await quantitySamples(.heartRate, day).map {
            .init(minute: minute($0.startDate), value: $0.quantity.doubleValue(for: .count().unitDivided(by: .minute())), manual: manual($0))
        }
        input.hrv = try await quantitySamples(.heartRateVariabilitySDNN, night).map {
            .init(minute: minute($0.startDate), value: $0.quantity.doubleValue(for: .secondUnit(with: .milli)), manual: manual($0))
        }
        input.sleep = try await categorySamples(.sleepAnalysis, night).compactMap { s in
            Self.stage(s.value).map { .init(stage: $0, start: minute(s.startDate), end: minute(s.endDate), manual: manual(s)) }
        }
        input.respiratory = try await quantitySamples(.respiratoryRate, night).map {
            .init(minute: minute($0.startDate), value: $0.quantity.doubleValue(for: .count().unitDivided(by: .minute())), manual: manual($0))
        }
        input.vo2Max = try await average(.vo2Max, HKUnit(from: "ml/kg*min"), day)
        // Landmark data: nothing comes back until its permission was given, which is fine.
        input.daylightMinutes = try? await sum(.timeInDaylight, .minute(), day)
        let mindful = (try? await categorySamples(.mindfulSession, day)) ?? []
        input.mindfulMinutes = mindful.isEmpty ? nil : mindful.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) / 60 }
        let moods = try? await HKSampleQueryDescriptor(predicates: [.sample(type: HKSampleType.stateOfMindType(), predicate: day)], sortDescriptors: []).result(for: store)
        input.moodLogged = (moods?.isEmpty == false) ? true : nil
        input.hrRecovery = try? await average(.heartRateRecoveryOneMinute, .count().unitDivided(by: .minute()), day)
        // An easy day (docs/design/39 §5.4): only whether a period day was logged; nothing else leaves the phone.
        let flow = UserDefaults.standard.bool(forKey: Self.cycleKey) ? ((try? await categorySamples(.menstrualFlow, day)) ?? []) : []
        input.easyDay = flow.contains { $0.value != HKCategoryValueVaginalBleeding.none.rawValue } ? true : nil
        input.workouts = try await workouts(day).map {
            .init(activity: Self.activityName($0.workoutActivityType), start: minute($0.startDate), end: minute($0.endDate), manual: manual($0))
        }
        return input
    }

    /// One finished row, ready for POST /v1/days.
    public func day(_ date: String) async throws -> DailyHealth {
        DayRules.day(try await dayInput(for: date))
    }

    /// Steps from midnight until now (the wish's progress during the day; never uploaded).
    public func stepsToday() async throws -> Double {
        let midnight = calendar.startOfDay(for: .now)
        let p = HKQuery.predicateForSamples(withStart: midnight, end: .now, options: .strictStartDate)
        return try await sum(.stepCount, .count(), p) ?? 0
    }

    public func stepsDuringShift(from start: Date, until end: Date) async throws -> Double {
        guard end > start else { return 0 }
        let interval = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await sum(.stepCount, .count(), interval) ?? 0
    }

    /// Steps in each hour since midnight (index 0 = 00:00–01:00), for the day's chart. Local only.
    public func stepsByHourToday() async throws -> [Double] {
        let midnight = calendar.startOfDay(for: .now)
        let p = HKQuery.predicateForSamples(withStart: midnight, end: .now, options: .strictStartDate)
        let q = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: notTyped(p)),
            options: .cumulativeSum,
            anchorDate: midnight,
            intervalComponents: DateComponents(hour: 1)
        )
        let collection = try await q.result(for: store)
        let hours = calendar.component(.hour, from: .now) + 1
        return (0..<hours).map { h in
            guard let start = calendar.date(byAdding: .hour, value: h, to: midnight) else { return 0 }
            return collection.statistics(for: start)?.sumQuantity()?.doubleValue(for: .count()) ?? 0
        }
    }

    /// Your usual steps by each hour's end (docs/design/42 §5.2): over the `days` days before today, each day's running
    /// total at the end of every hour, then the 25th and 75th percentile per hour. Days with under 500 steps (the watch
    /// left in a drawer) stay out. Empty with fewer than seven days.
    public func usualStepsByHour(days: Int = 28) async throws -> [ClosedRange<Double>] {
        let today = calendar.startOfDay(for: .now)
        guard let from = calendar.date(byAdding: .day, value: -days, to: today) else { return [] }
        let p = HKQuery.predicateForSamples(withStart: from, end: today, options: .strictStartDate)
        let q = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: notTyped(p)),
            options: .cumulativeSum,
            anchorDate: today,
            intervalComponents: DateComponents(hour: 1)
        )
        let collection = try await q.result(for: store)
        var runs: [[Double]] = []
        for d in 0..<days {
            guard let start = calendar.date(byAdding: .day, value: d, to: from) else { continue }
            var total = 0.0
            let run: [Double] = (0..<24).map { h in
                if let hour = calendar.date(byAdding: .hour, value: h, to: start) {
                    total += collection.statistics(for: hour)?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                }
                return total
            }
            if total >= 500 { runs.append(run) }
        }
        guard runs.count >= 7 else { return [] }
        func pct(_ s: [Double], _ q: Double) -> Double {
            let p = Double(s.count - 1) * q
            let lo = Int(p)
            let hi = min(lo + 1, s.count - 1)
            return s[lo] + (s[hi] - s[lo]) * (p - Double(lo))
        }
        return (0..<24).map { h in
            let s = runs.map { $0[h] }.sorted()
            return pct(s, 0.25)...pct(s, 0.75)
        }
    }

    /// Whether the watch has counted a stand in the current hour (the pet nudges you when it hasn't).
    public func stoodThisHour() async throws -> Bool {
        guard let start = calendar.dateInterval(of: .hour, for: .now)?.start else { return true }
        let p = HKQuery.predicateForSamples(withStart: start, end: nil)
        return try await categorySamples(.appleStandHour, p).contains { $0.value == HKCategoryValueAppleStandHour.stood.rawValue }
    }

    /// When the last stretch of sleep since `since` ended, if any: the night is over once this is a little while ago.
    public func lastSleepEnd(since: Date) async throws -> Date? {
        let p = HKQuery.predicateForSamples(withStart: since, end: .now)
        return try await categorySamples(.sleepAnalysis, p)
            .filter { $0.value != HKCategoryValueSleepAnalysis.inBed.rawValue && $0.value != HKCategoryValueSleepAnalysis.awake.rawValue }
            .map(\.endDate).max()
    }

    // MARK: Background delivery (S2 check: how late does iOS wake us after a night or a workout?)

    /// Registers wake-ups for new sleep, workouts and steps. `onWake` runs on a HealthKit queue each time.
    public func observe(onWake: @escaping @Sendable (HKSampleType) -> Void) async throws {
        let types: [HKSampleType] = [HKCategoryType(.sleepAnalysis), HKObjectType.workoutType(), HKQuantityType(.stepCount)]
        for type in types {
            try await store.enableBackgroundDelivery(for: type, frequency: type == HKQuantityType(.stepCount) ? .hourly : .immediate)
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
                if error == nil { onWake(type) }
                completion()
            }
            store.execute(query)
        }
    }

    // MARK: Queries

    private func notTyped(_ p: NSPredicate) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [
            p, NSPredicate(format: "metadata.%K != YES", HKMetadataKeyWasUserEntered),
        ])
    }

    private func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ p: NSPredicate) async throws -> Double? {
        let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: notTyped(p)), options: .cumulativeSum)
        return try await q.result(for: store)?.sumQuantity()?.doubleValue(for: unit)
    }

    private func average(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ p: NSPredicate) async throws -> Double? {
        let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: notTyped(p)), options: .discreteAverage)
        return try await q.result(for: store)?.averageQuantity()?.doubleValue(for: unit)
    }

    private func quantitySamples(_ id: HKQuantityTypeIdentifier, _ p: NSPredicate) async throws -> [HKQuantitySample] {
        let q = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(id), predicate: p)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await q.result(for: store)
    }

    private func categorySamples(_ id: HKCategoryTypeIdentifier, _ p: NSPredicate) async throws -> [HKCategorySample] {
        let q = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(id), predicate: p)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await q.result(for: store)
    }

    private func workouts(_ p: NSPredicate) async throws -> [HKWorkout] {
        let q = HKSampleQueryDescriptor(predicates: [.workout(p)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await q.result(for: store)
    }

    // MARK: Mapping

    static func midnight(of date: String, calendar: Calendar) -> Date? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func stage(_ value: Int) -> DayInput.SleepSpan.Stage? {
        switch HKCategoryValueSleepAnalysis(rawValue: value) {
        case .inBed: .inBed
        case .awake: .awake
        case .asleepUnspecified: .unspecified
        case .asleepCore: .core
        case .asleepDeep: .deep
        case .asleepREM: .rem
        default: nil
        }
    }

    /// The case names DayRules sorts into cardio / strength / interval.
    static func activityName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .running: "running"
        case .cycling: "cycling"
        case .swimming: "swimming"
        case .rowing: "rowing"
        case .elliptical: "elliptical"
        case .stairClimbing: "stairClimbing"
        case .stairs: "stairs"
        case .stepTraining: "stepTraining"
        case .hiking: "hiking"
        case .crossCountrySkiing: "crossCountrySkiing"
        case .downhillSkiing: "downhillSkiing"
        case .snowboarding: "snowboarding"
        case .skatingSports: "skatingSports"
        case .paddleSports: "paddleSports"
        case .surfingSports: "surfingSports"
        case .cardioDance: "cardioDance"
        case .socialDance: "socialDance"
        case .jumpRope: "jumpRope"
        case .mixedCardio: "mixedCardio"
        case .kickboxing: "kickboxing"
        case .boxing: "boxing"
        case .swimBikeRun: "swimBikeRun"
        case .handCycling: "handCycling"
        case .wheelchairRunPace: "wheelchairRunPace"
        case .soccer: "soccer"
        case .basketball: "basketball"
        case .tennis: "tennis"
        case .badminton: "badminton"
        case .squash: "squash"
        case .tableTennis: "tableTennis"
        case .climbing: "climbing"
        case .traditionalStrengthTraining: "traditionalStrengthTraining"
        case .functionalStrengthTraining: "functionalStrengthTraining"
        case .coreTraining: "coreTraining"
        case .highIntensityIntervalTraining: "highIntensityIntervalTraining"
        case .walking: "walking"
        default: "other-\(type.rawValue)"
        }
    }
}

public enum HealthReaderError: Error {
    case badDate(String)
}
#endif
