import AppIntents
import PulselingKit
import SwiftUI
import WidgetKit

/// Tap the pet on the Home Screen: it's happy and hearts float up, without opening the app.
struct PetFromWidget: AppIntent {
    static let title: LocalizedStringResource = "摸摸它"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        let d = WidgetPets.defaults
        d.set(Date.now.timeIntervalSince1970, forKey: WidgetPets.atKey)
        d.set(d.integer(forKey: WidgetPets.countKey) + 1, forKey: WidgetPets.countKey)
        return .result()
    }
}

@main
struct PulselingPhoneWidgets: WidgetBundle {
    var body: some Widget {
        PhonePetWidget()
        StimulusWidget()
        PetControl()
        BossLiveActivity()
        CompanionLiveActivity()
    }
}

/// The pet on the Home Screen (small, medium) and the Lock Screen (the same accessory layouts as the watch face).
/// Tapping opens the app on 今天.
struct PhonePetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pet", provider: GlanceProvider()) { entry in
            PhoneGlanceView(entry: entry)
        }
        .configurationDisplayName("Pulseling")
        .description("你的宠物今天怎么样")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PhoneGlanceView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    /// Off in StandBy and wherever the system draws its own backdrop: no sky behind, so no white-on-sky text either.
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: GlanceEntry

    private var tint: Color { Palette.type(entry.glance.starter) }
    private var phase: SkyPhase { SkyPhase(entry) }
    /// Text and marks go white only over our own dark sky, in full colour.
    private var onDarkSky: Bool { phase.isDark && showsBackground && renderingMode == .fullColor }
    /// The real sky from this morning, only while it's still today (yesterday's rain isn't news).
    private var weather: String? {
        Calendar.current.isDate(entry.glance.updatedAt, inSameDayAs: entry.date) ? entry.glance.sky : nil
    }

    var body: some View {
        switch family {
        case .systemSmall: small.containerBackground(for: .widget) { background }
        case .systemMedium: medium.containerBackground(for: .widget) { background }
        case .systemLarge: large.containerBackground(for: .widget) { background }
        default: AccessoryGlanceView(entry: entry).containerBackground(.clear, for: .widget)
        }
    }

    /// The sky over the pet at this hour (dawn, the pet's own colour by day, dusk, evening, deep night while it
    /// sleeps), with this morning's weather drawn in.
    private var background: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: phase.colors(tint), startPoint: .top, endPoint: .bottom)
            WidgetSky(phase: phase, weather: weather)
        }
    }

    private var small: some View {
        VStack(spacing: 4) {
            HStack {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy)).widgetAccentable()
                Spacer()
            }
            petButton(size: 72)
                .frame(maxHeight: .infinity)
            EvolutionBar(glance: entry.glance, figure: 16)
        }
        .foregroundStyle(onDarkSky ? .white : .primary)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            petButton(size: 104)
            VStack(alignment: .leading, spacing: 6) {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy)).opacity(0.7).widgetAccentable()
                Text(entry.line).font(.headline).lineLimit(3).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                EvolutionBar(glance: entry.glance, figure: 20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(onDarkSky ? .white : .primary)
    }

    /// Its own little scene: the pet big on a hill, what it's saying over its head, and the way to its next form.
    private var large: some View {
        VStack(spacing: 10) {
            HStack {
                Group {
                    if let name = entry.glance.petName { Text("\(name) · ") + Text("第 \(entry.glance.dayNumber) 天") } else { Text("第 \(entry.glance.dayNumber) 天") }
                }
                .font(.subheadline.weight(.heavy))
                .widgetAccentable()
                Spacer()
            }
            Spacer(minLength: 0)
            Text(entry.line)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: .capsule)
            petButton(size: 150)
                .background(alignment: .bottom) {
                    Ellipse()
                        .fill((onDarkSky ? Color.white : tint).opacity(0.22))
                        .frame(width: 260, height: 60)
                        .offset(y: 26)
                }
            Spacer(minLength: 0)
            EvolutionBar(glance: entry.glance, figure: 30)
        }
        .foregroundStyle(onDarkSky ? .white : .primary)
    }

    /// The pet is a button: a tap makes it happy and sends hearts up (asleep, it just sleeps on).
    private func petButton(size: CGFloat) -> some View {
        Button(intent: PetFromWidget()) {
            PetFigure(look: entry.look, size: size, action: entry.action)
                .topper(entry.glance.topper, size: size)
                .overlay(alignment: .top) {
                    if entry.petted {
                        HStack(spacing: 2) {
                            Image(systemName: "heart.fill").font(.caption2).offset(y: 6)
                            Image(systemName: "heart.fill").font(.caption)
                            Image(systemName: "heart.fill").font(.caption2).offset(y: 4)
                        }
                        .foregroundStyle(.pink)
                        .widgetAccentable()
                        .offset(y: -8)
                        .transition(.push(from: .bottom).combined(with: .opacity))
                    }
                }
                .scaleEffect(entry.petted ? 1.06 : 1)
        }
        .buttonStyle(.plain)
        .disabled(entry.asleep)
    }
}

