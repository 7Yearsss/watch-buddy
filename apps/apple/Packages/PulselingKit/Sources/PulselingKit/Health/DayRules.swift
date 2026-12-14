import Foundation

/// Turns one day of HealthKit data into the row the server settles (docs/design/11, "HealthKit 读什么").
/// Pure and deterministic: the same `DayInput` always gives the same `DailyHealth`, checked against
/// Fixtures/health-days.json here and in apps/server/test/contract.test.ts.
public enum DayRules {
    /// The night that belongs to a day: 18:00 that evening to 12:00 the next day. Afternoon naps don't count.
    static let night: ClosedRange<Double> = 1080...2160
    /// Daytime for "was the watch worn": 06:00–22:00.
    static let daytime: ClosedRange<Double> = 360...1320
    /// Heart-rate gaps longer than this mean the watch was off.
    static let wornGap: Double = 15
    /// Decision 74: worn ≈ 4 h of daytime heart rate, or ≥ 1,500 steps on any device.
    static let wornMinutes: Double = 240
    static let wornSteps: Double = 1500
    /// High zone readings count for at most this long each.
    static let zoneGap: Double = 5
    /// Decision 10: no birthday permission, so the zone starts at resting + 0.6 × (190 − resting).
    static let fallbackRestingHr: Double = 65

    static let cardio: Set<String> = [
        "running", "cycling", "swimming", "rowing", "elliptical", "stairClimbing", "stairs", "stepTraining", "hiking",
        "crossCountrySkiing", "downhillSkiing", "snowboarding", "skatingSports", "paddleSports", "surfingSports",
        "cardioDance", "socialDance", "jumpRope", "mixedCardio", "kickboxing", "boxing", "swimBikeRun", "handCycling",
        "wheelchairRunPace", "soccer", "basketball", "tennis", "badminton", "squash", "tableTennis", "climbing",
    ]
    static let strength: Set<String> = ["traditionalStrengthTraining", "functionalStrengthTraining", "coreTraining"]
    static let interval: Set<String> = ["highIntensityIntervalTraining"]

    public static func day(_ input: DayInput) -> DailyHealth {
        let heart = input.heartRate.filter { $0.manual != true }.sorted { $0.minute < $1.minute }

        var out = DailyHealth(date: input.date, worn: false)
        out.steps = input.steps.map(round0)
        out.activeEnergyKcal = input.activeEnergyKcal.map(round0)
        out.flightsClimbed = input.flightsClimbed.map(round0)
        out.distanceKm = input.distanceKm.map(round2)
        out.highIntensityMinutes = input.exerciseMinutes.map(round0)
        out.standHours = input.standHours.map(round0)
        out.restingHr = input.restingHr.map(round0)

        // Worn: daytime heart rate with no long gaps, or enough steps from any device.
        let daytimeHeart = heart.filter { daytime.contains($0.minute) }
        let covered = zip(daytimeHeart, daytimeHeart.dropFirst()).reduce(0.0) { sum, pair in
            let gap = pair.1.minute - pair.0.minute
            return gap <= wornGap ? sum + gap : sum
        }
        out.worn = covered >= wornMinutes || (input.steps ?? 0) >= wornSteps

        // High heart-rate zone, over the whole calendar day.
        let dayHeart = heart.filter { $0.minute >= 0 && $0.minute < 1440 }
        if !dayHeart.isEmpty {
            let rest = input.restingHr ?? fallbackRestingHr
            let threshold = rest + 0.6 * (190 - rest)
            let zone = zip(dayHeart, dayHeart.dropFirst()).reduce(0.0) { sum, pair in
                let gap = pair.1.minute - pair.0.minute
                return pair.0.value >= threshold && gap <= zoneGap ? sum + gap : sum
            }
            out.highHrZoneMinutes = round0(zone)
            out.trimp = round0(trimp(dayHeart, rest: rest, from: 0, to: 1440))
        }

        // Sleep: asleep stages only, overlaps from several sources merged, clipped to the night.
        let asleep = input.sleep.filter { $0.manual != true && $0.stage.isAsleep }
        let total = unionLength(asleep)
        if total > 0, let first = merged(asleep).first, let last = merged(asleep).last {
            out.sleepMinutes = round0(total)
            out.bedtimeMinutes = round0(first.lowerBound - 1440)
            out.deepSleepRatio = round2(unionLength(asleep.filter { $0.stage == .deep }) / total)
            out.remSleepRatio = round2(unionLength(asleep.filter { $0.stage == .rem }) / total)
            let breaths = (input.respiratory ?? []).filter { $0.manual != true && $0.minute >= first.lowerBound && $0.minute <= last.upperBound }
            if !breaths.isEmpty {
                out.nightRespiratoryRate = round1(breaths.map(\.value).reduce(0, +) / Double(breaths.count))
            }
            let nightHrv = input.hrv.filter { $0.manual != true && $0.minute >= first.lowerBound && $0.minute <= last.upperBound }
            if !nightHrv.isEmpty {
                out.nightHrvMs = round1(nightHrv.map(\.value).reduce(0, +) / Double(nightHrv.count))
            }
        }

        // Workouts that started today, by kind. Walking is already in the steps.
        var cardioMinutes = 0.0, strengthMinutes = 0.0, intervalMinutes = 0.0
        var log: [DailyHealth.Workout] = []
        let rest = input.restingHr ?? fallbackRestingHr
        for w in input.workouts where w.manual != true && w.start >= 0 && w.start < 1440 {
            let minutes = max(0, w.end - w.start)
            if interval.contains(w.activity) { intervalMinutes += minutes }
            else if strength.contains(w.activity) { strengthMinutes += minutes }
            else if cardio.contains(w.activity) { cardioMinutes += minutes }
            let during = heart.filter { $0.minute >= w.start && $0.minute <= w.end }
            log.append(.init(
                activity: w.activity, kind: kind(w.activity), start: round0(w.start), minutes: round0(minutes),
                avgHr: during.isEmpty ? nil : round0(during.map(\.value).reduce(0, +) / Double(during.count)),
                trimp: during.isEmpty ? nil : round0(trimp(during, rest: rest, from: w.start, to: w.end + 0.001))
            ))
        }
        if !log.isEmpty { out.workouts = log }
        out.vo2Max = input.vo2Max.map(round1)
        out.daylightMinutes = input.daylightMinutes.map(round0)
        out.mindfulMinutes = input.mindfulMinutes.map(round0)
        out.moodLogged = input.moodLogged == true ? true : nil
        out.easyDay = input.easyDay == true ? true : nil
        out.hrRecovery = input.hrRecovery.map(round0)
        out.cardioMinutes = round0(cardioMinutes)
        out.strengthMinutes = round0(strengthMinutes)
        out.intervalMinutes = round0(intervalMinutes)
        return out
    }

