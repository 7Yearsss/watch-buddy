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
