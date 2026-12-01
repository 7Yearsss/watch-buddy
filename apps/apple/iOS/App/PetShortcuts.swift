import AppIntents
import PulselingKit
import SwiftUI

/// Ask Siri or Spotlight how it's doing: the pet and its line for right now, from the glance the app keeps in the app
/// group, without opening the app.
struct PetStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "它今天怎么样"
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let glance = GlanceStore(appGroup: AppInfo.appGroup).load() ?? .placeholder
        let line = glance.short ?? String(localized: "第 \(glance.dayNumber) 天")
        return .result(dialog: IntentDialog(stringLiteral: line), view: PetSnippet(glance: glance))
    }
}

struct PetSnippet: View {
    let glance: Glance

    var body: some View {
        HStack(spacing: 14) {
            PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 72)
            VStack(alignment: .leading, spacing: 6) {
                Text(glance.petName ?? String(localized: "第 \(glance.dayNumber) 天")).font(.headline)
                ProgressView(value: glance.progress).tint(Palette.good)
            }
        }
        .padding()
    }
}

struct PulselingShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PetStatusIntent(),
            phrases: ["\(.applicationName) 今天怎么样", "How is my \(.applicationName)", "\(.applicationName)"],
            shortTitle: "它今天怎么样",
            systemImageName: "pawprint.fill"
        )
    }
}
