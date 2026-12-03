import SwiftUI

/// Assault, ambush, guard: one symbol and colour each, everywhere.
enum TacticLook {
    static func symbol(_ t: String) -> String {
        switch t {
        case "assault": "flame.fill"
        case "ambush": "wind"
        default: "shield.fill"
        }
    }

    static func color(_ t: String) -> Color {
        switch t {
        case "assault": Color(red: 0.93, green: 0.36, blue: 0.29)
        case "ambush": Color(red: 0.55, green: 0.42, blue: 0.93)
        default: Color(red: 0.25, green: 0.56, blue: 0.95)
        }
    }

    static let all = ["assault", "ambush", "guard"]
}
