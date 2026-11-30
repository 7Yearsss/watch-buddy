import Observation
import PulselingKit
import SwiftUI

@main
struct PulselingWatchApp: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            if model.screen == "faces" {
                FacesPreview(glance: model.glance)
            } else if model.screen == "cheer" {
                ZStack {
                    RadialGradient(colors: [Palette.type("fire"), .black], center: .center, startRadius: 10, endRadius: 200).ignoresSafeArea()
                    CheerBurst(look: .pet(starter: model.glance.starter, stage: model.glance.stage, variant: model.glance.variant, shiny: false))
                    VStack { Spacer(); Text("跑完啦！").font(.headline.weight(.heavy)) }.padding(.bottom, 6)
                }
            } else if model.screen == "boss-fight", let view = model.view {
                WatchBossPage(view: view, autoplay: true)
            } else {
                WatchHome(model: model)
            }
        }
    }
}

/// What the watch shows. Live: the glance the phone saved in the App Group (the token handover and GET /v1/game come
/// in S4). Demo (`-demo YES`): the same 24-day game as the phone's demo, for CI screenshots.
@MainActor
@Observable
final class WatchModel {
    var view: PetView?
    var glance: Glance
    let screen: String?
    var page: Int

    init(defaults: UserDefaults = .standard) {
        screen = defaults.string(forKey: "screen")
        page = ["pet": 0, "morning": 1, "wish": 2, "boss": 3][defaults.string(forKey: "screen") ?? ""] ?? 0
        let language = Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "zh" : "en"
        if defaults.bool(forKey: "demo"),
           let url = Bundle.main.url(forResource: "pet-\(language)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let demo = try? JSONDecoder().decode(PetView.self, from: data) {
            view = demo
            glance = Glance(demo)
        } else {
            glance = GlanceStore(appGroup: AppInfo.appGroup).load() ?? .placeholder
        }
    }
}

/// Three pages turned with the crown (docs/design/11, 手表 App): the pet, this morning, today's wish.
struct WatchHome: View {
    @Bindable var model: WatchModel

    var body: some View {
        NavigationStack {
            pages
        }
    }

    private var pages: some View {
        TabView(selection: $model.page) {
            PetPage(glance: model.glance).tag(0)
            if let card = model.view?.card {
                MorningPage(card: card).tag(1)
            }
            if let wish = model.view?.wish {
                WishPage(label: wish.label, short: wish.short, target: wish.target, soFar: wish.target * 0.68).tag(2)
            }
            if let view = model.view, view.battle != nil {
                WatchBossPage(view: view, startCharge: model.screen == "boss" ? 0.8 : 0).tag(3)
            }
        }
        .tabViewStyle(.verticalPage)
    }
}

/// The pet, its line for right now, and how close the next evolution is. Tap it and it's happy for a moment.
struct PetPage: View {
    let glance: Glance

    /// Asleep late at night, otherwise awake (its full mood needs the day's data, which comes with S4).
    private var mood: PetFigure.Action {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 6 || h >= 23 ? .sleep : .idle
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().stroke(Palette.faint.opacity(0.35), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: glance.progress)
                    .stroke(Palette.good, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                LivePet(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 92, mood: mood, greet: true)
            }
            .frame(width: 116, height: 116)
            if let short = glance.short {
                Text(short).font(.footnote.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .glassCapsule()
            }
        }
        .navigationTitle(Text("第 \(glance.dayNumber) 天"))
        .containerBackground(Palette.type(glance.starter).opacity(0.35).gradient, for: .tabView)
    }
}

/// This morning, one thing: how much it grew, as a ring filling toward the next evolution, and the surprise in a
/// line. The phone has the whole story.
struct MorningPage: View {
    let card: MorningCard
    @State private var shown = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Palette.good.opacity(0.25), lineWidth: 7)
                Circle().trim(from: 0, to: shown ? card.to : card.from)
                    .stroke(Palette.good, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("+\(shown ? Int(card.gain) : 0)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: shown ? card.gain : 0))
            }
            .frame(width: 104, height: 104)
            Text(card.surprise.short).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2)
        }
        .navigationTitle("今天早上")
        .onAppear { withAnimation(.smooth(duration: 1.0).delay(0.2)) { shown = true } }
        .sensoryFeedback(.success, trigger: shown)
    }
}

/// Today's wish and the day so far.
struct WishPage: View {
    let label: String
    let short: String
    let target: Double
    let soFar: Double

    var body: some View {
        VStack(spacing: 8) {
            Gauge(value: min(1, soFar / target)) {
                Image(systemName: "figure.walk")
            } currentValueLabel: {
                Text(soFar.formatted(.number.notation(.compactName))).font(.caption2)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(Palette.accent)
            .scaleEffect(1.4)
            .padding(.vertical, 14)
            Text(short).font(.headline).multilineTextAlignment(.center)
            Text("还差 \(Int(max(0, target - soFar))) 步").font(.footnote).foregroundStyle(.secondary)
        }
        .navigationTitle(Text(label))
    }
}

/// The four watch-face complications side by side, as the widget extension draws them (for screenshots).
struct FacesPreview: View {
    let glance: Glance

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(.white.opacity(0.12))
                        Circle().trim(from: 0, to: glance.progress)
                            .stroke(Palette.good, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                        PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 40)
                    }
                    .frame(width: 56, height: 56)
                    Text("\(glance.dayNumber)").font(.title2.monospacedDigit())
                }
                HStack(spacing: 8) {
                    PetFigure(look: .pet(starter: glance.starter, stage: glance.stage, variant: glance.variant, shiny: false), size: 44)
                    VStack(alignment: .leading) {
                        Text("第 \(glance.dayNumber) 天").font(.headline)
                        Text(glance.short ?? "Pulseling").font(.caption).lineLimit(2)
                    }
                }
                .padding(8)
                .background(.white.opacity(0.1), in: .rect(cornerRadius: 12))
                Text(glance.short ?? "Pulseling").font(.caption).lineLimit(1)
            }
            .padding(.horizontal, 6)
        }
    }
}
