import Foundation

/// What the phone's world screen and the watch's window both work out the same way.
extension WorldEngine {
    /// Morning 5–8, day until 19, night after.
    static func timeOfDay(_ date: Date) -> TimeOfDay {
        let h = Calendar.current.component(.hour, from: date)
        return h >= 5 && h < 8 ? .dawn : h >= 8 && h < 19 ? .day : .night
    }

    /// The pet's sheets without the action: "pet-water-juvenile", "pet-fire-adult-dragon".
    static func sheetBase(_ look: PetFigure.Look) -> String {
        switch look {
        case .pet(let starter, let stage, let variant, _):
            stage == "adult" ? "pet-\(starter)-adult-\(variant ?? "pure")" : "pet-\(starter)-\(stage)"
        case .egg(let type): "pet-\(type)-baby"
        case .wild: "pet-water-juvenile"
        }
    }

    /// A day's steps past 15,000 count half toward the world's growth (as on the server).
    static func growth(_ steps: Double) -> Double { steps <= 15_000 ? max(0, steps) : 15_000 + (steps - 15_000) / 2 }
}
