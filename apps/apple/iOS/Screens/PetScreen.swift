import PulselingKit
import SwiftUI

/// 宠物: who it is, how close the next evolution is (and, for a juvenile, which adult form to aim for), its stats and
/// rarity. Aiming is one tap and undone by tapping again; evolving only appears once it's actually possible.
struct PetScreen: View {
    @Bindable var model: AppModel
    let view: PetView

    private var d: PetDisplay { view.display }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 8) {
                    PetFigure(look: .init(d), size: 170)
                    Text(title).font(.title2.weight(.semibold))
                    HStack(spacing: 6) {
                        ForEach(Array(d.typeNames.enumerated()), id: \.offset) { i, name in
                            Pill(text: name, color: Palette.type(d.types[i]))
                        }
                        Pill(text: d.personalityName.localizedCapitalized)
                        if d.shiny { Pill(text: String(localized: "闪光"), color: .yellow) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)

                evolution
                stats
                rarity
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("宠物")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        if let variant = d.variantName, d.stage == .adult { return "\(d.stageName.localizedCapitalized) · \(variant)" }
        return d.stageName.localizedCapitalized
    }

    @ViewBuilder
    private var evolution: some View {
        let e = d.evolution
        VStack(alignment: .leading, spacing: 10) {
            if let next = e.nextStageName {
                CardTitle("进化", trailing: String(localized: "下一阶段：\(next.localizedCapitalized)"))
                ProgressBar(value: e.progress, color: Palette.good)
                Text(evolutionNote(ready: e.ready, barFull: e.barFull, days: e.daysInStage, minDays: e.minDays)).font(.subheadline).foregroundStyle(Palette.muted)
                if d.stage == .juvenile {
                    ForEach(e.options, id: \.variant) { option in
                        OptionRow(
                            name: option.name, met: option.met, isTarget: e.target == option.variant,
                            canEvolve: e.ready && option.met, busy: model.busy
                        ) { target in
                            Task { await model.setTarget(target ? option.variant : nil) }
                        } evolve: {
                            Task { await model.evolve(option.variant) }
                        }
                    }
                }
            } else {
                CardTitle("进化")
                Text("已经是最终形态。").foregroundStyle(Palette.muted)
            }
        }
        .card()
        .animation(Motion.base, value: e.target)
    }

    private func evolutionNote(ready: Bool, barFull: Bool, days: Int, minDays: Int) -> String {
        if ready { return String(localized: "可以进化了") }
        if barFull { return String(localized: "进度满了，再陪它 \(max(0, minDays - days)) 天") }
        return String(localized: "已经 \(days) 天（最少 \(minDays) 天）")
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("属性")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(d.stats, id: \.id) { stat in
                    GridRow {
                        Text(stat.name).font(.subheadline)
                        ProgressBar(value: Double(stat.value) / 150, color: Palette.type(d.starter.rawValue))
                        Text("\(stat.value)").font(.subheadline.monospacedDigit())
                            .contentTransition(.numericText(value: Double(stat.value)))
                            .gridColumnAlignment(.trailing)
                    }
                }
            }
            Text("状态加成 ×\(view.condition.formatted(.number.precision(.fractionLength(2))))，最近睡得好、动得多会更高，只加不减。")
                .font(.caption).foregroundStyle(Palette.muted)
        }
        .card()
    }

    private var rarity: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardTitle("稀有度", trailing: d.rarityName.localizedCapitalized)
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { i in
                    Image(systemName: i < d.rarityStars ? "star.fill" : "star")
                        .foregroundStyle(i < d.rarityStars ? .yellow : Palette.faint)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("\(d.rarityStars) 星"))
            Text("累计活跃 \(d.activeDays) 天。养成好习惯，进化时稀有度会升一档。").font(.caption).foregroundStyle(Palette.muted)
        }
        .card()
    }
}

/// One adult form a juvenile can aim for.
private struct OptionRow: View {
    let name: String
    let met: Bool
    let isTarget: Bool
    let canEvolve: Bool
    let busy: String?
    let setTarget: (Bool) -> Void
    let evolve: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.medium))
                if met { Label("已达标", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(Palette.good) }
            }
            Spacer()
            if canEvolve {
                Button("现在进化", action: evolve).primaryButtonSmall().disabled(busy != nil)
            }
            Button {
                setTarget(!isTarget)
            } label: {
                Label(isTarget ? LocalizedStringKey("目标") : LocalizedStringKey("设为目标"), systemImage: isTarget ? "scope" : "plus")
                    .contentTransition(.symbolEffect(.replace))
            }
            .secondaryButtonSmall()
            .disabled(busy != nil)
            .sensoryFeedback(.selection, trigger: isTarget)
        }
        .padding(10)
        .background(isTarget ? Palette.accent.opacity(0.1) : Palette.chip.opacity(0.6), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

extension View {
    @ViewBuilder
    func primaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent).controlSize(.small)
        } else {
            buttonStyle(.borderedProminent).controlSize(.small)
        }
    }
}
