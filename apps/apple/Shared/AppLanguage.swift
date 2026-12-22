import Foundation

/// Use the app's resolved language for both SwiftUI labels and the text loaded from the demo or server.
enum AppLanguage {
    static var identifier: String {
        Bundle.main.preferredLocalizations.first { $0 != "Base" } ?? "en"
    }

    static var locale: Locale {
        let current = Locale.current
        let app = Locale(identifier: identifier)
        return current.language.isEquivalent(to: app.language) ? current : app
    }

    /// Shared/Demo/<kind>-<language>.json
    static var demoFileSuffix: String {
        let language = identifier
        if language.hasPrefix("zh") {
            return language.contains("Hant") || language.contains("TW") || language.contains("HK") ? "zh-hant" : "zh"
        }
        return ["ja", "ko"].first { language.hasPrefix($0) } ?? "en"
    }
}
