import PulselingKit
import SwiftUI

/// Today and last night against the usual (docs/design/32, board ㉕). Each habit is its pixel icon and a segmented
/// bar: the white tick in the middle is the usual day, so a bar past it is more than usual. No words; a tap on a row
/// shows today's number and the usual one. Always On keeps the icons and bars, dimmed, without numbers; Reduce
/// Motion puts the bars straight in place.

/// One habit on the wrist: its echo type's icon and colour, what today's row holds of it, and the usual.
struct WatchHabit: Identifiable {
    let id: String
    /// What it is, in a word (步数, 睡眠…): the icon alone left people guessing.
    let label: LocalizedStringKey
    let icon: String
    let color: Color
    let today: Double?
    let usual: Double
    /// How the numbers read (steps, minutes, hours…).
    let format: (Double) -> String

    /// 0…1 of the bar, the usual at the middle.
    var fill: Double {
        guard let today, usual > 0 else { return 0 }
        return min(1, max(0, today / (usual * 2)))
    }

    static func day(_ d: DailyHealth?, usual u: PetView.UsualPayload) -> [WatchHabit] {
        let count = { (v: Double) in Int(v.rounded()).formatted() }
        let minutes = { (v: Double) in "\(Int(v.rounded()))′" }
        return [
            WatchHabit(id: "grass", label: "步数", icon: "Boot", color: Color(red: 0.35, green: 0.66, blue: 0.35), today: d?.steps, usual: u.steps, format: count),
            WatchHabit(id: "fire", label: "能量", icon: "Fireball", color: Color(red: 0.88, green: 0.48, blue: 0.17), today: d?.activeEnergyKcal, usual: u.activeEnergyKcal, format: count),
            WatchHabit(id: "fighting", label: "力量", icon: "Punch", color: Color(red: 0.79, green: 0.29, blue: 0.25), today: d?.strengthMinutes ?? (d == nil ? nil : 0), usual: u.strengthMinutes, format: minutes),
            WatchHabit(id: "flying", label: "有氧", icon: "BookWind", color: Color(red: 0.25, green: 0.66, blue: 0.6), today: d?.cardioMinutes ?? (d == nil ? nil : 0), usual: u.cardioMinutes, format: minutes),
            WatchHabit(id: "electric", label: "高心率", icon: "BookThunder", color: Color(red: 0.91, green: 0.72, blue: 0.29), today: d?.highHrZoneMinutes ?? (d == nil ? nil : 0), usual: u.highHrZoneMinutes, format: minutes),
            WatchHabit(id: "ground", label: "爬楼", icon: "RockSpike", color: Color(red: 0.6, green: 0.42, blue: 0.23), today: d?.flightsClimbed, usual: u.flightsClimbed, format: count),
        ]
    }

    static func night(_ d: DailyHealth?, usual u: PetView.UsualPayload) -> [WatchHabit] {
        let hours = { (v: Double) in "\(Int(v) / 60)h\(String(format: "%02d", Int(v) % 60))′" }
        return [
            WatchHabit(id: "water", label: "睡眠", icon: "Moon", color: Color(red: 0.3, green: 0.5, blue: 0.84), today: d?.sleepMinutes, usual: u.sleepMinutes, format: hours),
            WatchHabit(id: "shadow", label: "深睡", icon: "OrbDarkness", color: Color(red: 0.48, green: 0.32, blue: 0.78), today: d?.deepSleepRatio, usual: u.deepSleepRatio, format: { "\(Int(($0 * 100).rounded()))%" }),
        ]
    }
}

/// A pixel icon bundled with the watch (Watch/Icons, the journal's CC0 Ninja Adventure icons).
struct WatchIcon: View {
    let name: String
    var size: CGFloat = 20

