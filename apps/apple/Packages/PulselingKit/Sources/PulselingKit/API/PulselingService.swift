import Foundation
import HTTPTypes
import OpenAPIRuntime
import OpenAPIURLSession
import PulselingAPI

public typealias PetView = Components.Schemas.PetView
public typealias PracticeReport = Components.Schemas.PracticeReport
public typealias PetBond = Components.Schemas.PetBond
public typealias PartnerDuel = Components.Schemas.PartnerDuel
public typealias PondState = Components.Schemas.PondState
public typealias PondPlan = Components.Schemas.PondPlan

public struct PondMove: Encodable, Equatable, Sendable {
    public let revision: Int
    public let date: String
    public let op: String
    public let choice: String?
    public let amount: Int?
    public let plan: PondPlan?

    public init(_ view: PetView, _ op: String, choice: String? = nil, amount: Int? = nil, plan: PondPlan? = nil) {
        revision = view.world?.pond?.revision ?? 0
        date = Self.localDay
        self.op = op
        self.choice = choice
        self.amount = amount
        self.plan = plan
    }

    public static var localDay: String { dateKey(.now) }

    public static func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
public typealias DayResponse = Components.Schemas.DayResponse
public typealias PetDisplay = Components.Schemas.PetDisplay
public typealias MorningCard = Components.Schemas.MorningCard
public typealias BattleReplay = Components.Schemas.BattleReplay
public typealias FriendsView = Components.Schemas.FriendsView
public typealias Beacon = Components.Schemas.Beacon
public typealias Friend = Components.Schemas.Friend
public typealias SparSummary = Components.Schemas.SparSummary
public typealias SparOutcome = Components.Schemas.SparOutcome
public typealias SparTactic = Components.Schemas.SparTactic
public typealias WorldState = Components.Schemas.WorldView
public typealias SquadView = Components.Schemas.SquadView
public typealias Gift = Components.Schemas.Gift
public typealias FriendNews = Components.Schemas.FriendNews
public typealias GiftOpened = Components.Schemas.GiftOpened
public typealias FriendIsland = Components.Schemas.FriendIsland

/// One thing done in the small world (POST /v1/world).
public enum WorldAction: Equatable, Sendable {
    case dig(spot: Int)
    case place(item: String, x: Double, y: Double)
    case pickup(id: Int)
    case plant(plot: Int, todaySteps: Double)
    case harvest(plot: Int, todaySteps: Double)
    case eat(item: String)
    /// Set something out at one of the four places for visitors (fire, pond, garden, rock), or take it back.
    case setOut(place: String, item: String)
    case takeBack(place: String, index: Int)
    /// Buy in the shop with heartbeat beans.
    case buy(item: String)
    /// The room inside the tent (docs/design/28): put bought furniture down, move it, or put it away.
    case furnish(item: String, x: Double, y: Double)
    case move(id: Int, x: Double, y: Double)
    case stow(id: Int)
    /// Looking after it (docs/design/19): a stroke, a bath.
    case stroke
    case bathe
    /// A cup of water with it (docs/design/48, H).
    case drink
    /// Walking drops (docs/design/53): pick up everything today's steps have earned so far.
    case forage(todaySteps: Double)
    case pond(PondMove)
    /// Out from the notice board to work or to a class, called back early, or home at its time.
    case goOut(kind: String, job: String, hours: Int, todaySteps: Double, lunch: String? = nil)
    case recall(todaySteps: Double, shift: Double? = nil)
    case claim(todaySteps: Double, shift: Double? = nil)
    /// A trip (docs/design/25): set out for a place, collect the next card from the road, or be called home.
    case travel(dest: String, todaySteps: Double)
    case mail(todaySteps: Double)
    case home
    /// In one of the places (docs/design/35): say hello to a resident, or pick up the day's keepsake.
    case greet(land: String, species: String)
    case gather(land: String)
    /// Night fishing (board ㊽): the morning tap brings last night's line in.
    case reel
    /// The board's stall (docs/design/46): today's order of crops, for beans.
    case sell
    /// The crop to plant from now on (carrot, radish, beet).
    case sow(item: String)

