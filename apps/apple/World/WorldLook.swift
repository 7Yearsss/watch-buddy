import Foundation

/// What the phone's world screen and the watch's window both work out the same way.
extension WorldEngine {
    /// Morning 5–8, day until 19, night after.
    static func timeOfDay(_ date: Date) -> TimeOfDay {
        let h = Calendar.current.component(.hour, from: date)
        return h >= 5 && h < 8 ? .dawn : h >= 8 && h < 19 ? .day : .night
    }

    /// The pet's sheets without the action: "pet-water-juvenile", "pet-fire-adult-capybara".
    static func sheetBase(_ look: PetFigure.Look) -> String {
        switch look {
        case .pet(let starter, let stage, let variant, _):
            stage == "adult" ? "pet-\(starter)-adult-\(PetFigure.adultKey(variant))" : "pet-\(starter)-\(stage)"
        case .egg(let type): "pet-\(type)-baby"
        case .wild: "pet-water-juvenile"
        }
    }

    /// The season where you are, by the calendar (meteorological: March–May is spring in the north). Time zones in
    /// the southern hemisphere get it the other way round.
    nonisolated static func season(_ date: Date, zone: TimeZone = .current) -> WorldMap.Season {
        let m = Calendar.current.component(.month, from: date)
        let south = ["Australia/", "Pacific/Auckland", "Pacific/Chatham", "America/Argentina", "America/Santiago", "America/Sao_Paulo",
                     "America/Montevideo", "America/Asuncion", "America/La_Paz", "America/Lima", "Africa/Johannesburg",
                     "Africa/Maputo", "Africa/Harare", "Africa/Windhoek", "Indian/Mauritius", "Indian/Antananarivo"]
            .contains { zone.identifier.hasPrefix($0) }
        let north: WorldMap.Season = switch m {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
        guard south else { return north }
        return switch north {
        case .spring: .autumn
        case .summer: .winter
        case .autumn: .spring
        case .winter: .summer
        }
    }

    /// Tonight's moon: which of the eight phases (0 new, 4 full) and how much of it is lit (0…1), from a known new
    /// moon and the synodic month.
    nonisolated static func moon(_ date: Date) -> (phase: Int, lit: Double) {
        let month = 29.530588853, known = Date(timeIntervalSince1970: 947_182_440)  // 2000-01-06 18:14 UTC
        var age = (date.timeIntervalSince(known) / 86_400).truncatingRemainder(dividingBy: month)
        if age < 0 { age += month }
        let phase = Int((age / month * 8).rounded()) % 8
        return (phase, (1 - cos(2 * .pi * age / month)) / 2)
    }

    /// A day's steps past 15,000 count half toward the world's growth (as on the server).
    static func growth(_ steps: Double) -> Double { steps <= 15_000 ? max(0, steps) : 15_000 + (steps - 15_000) / 2 }
}
