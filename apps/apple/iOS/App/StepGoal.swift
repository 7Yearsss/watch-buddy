import Foundation

/// Your own daily step goal (Settings would hide it; it lives on the steps sheet, where the number is). Unset, the goal
/// is the guideline's 7,000. It moves the Today ring, the steps sheet, the Data page's goal line and the Dynamic
/// Island; the week's guideline ring, the beans and the dots stay on the guideline, so the game is the same for all.
enum StepGoal {
    static let key = "stepGoal"
    static let step = 500
    static let range = 2_000...30_000

    /// The goal you set, if any.
    static var chosen: Int? {
        let v = UserDefaults.standard.integer(forKey: key)
        return v > 0 ? v : nil
    }

    static func goal(guideline: Int?) -> Int { chosen ?? guideline ?? 7_000 }

    /// A goal from your own last four weeks: the top of your usual range (a day you beat about one in four times),
    /// rounded to 500. A goal you reach some days but not every day is the kind that keeps people walking.
    static func suggested(usual: [Int]?) -> Int? {
        guard let usual, usual.count == 2, usual[1] > 0 else { return nil }
        let rounded = Int((Double(usual[1]) / Double(step)).rounded()) * step
        return min(range.upperBound, max(range.lowerBound, rounded))
    }
}
