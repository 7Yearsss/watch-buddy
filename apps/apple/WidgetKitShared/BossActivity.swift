#if os(iOS)
import ActivityKit
import Foundation

/// Boss day on the Lock Screen and in the Dynamic Island (docs/design/04: the boss waits all day). Started by the app
/// when a boss arrives, updated with the result after the fight, then it fades out.
struct BossActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// nil until fought; then whether it won.
        var won: Bool?
    }

    var bossSpecies: String
    var bossType: String
    var bossName: String
    var petStarter: String
    var petStage: String
    var petVariant: String?
}
#endif