    static func kind(_ activity: String) -> String {
        if interval.contains(activity) { return "interval" }
        if strength.contains(activity) { return "strength" }
        if cardio.contains(activity) { return "cardio" }
        return activity == "walking" ? "walk" : "other"
    }

    /// Training load (Edwards-style, on heart-rate reserve): each stretch between readings, up to `zoneGap` long,
    /// scores its minutes times the band its start falls in. Max heart rate 190 (no birthday asked for).
    static func trimp(_ heart: [DayInput.Reading], rest: Double, from: Double, to: Double) -> Double {
        let span = heart.filter { $0.minute >= from && $0.minute < to }
        return zip(span, span.dropFirst()).reduce(0.0) { sum, pair in
            let gap = pair.1.minute - pair.0.minute
            guard gap <= zoneGap else { return sum }
            return sum + gap * points((pair.0.value - rest) / (190 - rest))
        }
    }

    static func points(_ reserve: Double) -> Double {
        if reserve >= 0.9 { return 5 }
        if reserve >= 0.8 { return 4 }
        if reserve >= 0.7 { return 3 }
        if reserve >= 0.6 { return 2 }
        if reserve >= 0.5 { return 1 }
        return 0
    }

    /// Sleep spans clipped to the night and merged where they overlap or touch.
    static func merged(_ spans: [DayInput.SleepSpan]) -> [ClosedRange<Double>] {
        let clipped = spans
            .map { max($0.start, night.lowerBound)...max(min($0.end, night.upperBound), max($0.start, night.lowerBound)) }
            .filter { $0.upperBound > $0.lowerBound }
            .sorted { $0.lowerBound < $1.lowerBound }
        var out: [ClosedRange<Double>] = []
        for r in clipped {
            if let last = out.last, r.lowerBound <= last.upperBound {
                out[out.count - 1] = last.lowerBound...max(last.upperBound, r.upperBound)
            } else {
                out.append(r)
            }
        }
        return out
    }

    static func unionLength(_ spans: [DayInput.SleepSpan]) -> Double {
        merged(spans).reduce(0) { $0 + ($1.upperBound - $1.lowerBound) }
    }

    // Half away from zero, like Math.round for the positive values we send.
    static func round0(_ x: Double) -> Double { x.rounded(.toNearestOrAwayFromZero) }
    static func round1(_ x: Double) -> Double { (x * 10).rounded(.toNearestOrAwayFromZero) / 10 }
    static func round2(_ x: Double) -> Double { (x * 100).rounded(.toNearestOrAwayFromZero) / 100 }
}
