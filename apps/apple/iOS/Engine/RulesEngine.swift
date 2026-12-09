import Foundation
import JavaScriptCore
import PulselingKit

/// The game's rules on the phone (docs/design/18, "数据规则"): packages/engine itself, bundled into engine.js
/// (scripts/engine-phone.mjs) and run in JavaScriptCore, so what the phone works out during the day is what the server
/// settles the next morning. Only JSON crosses; health data never leaves the phone this way.
@MainActor
final class RulesEngine {
    static let shared = RulesEngine()

    private let engine: JSValue?

    private init() {
        guard let url = Bundle.main.url(forResource: "engine", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let context = JSContext() else {
            engine = nil
            return
        }
        context.exceptionHandler = { _, error in
            #if DEBUG
            print("engine.js:", error?.toString() ?? "?")
            #endif
        }
        context.evaluateScript(source, withSourceURL: url)
        let value = context.objectForKeyedSubscript("PulselingEngine")
        engine = value?.isUndefined == false ? value : nil
    }

    /// One visitor the day's draw brings to a place (packages/engine lure.ts `Visit`).
    struct Visit: Decodable, Equatable {
        let species: String
        let spot: String
        /// Local hour it turns up (fractional).
        let hour: Double
        let shiny: Bool
        let ate: String?
        /// The keepsake from its home it came for, and took.
        var took: String? = nil
    }

    struct LureInput: Encodable {
        let userId: String
        let date: String
        let spots: [String: [String]]
        let echoes: [String: Double]
        let weekly: Double
        let shinyOdds: Double
        /// Befriended residents of the places, in the server's order: one drops in some days.
        var friends: [String] = []
        /// An open place's keepsake → who from there might come for it (packages/game lands.ts keepsakeGuests).
        var keepsakes: [String: [String]] = [:]
    }

    /// The day's visitors to what's set out: the very draw the server settles the next morning.
    func visits(_ input: LureInput) -> [Visit] {
        guard let engine, let json = try? String(decoding: JSONEncoder().encode(input), as: UTF8.self),
              let out = engine.invokeMethod("visits", withArguments: [json])?.toString(),
              let data = out.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([Visit].self, from: data)) ?? []
    }

    /// Heartbeat beans today has earned so far.
    /// `usualSleep`: your usual night in minutes (a good night is seven hours or half an hour over it).
    /// `rest`: this morning's readiness was low, so resting earns the workout beans too.
    func beans(_ today: DailyHealth, usualSleep: Double? = nil, rest: Bool = false) -> Int {
        guard let engine, let json = try? String(decoding: JSONEncoder().encode(today), as: UTF8.self) else { return 0 }
        return Int(engine.invokeMethod("beans", withArguments: [json, usualSleep ?? 0, rest])?.toInt32() ?? 0)
    }

    /// Today so far against your usual: one echo per type in -1…1 (0 is usual). `history`: the days before today.
    func todayEchoes(_ today: DailyHealth, history: [DailyHealth]) -> [String: Double] {
        let encoder = JSONEncoder()
        guard let engine,
              let todayJSON = try? String(decoding: encoder.encode(today), as: UTF8.self),
              let historyJSON = try? String(decoding: encoder.encode(history), as: UTF8.self),
              let out = engine.invokeMethod("todayEchoes", withArguments: [todayJSON, historyJSON])?.toString(),
              let data = out.data(using: .utf8),
              let echoes = try? JSONDecoder().decode([String: Double].self, from: data) else { return [:] }
        return echoes
    }
}