    var body: some View {
        Group {
            if let ui = UIImage(named: "pi-\(name)") {
                Image(uiImage: ui).interpolation(.none).resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Ten cells, the usual at the middle as a white tick.
struct HabitBar: View {
    let fill: Double
    let color: Color
    var tick = true
    var height: CGFloat = 8
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { i in
                Rectangle().fill(Double(i) < (fill * 10).rounded() ? color.opacity(dimmed ? 0.55 : 1) : Color.white.opacity(0.14))
            }
        }
        .frame(height: height)
        .overlay {
            if tick {
                Rectangle().fill(.white.opacity(dimmed ? 0.5 : 0.95)).frame(width: 2, height: height + 6)
            }
        }
    }
}

/// One row: the icon, what it is and today's number, the bar under them; tapped, the usual number too.
private struct HabitRow: View {
    let habit: WatchHabit
    let open: Bool
    let shown: Bool
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            WatchIcon(name: habit.icon, size: 20)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(habit.label).foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                    if !dimmed {
                        Text(verbatim: habit.today.map(habit.format) ?? "—").foregroundStyle(.white)
                    }
                }
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                HabitBar(fill: shown ? habit.fill : 0, color: habit.color)
                if open, !dimmed {
                    HStack(spacing: 4) {
                        Rectangle().fill(.white).frame(width: 2, height: 9)
                        Text("平常")
                        Spacer(minLength: 2)
                        Text(verbatim: habit.format(habit.usual))
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .padding(.vertical, open ? 4 : 0)
        .padding(.horizontal, open ? 4 : 0)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(open && !dimmed ? 0.08 : 0)))
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(habit.label))
        .accessibilityValue(Text(verbatim: habit.today.map { "\(habit.format($0)) / \(habit.format(habit.usual))" } ?? "—"))
    }
}

/// Rows that fill in once, one after another; tap one to see its numbers (tap again or another to move on).
struct HabitRows: View {
    let habits: [WatchHabit]
    var spacing: CGFloat = 10
    @State private var open: String?
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(habits.enumerated()), id: \.element.id) { i, h in
                HabitRow(habit: h, open: open == h.id, shown: shown)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.5).delay(Double(i) * 0.05), value: shown)
                    .onTapGesture {
                        withAnimation(.snappy(duration: 0.22)) { open = open == h.id ? nil : h.id }
                    }
            }
        }
        .sensoryFeedback(.selection, trigger: open)
        .onAppear { shown = true }
    }
}

/// Today, below the wish: the six daytime habits (docs/design/32 已定 3).
struct TodayHabitsPage: View {
    let habits: [WatchHabit]

    var body: some View {
        ScrollView {
            HabitRows(habits: habits)
                .padding(.horizontal, 4)
                .padding(.top, 4)
        }
    }
}

/// Last night, after the morning card: how long it slept and how deep, against the usual.
struct LastNightPage: View {
    let habits: [WatchHabit]
    let look: PetFigure.Look

    var body: some View {
        VStack(spacing: 12) {
            PetFigure(look: look, size: 62, action: .idle)
            HabitRows(habits: habits, spacing: 12)
                .padding(.horizontal, 6)
        }
    }
}

/// The week's weakness on the boss page: the habit's icon, its gauge and what it adds today.
struct WeaknessStrip: View {
    let echo: String
    let blocks: Int
    let bonus: Int

    private static let icons = ["grass": "Boot", "water": "Moon", "shadow": "OrbDarkness", "fire": "Fireball", "fighting": "Punch", "flying": "BookWind", "electric": "BookThunder", "ground": "RockSpike"]

    var body: some View {
        HStack(spacing: 6) {
            WatchIcon(name: Self.icons[echo] ?? "BookWind", size: 18)
            HabitBar(fill: Double(blocks) / 10, color: Color(red: 1, green: 0.84, blue: 0.42), tick: false, height: 7)
            Text(verbatim: "+\(bonus)%")
                .font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(red: 1, green: 0.84, blue: 0.42))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("弱点"))
        .accessibilityValue(Text(verbatim: "\(blocks)/10, +\(bonus)%"))
    }
}