    var name: String {
        switch self {
        case .stroke: "pet"
        case .bathe: "bathe"
        case .drink: "drink"
        case .forage: "forage"
        case .pond: "pond"
        case .goOut: "go"
        case .recall: "recall"
        case .claim: "claim"
        case .travel: "travel"
        case .mail: "mail"
        case .home: "home"
        case .setOut: "set"
        case .takeBack: "unset"
        case .buy: "buy"
        case .furnish: "furnish"
        case .move: "move"
        case .stow: "stow"
        case .dig: "dig"
        case .place: "place"
        case .pickup: "pickup"
        case .plant: "plant"
        case .harvest: "harvest"
        case .eat: "eat"
        case .greet: "greet"
        case .gather: "gather"
        case .reel: "reel"
        case .sell: "sell"
        case .sow: "sow"
        }
    }
}

/// GET /v1/account, flattened.
public struct AccountStatus: Equatable, Sendable {
    public var apple: Bool
    public var plus: Bool
    /// ISO time Plus runs until, if it ends.
    public var plusUntil: String?
    /// The account id (a UUID): purchases carry it as their appAccountToken, so Apple's notifications find the account.
    public var userId: String?
    public init(apple: Bool, plus: Bool, plusUntil: String? = nil, userId: String? = nil) { self.apple = apple; self.plus = plus; self.plusUntil = plusUntil; self.userId = userId }
}

public enum PulselingServer {
    public static let production = URL(string: "https://api.pulseling.workers.dev")!
}

/// A limited-time event from the remote config (dates are "YYYY-MM-DD", inclusive).
public struct GameEvent: Equatable, Sendable, Codable {
    public let id: String
    public let text: String
    public let start: String
    public let end: String
    /// What it does: a wild type that shows up more, more monsters, more shinies (nil: unchanged).
    public var weather: String?
    public var encounterChance: Double?
    public var shinyBoost: Double?
    /// A festive topper pets wear while it runs (unless one is picked).
    public var topper: String?
    public init(id: String, text: String, start: String, end: String, weather: String? = nil, encounterChance: Double? = nil, shinyBoost: Double? = nil, topper: String? = nil) {
        self.id = id; self.text = text; self.start = start; self.end = end
        self.weather = weather; self.encounterChance = encounterChance; self.shinyBoost = shinyBoost; self.topper = topper
    }
    public func isOn(_ day: String) -> Bool { start <= day && day <= end }
}

public enum Starter: String, Codable, Sendable, CaseIterable {
    case grass, water, fire
}

public enum PulselingError: Error, Equatable {
    /// A status the API doesn't document (5xx, proxies).
    case server(status: Int)
    /// A documented refusal (401, 404, 409, 422, 429); the description names it.
    case rejected(String)
}

/// The phone's and the watch's way to the server. Signs up anonymously on first use, keeps the token in `tokens`,
/// and asks for game text in the device's language (decision 6, option B: the server sends finished sentences).
public struct PulselingService: Sendable {
    let client: Client
    let tokens: TokenStore

    public init(serverURL: URL = PulselingServer.production, tokens: TokenStore, languages: [String] = Locale.preferredLanguages) {
        self.tokens = tokens
        self.client = Client(
            serverURL: serverURL,
            transport: URLSessionTransport(),
            middlewares: [Headers(tokens: tokens, acceptLanguage: languages.prefix(3).joined(separator: ","))]
        )
    }

    public var hasAccount: Bool { tokens.load() != nil }

    /// The account's token, for the phone to hand to the watch (the Keychain doesn't sync between them).
    public var token: String? { tokens.load() }

