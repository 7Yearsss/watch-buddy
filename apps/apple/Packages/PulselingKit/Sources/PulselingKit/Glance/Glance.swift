import Foundation

/// The little the watch face and widgets need, saved in the App Group so the widget extension can read it without
/// the network (docs/design/11, App Group). The phone writes it after every server reply; the watch after GET /v1/game.
public struct Glance: Codable, Equatable, Sendable {
    public var dayNumber: Int
    /// Watch-sized line in the user's language, from the server.
    public var short: String?
    /// 0–1 toward the next evolution (1 once adult).
    public var progress: Double
    /// Which sprite to draw: starter, stage and adult form.
    public var starter: String
    public var stage: String
    public var variant: String?
    public var updatedAt: Date
    /// The weekly boss is waiting today (the Smart Stack puts the pet on top, docs/design/04).
    public var bossDate: String?
    /// What the owner named it (older saves have none).
    public var petName: String?
    /// The topper on its head, if any.
    public var topper: String?
    /// This morning's real sky (rain, snow...), if the phone sent it.
    public var sky: String?
    /// This week's weakness (docs/design/32): the habit (echo type), its gauge 0–10 and what it adds, in percent.
    public var weakEcho: String?
    public var weakBlocks: Int?
    public var weakBonus: Int?
    /// Today's training stimulus (docs/design/39 §4.1): the three lines, the unit, and the value so far on `stimDate`.
    public var stim: [Int]?
    public var stimTrimp: Bool?
    public var stimPerMinute: Int?
    public var stimLoad: Double?
    public var stimDate: String?
    /// About how many days to the next stage (0 when ready); nil once adult.
    public var evolveIn: Int?
    /// Its level (docs/design/49), and how far into it: growth so far of what this level takes (0 at the top).
    public var level: Int?
    public var levelInto: Int?
    public var levelNeed: Int?

    public init(dayNumber: Int, short: String?, progress: Double = 0, starter: String = "water", stage: String = "baby", variant: String? = nil, updatedAt: Date = .now, bossDate: String? = nil, petName: String? = nil, topper: String? = nil, sky: String? = nil, weakEcho: String? = nil, weakBlocks: Int? = nil, weakBonus: Int? = nil) {
        self.sky = sky
        self.weakEcho = weakEcho
        self.weakBlocks = weakBlocks
        self.weakBonus = weakBonus
        self.bossDate = bossDate
        self.petName = petName
        self.topper = topper
        self.dayNumber = dayNumber
        self.short = short
        self.progress = progress
        self.starter = starter
        self.stage = stage
        self.variant = variant
        self.updatedAt = updatedAt
    }

    public init(_ view: PetView, at date: Date = .now) {
        let d = view.display
        self.init(
            dayNumber: view.dayNumber, short: view.short ?? view.wish?.short ?? view.card?.headline,
            progress: d.evolution.nextStage == nil ? 1 : d.evolution.progress,
            starter: d.starter.rawValue, stage: d.stage.rawValue, variant: d.adultForm ?? d.adultVariant, updatedAt: date,
            bossDate: view.bossPending == nil ? nil : view.today,
            petName: view.petName,
            // A milestone day: a party hat everywhere, unless one is picked.
            topper: view.topper ?? (Self.milestones.contains(view.dayNumber) ? "party" : view.festiveTopper),
            sky: view.sky?.rawValue,
            weakEcho: view.weakness.echo, weakBlocks: view.weakness.blocks, weakBonus: view.weakness.bonus
        )
        if let s = view.fitness?.stimulus {
            stim = [s.effective, s.enough, s.over]
            stimTrimp = s.unit.rawValue == "trimp"
            stimPerMinute = s.perMinute
        }
        evolveIn = d.evolution.eta?.days
        if let l = d.level {
            level = l.value
            levelInto = l.into
            levelNeed = l.need
        }
    }

    /// How far into this level, 0–1 (full at the top).
    public var levelProgress: Double {
        guard let need = levelNeed, need > 0 else { return 1 }
        return min(1, max(0, Double(levelInto ?? 0) / Double(need)))
    }

    /// Today's stimulus from today's health so far, in the unit the server picked.
    public mutating func setStimulus(_ day: DailyHealth?, date: String) {
        guard let trimp = stimTrimp else { return }
        stimLoad = trimp ? (day?.trimp ?? 0) : ((day?.highIntensityMinutes ?? 0) + (day?.highHrZoneMinutes ?? 0)) * Double(stimPerMinute ?? 3)
        stimDate = date
    }

    /// The stimulus on `date`: today's value, or nothing yet once the day has turned.
    public func stimulus(on date: String) -> Double { stimDate == date ? stimLoad ?? 0 : 0 }

    /// Days together worth celebrating (packages/game MILESTONES).
    public static let milestones = [7, 30, 100, 200, 365, 500, 730, 1000]

    public static let placeholder = Glance(dayNumber: 1, short: nil, updatedAt: .distantPast)
}

#if os(iOS) || os(watchOS) || os(macOS)
public struct GlanceStore: Sendable {
    public let appGroup: String

    public init(appGroup: String) {
        self.appGroup = appGroup
    }

    private var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appendingPathComponent("glance.json")
    }

    public func load() -> Glance? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Glance.self, from: data)
    }

    public func save(_ glance: Glance) throws {
        guard let url else { return }
        try JSONEncoder().encode(glance).write(to: url, options: .atomic)
    }
}
#endif
