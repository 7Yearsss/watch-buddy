import SwiftUI
import PulselingKit
#if os(iOS)
import UserNotifications
#endif

struct PondPanel: View {
    let view: PetView
    let day: DailyHealth?
    let demo: Bool
    let send: (PondMove) async -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var logging = false
    @State private var saving = false
    @State private var failed = false
    @State private var sailing = false
    @State private var crossing = Crossing()
    @State private var pilot: Task<Void, Never>?
    @State private var preview: PondState?
    @State private var boatName = ""
    @State private var feedback = ""
    #if os(iOS)
    @AppStorage(PondReminder.key) private var reminders = false
    @State private var denied = false
    #endif

    private var pond: PondState {
        if demo {
            if let preview { return preview }
            let stage = UserDefaults.standard.integer(forKey: "pondStage")
            var sample = PondState(revision: 0, records: [], outings: stage, deliveries: 0)
            if stage > 1 { sample.leaf = "wide" }
            if stage > 2 { sample.rope = "branch" }
            if stage > 3 { sample.dock = "reeds" }
            return sample
        }
        return view.world?.pond ?? PondState(revision: 0, records: [], outings: 0, deliveries: 0)
    }

    private var canFinish: Bool { pond.outings >= 3 && pond.rope != nil }
    private var goal: String { pond.deliveries.isMultiple(of: 2) ? "reeds" : "inlet" }
    private var today: String { PondMove.localDay }
    private var nextVisit: String? {
        guard let plan = pond.plan, view.rest == nil else { return nil }
        let calendar = Calendar.current
        for offset in 1...7 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: .now),
                  plan.weekdays.contains(PondProgress.weekday(date)) else { continue }
            return calendar.weekdaySymbols[calendar.component(.weekday, from: date) - 1] + " " + String(format: "%02d:00", plan.hour)
        }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(spacing: panelSpacing) {
                #if os(iOS)
                Text(pond.boat ?? String(localized: "池塘摆渡"))
                    .font(.title2.bold())
                #endif
                PondScene(pond: pond, look: .init(view.display), personality: view.display.personality,
                          course: crossing, sailing: sailing)
                if !feedback.isEmpty {
                    Text(feedback).font(.subheadline.bold()).foregroundStyle(.secondary)
                }
                if sailing { controls } else {
                    chapter
                    Divider()
                    agreement
                    history
                }
                if failed {
                    Text("进度有变化或网络断开，请刷新后再试").font(.footnote).foregroundStyle(.orange)
                }
                if saving { ProgressView() }
            }
            .multilineTextAlignment(.center)
            .buttonStyle(.bordered)
            .tint(Color(red: 0.07, green: 0.55, blue: 0.49))
            .padding(.horizontal, 12)
            .padding(.vertical, panelSpacing)
            .disabled(saving)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: sailing)
        }
        .onDisappear { stopPilot() }
        .sheet(isPresented: $editing) {
            PondEditor(plan: pond.plan, recordOnly: false) { plan, _ in
                submit("plan", plan: plan)
            }
        }
        .sheet(isPresented: $logging) {
            PondEditor(plan: pond.plan, recordOnly: true) { plan, amount in
                submit("manual", choice: plan.kind, amount: amount)
            }
        }
        #if os(iOS)
        .background(Color(uiColor: .secondarySystemBackground))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
        }
        #endif
    }

    private var panelSpacing: CGFloat {
        #if os(watchOS)
        6
        #else
        14
        #endif
    }

    @ViewBuilder private var chapter: some View {
        if pond.leaf == nil {
            if pond.outings == 0 {
                Text("对岸的小家伙迷路了。陪我出去一趟，找片叶子造船吧？")
            } else {
                Text("第一趟 · 哪片叶子能载我过河？")
                Button("宽叶 · 第一次不随水流漂移") { submit("leaf", choice: "wide") }
                Button("卷叶 · 顺流时加速一次") { submit("leaf", choice: "curl") }
            }
        } else {
            if pond.rope == nil {
                if pond.outings < 2 {
                    Text("船总在打转。下次出门，找根绳子吧。")
                    Button("换一片叶子") { submit("leaf", choice: pond.leaf == "wide" ? "curl" : "wide") }
                } else {
                    Text("第二趟 · 绳子绑在哪儿？")
                    Button("绑船尾 · 捞小旗，靠岸自动刹住") { submit("rope", choice: "stern") }
                    Button("绑树枝 · 见居民，借力横渡一次") { submit("rope", choice: "branch") }
                }
            } else if pond.dock == nil {
                #if os(iOS)
                if canFinish {
                    Text("第三趟 · 带它回家，选一边建码头")
                } else {
                    Text(pond.rope == "stern" ? "捞到一面小旗！下次带它回家。" : "它在芦苇后面！下次带它回家。")
                }
                #endif
            } else {
                Text(pond.dock == "reeds" ? "芦苇码头" : "宝箱湾码头").font(.headline)
                Text("已送达 \(pond.deliveries) 次")
                Text(goal == "reeds" ? "委托 · 送小家伙去左岸" : "委托 · 把包裹送到右岸")
            }
            Button {
                feedback = ""
                crossing = Crossing()
                sailing = true
            } label: {
                Text(canFinish ? (pond.dock == nil ? "送它回家" : "接下委托") : "试航")
                    .frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large)
            if pond.boat == nil {
                TextField("给小船起名", text: $boatName)
                    #if os(iOS)
                    .textFieldStyle(.roundedBorder)
                    #endif
                if !boatName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("写在船上") { submit("boat", choice: boatName) }
                        .disabled(boatName.utf16.count > 24)
                }
            }
        }
    }

    @ViewBuilder private var agreement: some View {
        if view.rest != nil {
            Text("在休息 · 小船会等你")
        } else if let plan = pond.plan {
            let scheduled = plan.weekdays.contains(PondProgress.weekday(.now))
            if let record = pond.records.first(where: { $0.date == today }) {
                Label(record.short ? "短版完成" : "约定完成", systemImage: "checkmark.seal.fill")
                Text(PondProgress.activity(record.kind) + " · " + PondProgress.quantity(record.amount, record.kind))
            } else if pond.skip == today {
                Button("恢复今天的约定") { submit("resume") }
            } else if scheduled {
                Text(PondProgress.activity(plan.kind) + " · " + PondProgress.quantity(plan.target, plan.kind))
                    .font(.headline.monospacedDigit())
                if plan.minimum < plan.target {
                    Text("短版 \(PondProgress.quantity(plan.minimum, plan.kind)) 也算一次").font(.footnote)
                }
                if let amount = PondProgress.amount(day, kind: plan.kind) {
                    ProgressView(value: min(1, Double(amount) / Double(max(1, plan.target))))
                    Text("已记录 " + PondProgress.quantity(amount, plan.kind))
                    if amount >= plan.minimum {
                        Button("用今天的记录") { submit("health", choice: plan.kind, amount: amount) }
                    }
                } else { Text("暂时没有匹配记录").font(.footnote) }
                Button("自己记录") { logging = true }
                Button("今天休息") { submit("skip") }
            } else { Text("今天自由活动") }
            if let nextVisit {
                Text("下次 · \(nextVisit) · \(PondProgress.activity(plan.kind))").font(.footnote).foregroundStyle(.secondary)
            }
            Button("调整约定") { editing = true }
            #if os(iOS)
            if !demo {
                Toggle("在 \(plan.hour) 点提醒", isOn: $reminders)
                    .onChange(of: reminders) { _, on in
                        Task {
                            if on {
                                let allowed = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                                denied = allowed != true
                                if denied { reminders = false }
                            }
                            await PondReminder.update(view)
                        }
                    }
                if denied { Text("请在系统设置中允许通知").font(.footnote) }
            }
            #endif
        } else {
            Button("和它约好下一次出门") { editing = true }.buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder private var history: some View {
        if !pond.records.isEmpty {
            Divider()
            let start = Calendar.current.date(byAdding: .day, value: 1 - PondProgress.weekday(.now), to: .now) ?? .now
            let monday = PondMove.dateKey(start)
            let week = pond.records.filter { $0.date >= monday && $0.date <= today }
            let shortCount = week.filter { $0.short }.count
            let manualCount = week.filter { $0.source == "manual" }.count
            Text("本周 · 完整 \(week.count - shortCount) 次 · 短版 \(shortCount) 次")
                .font(.subheadline.bold())
            if manualCount > 0 {
                Text("其中自己记录 \(manualCount) 次").font(.caption).foregroundStyle(.secondary)
            }
            Text("一起出门 \(pond.outings) 次").font(.headline)
            ForEach(pond.records.prefix(7), id: \.date) { r in
                VStack(spacing: 3) {
                    Text(r.date + " · " + PondProgress.activity(r.kind))
                    Text(PondProgress.quantity(r.amount, r.kind) + " / " + PondProgress.quantity(r.target, r.kind))
                    Text(r.source == "manual" ? "自己记录" : "健康记录").foregroundStyle(.secondary)
                }.font(.caption.monospacedDigit())
            }
        }
    }

    @ViewBuilder private var controls: some View {
        if pond.dock != nil && crossing.destination == nil {
            Text(goal == "reeds" ? "小家伙要去左岸" : "包裹要送到右岸").font(.subheadline.bold())
        }
        if let end = crossing.destination {
            Text(end == "reeds" ? "抵达左岸 · 芦苇丛" : "抵达右岸 · 宝箱湾")
            if canFinish && pond.dock == nil {
                Button("在这里建码头") { submit("dock", choice: end) }.buttonStyle(.borderedProminent)
            } else if pond.dock != nil {
                if end == goal {
                    Button("交付委托") { submit("deliver", choice: end) }.buttonStyle(.borderedProminent)
                } else { Text("送错岸啦，再试一次？") }
            }
            Button("重新出发") { crossing = Crossing() }
        } else if pilot != nil {
            Button("接过船桨") { stopPilot() }
        } else {
            if crossing.grounded { Text("搁浅了，换个方向试试") }
            let drift = crossing.drift(pond)
            Text(drift == 0 ? "水面平静" : drift > 0 ? "水流向右 →" : "← 水流向左")
            HStack(spacing: 4) {
                ForEach([-1,0,1], id: \.self) { stroke in
                    let next = crossing.next(stroke, pond: pond)
                    Button { crossing = next } label: {
                        VStack {
                            Image(systemName: stroke == 0 ? "arrow.up" : stroke < 0 ? "arrow.up.left" : "arrow.up.right")
                            Text(next.grounded ? "浅滩" : ["左","中","右"][next.lane]).font(.caption)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }
            if pond.rope == "branch" && !crossing.swung {
                Button("拉绳横渡") { crossing = crossing.next(crossing.lane == 0 ? 2 : -2, pond: pond) }
            }
            HStack {
                Button("你来划 · 左岸") { steer("reeds") }
                Button("你来划 · 右岸") { steer("inlet") }
            }
            .font(.footnote.bold())
        }
        Button("回岸边") { stopPilot(); sailing = false; crossing = Crossing() }
    }

    private func stopPilot() {
        pilot?.cancel()
        pilot = nil
    }

    private func steer(_ end: String) {
        let boat = pond
        let start = crossing.route(to: end, pond: boat) == nil ? Crossing() : crossing
        guard let path = start.route(to: end, pond: boat) else { return }
        crossing = start
        pilot = Task { @MainActor in
            for stroke in path {
                do { try await Task.sleep(for: .milliseconds(reduced ? 90 : 410)) } catch { return }
                crossing = crossing.next(stroke, pond: boat)
            }
            pilot = nil
        }
    }

    private func submit(_ op: String, choice: String? = nil, amount: Int? = nil, plan: PondPlan? = nil) {
        guard !saving else { return }
        failed = false
        saving = true
        Task { @MainActor in
            defer { saving = false }
            if demo {
                var sample = pond
                switch op {
                case "plan": sample.plan = plan
                case "manual", "health": sample.outings += 1
                case "leaf": sample.leaf = choice
                case "rope": sample.rope = choice
                case "dock": sample.dock = choice
                case "boat": sample.boat = choice
                case "deliver": sample.deliveries += 1
                case "skip": sample.skip = today
                default: sample.skip = nil
                }
                preview = sample
            } else if !(await send(PondMove(view, op, choice: choice, amount: amount, plan: plan))) {
                failed = true
                return
            }
            if op == "dock" || op == "deliver" {
                sailing = false
                crossing = Crossing()
                feedback = op == "dock" ? String(localized: "学会划船了！") : String(localized: "送到了！")
                Sound.win.play()
            }
        }
    }
}
