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

/// "Hey Siri, goodnight": the promise is kept (as from the bedtime notification) and it curls up to sleep in the
/// snippet, without opening the app.
struct GoodnightIntent: AppIntent {
    static let title: LocalizedStringResource = "晚安"
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        _ = try? await PulselingService(tokens: KeychainTokenStore()).goodnight()
        let glance = GlanceStore(appGroup: AppInfo.appGroup).load() ?? .placeholder
        return .result(dialog: IntentDialog(stringLiteral: String(localized: "晚安 🌙")), view: PetSnippet(glance: glance, asleep: true))
    }
}

struct PetSnippet: View {
    let glance: Glance
    var asleep = false

    var body: some View {
        HStack(spacing: 14) {
            PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 72, action: asleep ? .sleep : .idle)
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
            phrases: ["\(.applicationName) 今天怎么样", "\(.applicationName) 今天怎麼樣", "How is my \(.applicationName)", "How is \(.applicationName) today",
                      "\(.applicationName) は今日どう", "\(.applicationName) 오늘 어때"],
            shortTitle: "它今天怎么样",
            systemImageName: "pawprint.fill"
        )
        AppShortcut(
            intent: GoodnightIntent(),
            phrases: ["跟\(.applicationName)说晚安", "跟\(.applicationName)說晚安", "\(.applicationName) 晚安", "Say goodnight to \(.applicationName)",
                      "\(.applicationName) におやすみ", "\(.applicationName) 잘 자"],
            shortTitle: "晚安",
            systemImageName: "moon.zzz.fill"
        )
    }
}
