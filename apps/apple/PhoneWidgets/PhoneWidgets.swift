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
        PetControl()
        BossLiveActivity()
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
    let entry: GlanceEntry

    private var tint: Color { Palette.type(entry.glance.starter) }

    var body: some View {
        switch family {
        case .systemSmall: small.containerBackground(for: .widget) { background }
        case .systemMedium: medium.containerBackground(for: .widget) { background }
        case .systemLarge: large.containerBackground(for: .widget) { background }
        default: AccessoryGlanceView(entry: entry).containerBackground(.clear, for: .widget)
        }
    }

    /// The pet's own colour by day; a deep night sky while it sleeps.
    private var background: some View {
        LinearGradient(
            colors: entry.asleep
                ? [Color(red: 0.1, green: 0.12, blue: 0.26), Color(red: 0.04, green: 0.05, blue: 0.12)]
                : [tint.opacity(0.55), tint.opacity(0.18)],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var small: some View {
        VStack(spacing: 4) {
            HStack {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy))
                Spacer()
            }
            petButton(size: 72)
                .frame(maxHeight: .infinity)
            ProgressView(value: entry.glance.progress).tint(Palette.good)
        }
        .foregroundStyle(entry.asleep ? .white : .primary)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            petButton(size: 104)
            VStack(alignment: .leading, spacing: 6) {
                Text("第 \(entry.glance.dayNumber) 天").font(.caption.weight(.heavy)).opacity(0.7)
                Text(entry.line).font(.headline).lineLimit(3).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                ProgressView(value: entry.glance.progress).tint(Palette.good)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(entry.asleep ? .white : .primary)
    }

    /// Its own little scene: the pet big on a hill, what it's saying over its head, and the way to its next form.
    private var large: some View {
        VStack(spacing: 10) {
            HStack {
                Group {
                    if let name = entry.glance.petName { Text("\(name) · ") + Text("第 \(entry.glance.dayNumber) 天") } else { Text("第 \(entry.glance.dayNumber) 天") }
                }
                .font(.subheadline.weight(.heavy))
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
                        .fill((entry.asleep ? Color.white : tint).opacity(0.22))
                        .frame(width: 260, height: 60)
                        .offset(y: 26)
                }
            Spacer(minLength: 0)
            ProgressView(value: entry.glance.progress).tint(Palette.good)
        }
        .foregroundStyle(entry.asleep ? .white : .primary)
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
