#if os(iOS)
import ActivityKit
import Foundation

/// The pet keeping you company in the Dynamic Island (Settings › Dynamic Island): today's steps towards the walking
/// wish (or 8,000). Started when the app opens on a day the goal isn't reached, moved along as steps come in, and
/// gone once the goal is reached (after a cheer) or the day ends.
struct CompanionAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var steps: Int
        var goal: Int
    }

    var petStarter: String
    var petStage: String
    var petVariant: String?
    /// The day it is for, "yyyy-MM-dd".
    var day: String
}
#endif