/// The bar fills toward a shadow of the form it grows into next. Grown up, there's nowhere left to go, so no bar.
struct EvolutionBar: View {
    let glance: Glance
    var figure: CGFloat = 18

    private var next: String? { ["baby": "juvenile", "juvenile": "adult"][glance.stage] }
    private var progress: Double { min(max(glance.progress, 0), 1) }

    var body: some View {
        if let next {
            HStack(spacing: 6) {
                ProgressView(value: progress).tint(Palette.good)
                // Its next form in the text colour, solid once it's almost there.
                Rectangle()
                    .frame(width: figure, height: figure)
                    .mask {
                        PetFigure(look: .pet(starter: glance.starter, stage: next, variant: nil, shiny: false), size: figure)
                    }
                    .opacity(progress >= 0.9 ? 1 : 0.45)
            }
            .widgetAccentable()
        }
    }
}

/// Where the sun is, by the entry's hour. Night is the pet's bedtime (GlanceProvider), so the two always agree.
enum SkyPhase {
    case dawn, day, dusk, evening, night

    init(_ entry: GlanceEntry) {
        let hour = Calendar.current.component(.hour, from: entry.date)
        if entry.asleep {
            self = .night
        } else {
            switch hour {
            case 6..<8: self = .dawn
            case 17..<20: self = .dusk
            case 20...: self = .evening
            default: self = .day
            }
        }
    }

    var isDark: Bool { self == .dusk || self == .evening || self == .night }

    func colors(_ tint: Color) -> [Color] {
        switch self {
        case .dawn: [Color(red: 1, green: 0.78, blue: 0.62).opacity(0.55), tint.opacity(0.22)]
        case .day: [tint.opacity(0.55), tint.opacity(0.18)]
        case .dusk: [Color(red: 0.86, green: 0.45, blue: 0.36), Color(red: 0.36, green: 0.24, blue: 0.48)]
        case .evening: [Color(red: 0.2, green: 0.22, blue: 0.44), Color(red: 0.09, green: 0.09, blue: 0.22)]
        case .night: [Color(red: 0.1, green: 0.12, blue: 0.26), Color(red: 0.04, green: 0.05, blue: 0.12)]
        }
    }
}

/// This morning's real sky, drawn still (a widget is a picture): a sun or moon when it's clear, clouds, rain, snow.
struct WidgetSky: View {
    let phase: SkyPhase
    let weather: String?

    private var overcast: Bool { ["cloudy", "rain", "storm", "snow"].contains(weather ?? "") }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if weather == "rain" || weather == "storm" {
                Color(white: 0.3).opacity(phase.isDark ? 0.15 : 0.22)
            }
            if !overcast {
                if phase.isDark {
                    Scatter(mark: .star, count: 26, band: 0.55).fill(.white.opacity(0.7))
                    Image(systemName: "moon.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color(red: 1, green: 0.95, blue: 0.78).opacity(0.85))
                        .padding(14)
                } else if weather == "clear" || phase == .dawn {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 1, green: 0.93, blue: 0.6).opacity(0.9), .clear], center: .center, startRadius: 0, endRadius: 80))
                        .frame(width: 160, height: 160)
                        .offset(x: 50, y: -50)
                }
            } else {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.white.opacity(phase.isDark ? 0.14 : 0.4))
                    .offset(x: 14, y: -10)
                Image(systemName: "cloud.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(.white.opacity(phase.isDark ? 0.1 : 0.3))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .offset(x: -8, y: 18)
            }
            switch weather ?? "" {
            case "rain", "storm":
                Scatter(mark: .drop, count: 34).stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            case "snow":
                Scatter(mark: .flake, count: 30).fill(.white.opacity(0.75))
            default:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .accessibilityHidden(true)
    }
}

/// A fixed scatter of raindrops, snowflakes or stars: the same every time it's drawn, so the widget doesn't flicker
/// from one refresh to the next.
struct Scatter: Shape {
    enum Mark { case drop, flake, star }
    let mark: Mark
    let count: Int
    /// How far down the marks reach (stars stay up in the sky).
    var band: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 33) / CGFloat(UInt64(1) << 31)
        }
        for _ in 0..<count {
            let x = rect.minX + next() * rect.width
            let y = rect.minY + next() * rect.height * band
            switch mark {
            case .drop:
                path.move(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x - 3, y: y + 9))
            case .flake, .star:
                let r = mark == .flake ? 1.2 + next() * 1.6 : 0.5 + next() * 0.9
                path.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        }
        return path
    }
}

/// A paw in Control Center and on the Lock Screen: a tap pets it, and the Home Screen pet lights up with hearts.
struct PetControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "pet-control") {
            ControlWidgetButton(action: PetFromWidget()) {
                Label("摸摸它", systemImage: "pawprint.fill")
            }
        }
        .displayName("摸摸它")
    }
}
