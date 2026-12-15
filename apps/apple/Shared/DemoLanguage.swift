import Foundation

/// Which demo files (Shared/Demo/<kind>-<language>.json, made by apps/server/test/contract.test.ts) match the
/// language the app is showing, so a demo never mixes two languages on one screen.
enum DemoLanguage {
    static var current: String {
        let l = Bundle.main.preferredLocalizations.first ?? "en"
        if l.hasPrefix("zh") { return l.contains("Hant") || l.contains("TW") || l.contains("HK") ? "zh-hant" : "zh" }
        return ["ja", "ko"].first { l.hasPrefix($0) } ?? "en"
    }
}
