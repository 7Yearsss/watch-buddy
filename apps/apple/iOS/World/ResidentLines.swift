import Foundation

/// What residents and visitors say (board 51; scripts/places/build_lines.py writes lines.json). Each species has a
/// personality; the line is picked by hearts (strangers, acquaintances, friends — who may say your pet's name), the
/// time of day, and a day you've walked a lot. The same all day, and a different one each day until the pool runs out.
enum ResidentLines {
    private struct Book: Decodable {
        let species: [String: String]
        let lines: [String: [String: [[String: String]]]]
    }

    @MainActor private static var book: Book? = Bundle.main.url(forResource: "lines", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(Book.self, from: $0) }

    private static var language: String {
        let l = Bundle.main.preferredLocalizations.first ?? "en"
        if l.hasPrefix("zh") { return l.contains("Hant") || l.contains("TW") || l.contains("HK") ? "zh-Hant" : "zh-Hans" }
        return ["ja", "ko"].first { l.hasPrefix($0) } ?? "en"
    }

    @MainActor static func say(_ species: String, hearts: Int, pet: String, steps: Double?, now: Date = .now) -> String? {
        guard let book, let kind = book.species[species], let lines = book.lines[kind] else { return nil }
        let hour = Calendar.current.component(.hour, from: now)
        let time = hour < 10 ? "m" : hour < 17 ? "d" : hour < 21 ? "e" : "n"
        var keys = hearts >= 3 ? ["f", "a"] : hearts >= 1 ? ["a"] : ["s"]
        keys.append(time)
        if (steps ?? 0) >= 8000 { keys.append("w") }
        let pool = keys.flatMap { lines[$0] ?? [] }
        guard !pool.isEmpty else { return nil }
        // Walks the pool a day at a time, from a place of its own per species: no repeat until it has all been said.
        let day = Int(now.timeIntervalSince1970 / 86400 + Double(TimeZone.current.secondsFromGMT(for: now)) / 86400)
        let start = species.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let line = pool[(day + start) % pool.count]
        let text = line[language] ?? line["en"] ?? ""
        return text.replacingOccurrences(of: "{pet}", with: pet)
    }
}