    /// Creates the anonymous account once; later calls do nothing.
    public func signUpIfNeeded() async throws {
        guard tokens.load() == nil else { return }
        switch try await client.createAccount() {
        case .created(let r): tokens.save(try r.body.json.token)
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Picks the egg and sends up to 28 days of history (empty if Health access was denied).
    public func hatch(starter: Starter, installDate: String, history: [DailyHealth]) async throws -> PetView {
        let body: Components.Schemas.NewGame = try Self.decode(
            JSONEncoder().encode(NewGameJSON(starter: starter, installDate: installDate, history: history))
        )
        switch try await client.createGame(body: .json(body)) {
        case .created(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Uploads one finished day. Safe to retry: the server settles each date once.
    public func upload(_ day: DailyHealth) async throws -> DayResponse {
        let health: Components.Schemas.DayHealth = try Self.decode(Self.undated(day))
        switch try await client.uploadDay(body: .json(.init(date: day.date, health: health))) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// The current pet, or nil before hatching.
    public func pet() async throws -> PetView? {
        switch try await client.getGame() {
        case .ok(let r): return try r.body.json
        case .notFound: return nil
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Says one of today's quick replies (`PetView.replies[].id`).
    public func chat(_ reply: String) async throws -> PetView {
        let body: Components.Schemas.Chat = try Self.decode(JSONEncoder().encode(["reply": reply]))
        switch try await client.chat(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// The pet's own words for a `scene`: "morning" (today's), "weekly" (the letter dated `key`, Plus) or "postcard" (the
    /// outing that came home at `key`). Written once on the server, nil when there's nothing to add.
    public func petLine(_ scene: String, key: String? = nil) async throws -> String? {
        var fields = ["scene": scene]
        if let key { fields["key"] = key }
        let body: Components.Schemas.LineRequest = try Self.decode(JSONEncoder().encode(fields))
        switch try await client.petLine(body: .json(body)) {
        case .ok(let r): return try r.body.json.text
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Its lines for what may happen today (harvest, classA, work, visitor, trip, water), written ahead in one go.
    public func moments() async throws -> [String: String] {
        switch try await client.petMoments() {
        case .ok(let r): return try r.body.json.lines.additionalProperties
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Say something to the pet (Plus). The answer is nil when it didn't catch that (not counted); `heavy` marks the fixed,
    /// gentle answer to heavy words, which never reached the model.
    public func talk(_ text: String) async throws -> Talk {
        let body: Components.Schemas.TalkRequest = try Self.decode(JSONEncoder().encode(["text": text]))
        switch try await client.talk(body: .json(body)) {
        case .ok(let r): return try JSONDecoder().decode(Talk.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("(other)")
        }
    }

    /// What was said on the talking days before `before` (YYYY-MM-DD), a week of them at a time, oldest first.
    public func talkHistory(before: String) async throws -> TalkHistory {
        switch try await client.talkHistory(path: .init(before: before)) {
        case .ok(let r): return try JSONDecoder().decode(TalkHistory.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// What it remembers being told, and how many turns are left today.
    public func talkNotes() async throws -> TalkNotes {
        switch try await client.talkNotes() {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("(other)")
        }
    }

    /// Tell it something to remember (at most 30 characters).
    public func addTalkNote(_ text: String) async throws -> TalkNotes {
        let body: Components.Schemas.NoteRequest = try Self.decode(JSONEncoder().encode(["text": text]))
        switch try await client.addTalkNote(body: .json(body)) {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Flag one of its answers as wrong: only that turn goes for review. False once today's flags are used up.
    public func reportTalk(you: String, it: String) async throws -> Bool {
        let body: Components.Schemas.ReportRequest = try Self.decode(JSONEncoder().encode(["you": you, "it": it]))
        switch try await client.reportTalk(body: .json(body)) {
        case .ok(let r): return try r.body.json.ok
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Correct something it remembers.
    public func editTalkNote(_ id: String, text: String) async throws -> TalkNotes {
        let body: Components.Schemas.NoteRequest = try Self.decode(JSONEncoder().encode(["text": text]))
        switch try await client.editTalkNote(path: .init(id: id), body: .json(body)) {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Write its profile of the owner yourself; nil clears it (sent as {}, the client leaves nils out).
    public func setTalkProfile(_ text: String?) async throws -> TalkNotes {
        let body: Components.Schemas.ProfileRequest = try Self.decode(JSONEncoder().encode(text.map { ["text": $0] } ?? [:]))
        switch try await client.setTalkProfile(body: .json(body)) {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Make it forget everything: notes, profile and the conversation.
    public func forgetEverything() async throws -> TalkNotes {
        switch try await client.forgetEverything() {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Make it forget one thing.
    public func forgetTalkNote(_ id: String) async throws -> TalkNotes {
        switch try await client.forgetTalkNote(path: .init(id: id)) {
        case .ok(let r): return try JSONDecoder().decode(TalkNotes.self, from: JSONEncoder().encode(try r.body.json))
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("(other)")
        }
    }

    public func readLetter(_ date: String) async throws -> PetView {
        switch try await client.readLetter(path: .init(date: date)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Aim for an adult form, or nil to clear the target.
    public func setTarget(_ variant: String?) async throws -> PetView {
        let json = variant.map { #"{"variant":"\#($0)"}"# } ?? #"{"variant":null}"#
        let body: Components.Schemas.Target = try Self.decode(Data(json.utf8))
        switch try await client.setTarget(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Grows up along `variant`'s path into `form` (one of that path's; nil for its first).
    public func evolve(_ variant: String, form: String? = nil) async throws -> PetView {
        var fields = ["variant": variant]
        if let form { fields["form"] = form }
        let body: Components.Schemas.Evolve = try Self.decode(JSONEncoder().encode(fields))
        switch try await client.evolve(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Fights today's boss. `charge` (0–1) is how far the watch's crown was wound up; the phone sends 0.
    public func fightBoss(charge: Double) async throws -> PetView {
        let body: Components.Schemas.Charge = try Self.decode(JSONEncoder().encode(["charge": max(0, min(1, charge))]))
        switch try await client.fightBoss(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// The four skills to fight with and the tactic (aggressive, balanced or cautious).
    public func setLoadout(skills: [String], tactic: String) async throws -> PetView {
        struct Body: Encodable { let skills: [String]; let tactic: String }
        let body: Components.Schemas.Loadout = try Self.decode(JSONEncoder().encode(Body(skills: skills, tactic: tactic)))
        switch try await client.setLoadout(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // MARK: Friends

    public func setPetName(_ name: String) async throws -> PetView {
        let body: Components.Schemas.PetName = try Self.decode(JSONEncoder().encode(["name": name]))
        switch try await client.setPetName(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Choose one of this morning's skill gift options (docs/design/33).
    @discardableResult
    public func pickGift(_ skill: String) async throws -> PetView {
        let body: Components.Schemas.GiftPick = try Self.decode(JSONEncoder().encode(["skill": skill]))
        switch try await client.pickGift(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// The sky where you are (clear, cloudy, rain, snow, storm), for the next morning's wild monsters.
    @discardableResult
    public func setSky(_ kind: String) async throws -> PetView {
        let body: Components.Schemas.Sky = try Self.decode(JSONEncoder().encode(["kind": kind]))
        switch try await client.setSky(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Say goodnight: a promise to sleep well tonight.
    public func goodnight() async throws -> PetView {
        switch try await client.goodnight() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Feed it one snack saved from the watch game.
    public func feedSnack() async throws -> PetView {
        switch try await client.feedSnack() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Today's fruit-catching round (once a day).
    public func playCatch(caught: Int) async throws -> Components.Schemas.CatchOutcome {
        let body: Components.Schemas.Catch = try Self.decode(JSONEncoder().encode(["caught": caught]))
        switch try await client.playCatch(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func friends() async throws -> FriendsView {
        switch try await client.getFriends() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Adds a friend by their code. `nil` if no one has that code (or it's your own).
    public func addFriend(code: String) async throws -> FriendsView? {
        let body: Components.Schemas.AddFriend = try Self.decode(JSONEncoder().encode(["code": code]))
        switch try await client.addFriend(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .notFound, .conflict: return nil
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func removeFriend(_ id: String) async throws -> FriendsView {
        switch try await client.removeFriend(path: .init(id: id)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// assault, ambush or guard.
    public func setDefence(_ tactic: String) async throws -> FriendsView {
        let body: Components.Schemas.Defence = try Self.decode(JSONEncoder().encode(["tactic": tactic]))
        switch try await client.setDefence(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func spar(friend id: String, attack: String, charge: Double) async throws -> SparOutcome {
        struct Body: Encodable { let attack: String; let charge: Double }
        let body: Components.Schemas.Spar = try Self.decode(JSONEncoder().encode(Body(attack: attack, charge: max(0, min(1, charge)))))
        switch try await client.spar(path: .init(id: id), body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// grr, respect or lol; once per spar.
    public func react(spar id: String, emoji: String) async throws -> FriendsView {
        let body: Components.Schemas.React = try Self.decode(JSONEncoder().encode(["emoji": emoji]))
        switch try await client.reactToSpar(path: .init(id: id), body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// This week's reward for closing the walk-together ring with a friend.
    public func claimTogether(with id: String) async throws -> FriendsView {
        switch try await client.claimTogether(path: .init(id: id)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Cheer a friend's big moment (once each).
    public func cheer(_ key: String) async throws -> FriendsView {
        switch try await client.cheerNews(path: .init(key: key)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Wave at a friend (once a day): your pet visits their hill; waving back clears theirs off yours.
    public func wave(at id: String) async throws -> FriendsView {
        switch try await client.waveAtFriend(path: .init(id: id)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Today's gift to a friend (one per friend per day): the day's own, or `item` from the pocket.
    public func sendGift(to id: String, item: String? = nil) async throws -> FriendsView {
        switch try await client.sendGift(path: .init(id: id), query: .init(item: item)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Look round a friend's island (they get a line that you came).
    public func visitFriend(_ id: String) async throws -> FriendIsland {
        switch try await client.visitFriend(path: .init(id: id)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Unwrap a friend's gift: what was inside, and the friends page after.
    public func openGift(_ id: String) async throws -> GiftOpened {
        switch try await client.openGift(path: .init(id: id)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // MARK: Events

    /// Events running or coming up (remote config), in the request's language.
    public func events() async throws -> [GameEvent] {
        switch try await client.getConfig() {
        case .ok(let r): return try r.body.json.events.map {
            GameEvent(id: $0.id, text: $0.text, start: $0.start, end: $0.end, weather: $0.weather, encounterChance: $0.encounterChance, shinyBoost: $0.shinyBoost, topper: $0.topper)
        }
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        }
    }

    /// Wear an earned badge as a title (nil: none).
    /// Wear an unlocked head topper (nil: none).
    /// Start resting ("sick" / "away") or come back (nil): docs/design/39 §5.1.
    /// This week's lighthouse, everyone's lights together (docs/design/39 §6.3).
    public func beacon() async throws -> Beacon {
        switch try await client.getBeacon() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Allow or stop a third-party AI writing the pet's words.
    public func setAi(_ on: Bool) async throws -> PetView {
        let body: Components.Schemas.AiBody = try Self.decode(Data(#"{"on":\#(on)}"#.utf8))
        switch try await client.setAi(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func setRest(_ why: String?) async throws -> PetView {
        let json = why.map { #"{"why":"\#($0)"}"# } ?? "{}"
        let body: Components.Schemas.RestBody = try Self.decode(Data(json.utf8))
        switch try await client.setRest(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func setTopper(_ id: String?) async throws -> PetView {
        let json = id.map { #"{"id":"\#($0)"}"# } ?? "{}"
        let body: Components.Schemas.Topper = try Self.decode(Data(json.utf8))
        switch try await client.setTopper(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func setTitle(_ id: String?) async throws -> PetView {
        let json = id.map { #"{"id":"\#($0)"}"# } ?? "{}"
        let body: Components.Schemas.Title = try Self.decode(Data(json.utf8))
        switch try await client.setTitle(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // MARK: Second companion

    public func adoptPartner(_ starter: String) async throws -> PetView {
        let body: Components.Schemas.Partner = try Self.decode(JSONEncoder().encode(["starter": starter]))
        switch try await client.adoptPartner(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func swapPartner() async throws -> PetView {
        switch try await client.swapPartner() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // MARK: Squad

    public func squad() async throws -> SquadView {
        switch try await client.getSquad() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func inviteToSquad(_ friendID: String) async throws -> SquadView {
        let body: Components.Schemas.SquadInvite = try Self.decode(JSONEncoder().encode(["friendId": friendID]))
        switch try await client.inviteToSquad(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func joinSquad(_ squadID: String) async throws -> SquadView {
        let body: Components.Schemas.SquadJoin = try Self.decode(JSONEncoder().encode(["squadId": squadID]))
        switch try await client.joinSquad(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func declineSquad(_ squadID: String) async throws -> SquadView {
        let body: Components.Schemas.SquadJoin = try Self.decode(JSONEncoder().encode(["squadId": squadID]))
        switch try await client.declineSquad(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func leaveSquad() async throws -> SquadView {
        switch try await client.leaveSquad() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func claimSquadReward() async throws -> SquadView {
        switch try await client.claimSquadReward() {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Deletes the account and everything stored for it, then forgets the token.
    // MARK: The small world's things (docs/design/14)

    /// Dig a mound, put something down or pick it up, plant, harvest, or eat from the pocket.
    public func world(_ action: WorldAction) async throws -> PetView {
        var json: [String: Any] = ["action": action.name]
        switch action {
        case .dig(let spot): json["spot"] = spot
        case .place(let item, let x, let y), .furnish(let item, let x, let y): json["item"] = item; json["x"] = x; json["y"] = y
        case .move(let id, let x, let y): json["id"] = id; json["x"] = x; json["y"] = y
        case .stow(let id): json["id"] = id
        case .pickup(let id): json["id"] = id
        case .plant(let plot, let steps), .harvest(let plot, let steps): json["plot"] = plot; json["todaySteps"] = max(0, steps)
        case .eat(let item), .buy(let item), .sow(let item): json["item"] = item
        case .setOut(let place, let item): json["place"] = place; json["item"] = item
        case .takeBack(let place, let index): json["place"] = place; json["index"] = index
        case .stroke, .bathe, .drink: break
        case .goOut(let kind, let job, let hours, let steps, let lunch):
            json["kind"] = kind; json["job"] = job; json["hours"] = hours; json["todaySteps"] = max(0, steps)
            if let lunch { json["lunch"] = lunch }
        case .pond(let move):
            json["command"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(move))
        case .recall(let steps, let shift), .claim(let steps, let shift):
            json["todaySteps"] = max(0, steps)
            if let shift { json["shiftSteps"] = min(100000, max(0, shift)) }
        case .mail(let steps), .forage(let steps): json["todaySteps"] = max(0, steps)
        case .travel(let dest, let steps): json["dest"] = dest; json["todaySteps"] = max(0, steps)
        case .home, .reel, .sell: break
        case .greet(let land, let species): json["dest"] = land; json["item"] = species
        case .gather(let land): json["dest"] = land
        }
        let body: Components.Schemas.WorldActionBody = try Self.decode(JSONSerialization.data(withJSONObject: json))
        switch try await client.worldAction(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // MARK: Sign in with Apple and Plus (docs/design/15)

    /// Whether the save is linked to an Apple account, and until when Plus runs (nil: no Plus).
    public func account() async throws -> AccountStatus {
        switch try await client.getAccount() {
        case .ok(let r):
            let info = try r.body.json
            return AccountStatus(apple: info.apple, plus: info.plus != nil, plusUntil: info.plus?.expires, userId: info.userId)
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Links the save to the Apple account (or, on another phone, switches to the save it already owns) and keeps
    /// the token the server answers with. Returns the account id now in use.
    public func signInWithApple(identityToken: String) async throws -> String {
        let body: Components.Schemas.AppleSignInBody = try Self.decode(JSONEncoder().encode(["identityToken": identityToken]))
        switch try await client.signInWithApple(body: .json(body)) {
        case .ok(let r):
            let account = try r.body.json
            tokens.save(account.token)
            return account.userId
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    /// Hands the App Store's signed subscriptions (`Transaction.jwsRepresentation`) to the server; Plus follows them.
    public func syncPlus(_ transactions: [String]) async throws -> PetView? {
        let body: Components.Schemas.PlusSyncBody = try Self.decode(JSONEncoder().encode(["transactions": transactions]))
        switch try await client.syncPlus(body: .json(body)) {
        case .ok(let r): return try r.body.json
        case .notFound: return nil
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    public func deleteAccount() async throws {
        switch try await client.deleteAccount() {
        case .noContent: tokens.clear()
        case .undocumented(let status, _): throw PulselingError.server(status: status)
        case let other: throw PulselingError.rejected("\(other)")
        }
    }

    // The generated types mirror the server's JSON exactly, so building them from JSON keeps this file independent of
    // the generator's initializer order.
    static func decode<T: Decodable>(_ data: Data) throws -> T {
        try JSONDecoder().decode(T.self, from: data)
    }

    /// The day's JSON without `date`: the server's DayHealth is strict.
    static func undated(_ day: DailyHealth) throws -> Data {
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(day)) as? [String: Any] ?? [:]
        object.removeValue(forKey: "date")
        return try JSONSerialization.data(withJSONObject: object)
    }
}

private struct NewGameJSON: Encodable {
    let starter: Starter
    let installDate: String
    let history: [DailyHealth]
}

/// Adds the token and the language to every request.
struct Headers: ClientMiddleware {
    let tokens: TokenStore
    let acceptLanguage: String

    func intercept(
        _ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        if !acceptLanguage.isEmpty { request.headerFields[.acceptLanguage] = acceptLanguage }
        if let token = tokens.load() { request.headerFields[.authorization] = "Bearer \(token)" }
        return try await next(request, body, baseURL)
    }
}

/// One thing the pet kept from what it was told.
public struct TalkNote: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let at: String
    /// fact, like, goal, plan or event (docs/design/43 §4).
    public let kind: String
    /// When an event is over (yyyy-MM-dd); nil for the rest.
    public let until: String?
    /// The owner wrote it themself.
    public let mine: Bool
}

/// Its short profile of the owner: rewritten from the notes weekly (`by` "pet"), or as the owner wrote it ("owner").
public struct TalkProfile: Codable, Hashable, Sendable {
    public let text: String
    public let at: String
    public let by: String
}

/// Earlier days' talk (free keeps a month, Plus all of it).
public struct TalkHistory: Codable, Sendable {
    public struct Turn: Codable, Sendable, Hashable {
        public let you: String
        public let it: String
    }
    public struct Day: Codable, Sendable, Hashable {
        public let day: String
        public let turns: [Turn]
    }
    public let days: [Day]
    public let more: Bool
}

public struct TalkNotes: Codable, Sendable {
    public let notes: [TalkNote]
    public let profile: TalkProfile?
    public let left: Int
    /// Turns a day (free 5; Plus a quiet ceiling) and characters a turn (free 60, Plus 500).
    public let limit: Int
    public let max: Int
}

/// The pet's answer to something typed.
/// Where a number in a health answer came from (docs/design/43 §5): "HRV 58 ms · 昨晚", and your usual.
public struct TalkBasis: Codable, Hashable, Sendable {
    public let label: String
    public let detail: String?
}

/// Something it was told to do and will (docs/design/45): `go` somewhere on the island, `do` a move, `open` a page.
public struct TalkAction: Codable, Hashable, Sendable {
    public let tool: String
    public let arg: String
    public init(tool: String, arg: String) {
        self.tool = tool
        self.arg = arg
    }
}

public struct Talk: Codable, Sendable {
    public let reply: String?
    public let heavy: Bool
    public let left: Int
    public let limit: Int
    public let max: Int
    public let note: TalkNote?
    /// What it wrote down for tomorrow ("走 8000 步"), checked against the real day the morning after.
    public let promise: String?
    /// The numbers a health answer was given, as chips under it; empty otherwise.
    public let basis: [TalkBasis]?
    /// What it was told to do, in order (at most two); absent from an older server.
    public let actions: [TalkAction]?
    /// A plain command answered without the model: it didn't use up a turn.
    public let free: Bool?
}
