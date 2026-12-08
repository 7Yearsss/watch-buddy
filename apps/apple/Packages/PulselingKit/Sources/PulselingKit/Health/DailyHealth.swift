import Foundation

/// One day as the server wants it. Mirrors `DailyHealth` in packages/engine/src/types.ts and `DatedHealth` in
/// apps/server/src/schema.ts field for field; a field the phone could not read stays nil and is left out of the JSON.
///
/// Which hours belong to `date`: the activity of that calendar day, and the night that follows it (from 18:00 that
/// evening to noon the next day). That is everything known when the phone uploads the row the next morning.
public struct DailyHealth: Codable, Equatable, Sendable {
    public var date: String
    public var worn: Bool
    public var steps: Double?
    public var standHours: Double?
    public var activeEnergyKcal: Double?
    public var flightsClimbed: Double?
    public var sleepMinutes: Double?
    /// First sleep relative to the midnight that ends `date`: 23:20 → -40, 01:00 → 60.
    public var bedtimeMinutes: Double?
    public var deepSleepRatio: Double?
    public var nightHrvMs: Double?
    public var restingHr: Double?
    public var highHrZoneMinutes: Double?
    public var intervalMinutes: Double?
    public var strengthMinutes: Double?
    public var highIntensityMinutes: Double?
    public var cardioMinutes: Double?
    public var distanceKm: Double?
    /// Share of the night in REM sleep.
    public var remSleepRatio: Double?
    /// Mean breaths a minute while asleep.
    public var nightRespiratoryRate: Double?
    /// Cardio fitness estimate (mL/kg/min), on days the watch made one.
    public var vo2Max: Double?
    /// The day's training load: minutes weighted by heart-rate reserve band (1 point a minute at 50–60% … 5 at 90%+).
    public var trimp: Double?
    /// The day's workouts one by one (started that day, typed-in ones left out).
    public var workouts: [Workout]?
    /// Minutes in daylight (watch), mindful minutes, a mood logged, the heart rate's drop a minute after a workout.
    public var daylightMinutes: Double?
    public var mindfulMinutes: Double?
    public var moodLogged: Bool?
    /// An easy day (§5.4): a period day was logged. Only this flag is uploaded.
    public var easyDay: Bool?
    public var hrRecovery: Double?

    public struct Workout: Codable, Equatable, Sendable {
        /// The `HKWorkoutActivityType` case name.
        public var activity: String
        /// cardio, strength, interval, walk or other.
        public var kind: String
        /// Minutes after midnight it started.
        public var start: Double?
        public var minutes: Double
        public var avgHr: Double?
        public var trimp: Double?
        public init(activity: String, kind: String, start: Double? = nil, minutes: Double, avgHr: Double? = nil, trimp: Double? = nil) {
            self.activity = activity
            self.kind = kind
            self.start = start
            self.minutes = minutes
            self.avgHr = avgHr
            self.trimp = trimp
        }
    }

    public init(date: String, worn: Bool) {
        self.date = date
        self.worn = worn
    }
}
