import PulselingKit
import SwiftUI

/// 数据: exactly what leaves the phone, in plain words (docs/design/03, the three promises). The row shown is what
/// HealthKit gives for yesterday after our rules, the same row POST /v1/days sends.
struct DataScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var day: DailyHealth?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    CardTitle("三个承诺")
                    promise("eye", "只读取，不写入你的健康数据")
                    promise("arrow.up.doc", "每天只上传一行算好的汇总，原始记录留在手机上，不上传位置")
                    promise("person", "永远跟你自己比，不跟别人比")
                }
                .card()

                VStack(alignment: .leading, spacing: 12) {
                    CardTitle("昨天上传的一行", trailing: day?.date)
                    if let day {
                        ForEach(rows(day), id: \.label) { row in
                            LabeledContent {
                                Text(row.value).monospacedDigit()
                            } label: {
                                Label(row.label, systemImage: row.icon)
                            }
                            .font(.subheadline)
                        }
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("还没有数据").foregroundStyle(Palette.muted)
                    }
                }
                .card()
                .animation(Motion.base, value: day)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("数据")
        .task { await load() }
    }

    private func promise(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text).font(.subheadline) } icon: { Image(systemName: icon).foregroundStyle(Palette.accent) }
    }

    private func load() async {
        if model.demo {
            day = Self.sample
            return
        }
        guard HealthReader.isAvailable else { return }
        loading = true
        defer { loading = false }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        day = try? await HealthReader().day(AppModel.dayString(yesterday))
    }

    private struct Row { let icon: String; let label: String; let value: String }

    private func rows(_ d: DailyHealth) -> [Row] {
        var out: [Row] = []
        let n = { (x: Double) in x.formatted(.number.precision(.fractionLength(0))) }
        out.append(Row(icon: "applewatch", label: String(localized: "戴了手表"), value: d.worn ? String(localized: "是") : String(localized: "否")))
        if let v = d.steps { out.append(Row(icon: "figure.walk", label: String(localized: "步数"), value: n(v))) }
        if let v = d.standHours { out.append(Row(icon: "figure.stand", label: String(localized: "站立"), value: String(localized: "\(n(v)) 小时"))) }
        if let v = d.activeEnergyKcal { out.append(Row(icon: "flame", label: String(localized: "活动能量"), value: "\(n(v)) kcal")) }
        if let v = d.sleepMinutes {
            out.append(Row(icon: "bed.double", label: String(localized: "睡眠"), value: Duration.seconds(v * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))))
        }
        if let v = d.restingHr { out.append(Row(icon: "heart", label: String(localized: "静息心率"), value: "\(n(v)) bpm")) }
        if let v = d.nightHrvMs { out.append(Row(icon: "waveform.path.ecg", label: String(localized: "夜间 HRV"), value: "\(n(v)) ms")) }
        let workout = (d.cardioMinutes ?? 0) + (d.strengthMinutes ?? 0) + (d.intervalMinutes ?? 0)
        out.append(Row(icon: "dumbbell", label: String(localized: "运动"), value: String(localized: "\(n(workout)) 分钟")))
        if let v = d.distanceKm { out.append(Row(icon: "map", label: String(localized: "距离"), value: "\(v.formatted(.number.precision(.fractionLength(1)))) km")) }
        return out
    }

    /// The first HealthKit fixture's expected row (Tests/PulselingKitTests/Fixtures/health-days.json).
    static let sample: DailyHealth = {
        var d = DailyHealth(date: "2026-11-24", worn: true)
        d.steps = 9876; d.standHours = 11; d.activeEnergyKcal = 513; d.flightsClimbed = 7
        d.sleepMinutes = 460; d.bedtimeMinutes = -40; d.deepSleepRatio = 0.2; d.nightHrvMs = 50; d.restingHr = 58
        d.highHrZoneMinutes = 10; d.intervalMinutes = 12; d.strengthMinutes = 25; d.highIntensityMinutes = 32; d.cardioMinutes = 30
        d.distanceKm = 7.46
        return d
    }()
}
