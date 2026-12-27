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
    var openPractice = false
    var readAt: Date? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var tab: FieldTab = .home

    private var section: FieldTab {
        if pond.duel?.done == false { return .rivals }
        return tab
    }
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
            let screen = UserDefaults.standard.string(forKey: "screen")
            if ["practice", "growth", "rival", "form"].contains(screen ?? "") {
                sample.plan = PondPlan(kind: "walk", target: 10, minimum: 5, weekdays: [1,2,3,4,5,6,7], hour: 12)
                let first = PondMove.dateKey(Calendar.current.date(byAdding: .day, value: -3, to: .now) ?? .now)
                let second = CompanionDay.yesterday()
                sample.records = [
                    .init(date: today, kind: "walk", target: 10, amount: 8, source: "health", short: true),
                    .init(date: second, kind: "walk", target: 10, amount: 10, source: "health", short: false),
                    .init(date: first, kind: "walk", target: 10, amount: 12, source: "health", short: false)
                ]
                sample.lessons = [.init(style: "step", first: first, learned: second, days: 2, last: second)]
                sample.equipped = "brake"
                sample.bond = PetBond(days: 3, last: today, favorite: "nest", wish: "nest", first: first,
                    form: "nest", evolved: second, play: 1, nest: 2, sing: 0, wins: 2, rivals: 3, streak: 1, bouts: 4)
                sample.outings = 3
                sample.report = PracticeReport(move: "brake", foe: "strike", date: today, won: true,
                    turns: 5, hp: 29, enemy: 0, blocked: 8, bonus: 7, opening: "attack",
                    shields: 0, borrowed: false, learned: second)
            }
            if screen == "form" {
                sample.bond?.days = 6
                sample.bond?.play = 3
                sample.bond?.nest = 3
                sample.bond?.first = PondMove.dateKey(Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now)
            }
            if screen == "companion" {
                sample.plan = PondPlan(kind: "walk", target: 10, minimum: 5, weekdays: [1,2,3,4,5,6,7], hour: 12)
                sample.records = [
                    .init(date: today, kind: "walk", target: 10, amount: 8, source: "health", short: true),
                    .init(date: CompanionDay.yesterday(), kind: "walk", target: 10, amount: 10, source: "health", short: false)
                ]
                let before = PondMove.dateKey(Calendar.current.date(byAdding: .day, value: -4, to: .now) ?? .now)
                sample.records.append(.init(date: before, kind: "strength", target: 8, amount: 8, source: "health", short: false))
                sample.outings = 3
                sample.lessons = [.init(style: "step", first: CompanionDay.yesterday(), days: 1, last: CompanionDay.yesterday())]
            }
            if screen == "rival" {
                sample.duel = PartnerDuel(foe: 2, turn: 3, hp: 6, enemy: 10, energy: 3, rage: 1,
                    intent: "guard", form: "nest", move: "brake", used: false, done: false, won: false, log: [
                        .init(order: "charge", rival: "guard", dealt: 0, taken: 0, saved: 0, gift: false, skill: false),
                        .init(order: "jab", rival: "jab", dealt: 2, taken: 3, saved: 0, gift: false, skill: false)
                    ])
            }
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
            return date.formatted(.dateTime.weekday(.wide)) + " " + String(format: "%02d:00", plan.hour)
        }
        return nil
    }

    var body: some View {
        #if os(iOS)
        VStack(spacing: 0) {
            header
            FieldRule()
            if !sailing && pond.duel?.done != false {
                FieldIndex(tab: $tab)
                FieldRule()
            }
            pages
        }
        .padding(.leading, 23).padding(.trailing, 21)
        .padding(.top, 5).padding(.bottom, 14)
        .background { FieldPaper().ignoresSafeArea() }
        .foregroundStyle(Paper.ink)
        .environment(\.inJournal, true)
        .environment(\.closeJournal, JournalCloser(close: { dismiss() }))
        .environment(\.colorScheme, .light)
        .toggleStyle(SealToggleStyle())
        .toolbar(.hidden, for: .navigationBar)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(8)
        .onAppear {
            guard demo else {
                if openPractice { tab = .practice }
                return
            }
            switch UserDefaults.standard.string(forKey: "screen") {
            case "practice": tab = .practice
            case "growth": tab = .growth
            case "pond": tab = .pond
            default: tab = openPractice ? .practice : .home
            }
        }
        #else
        pages.onAppear {
            if demo && UserDefaults.standard.string(forKey: "screen") == "pond" { tab = .pond }
        }
        #endif
    }

    #if os(iOS)
    private var header: some View {
        HStack(spacing: 7) {
            JournalCloseButton()
            Text(section.label).font(FieldInk.type(23)).foregroundStyle(Paper.ink)
            Spacer(minLength: 1)
            Text(Date.now.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)))
                .font(FieldInk.type(14)).foregroundStyle(Paper.soft)
        }
    }
    #endif

    private var wristPractice: Bool {
        #if os(watchOS)
        openPractice || (demo && UserDefaults.standard.string(forKey: "screen") == "practice")
        #else
        false
        #endif
    }

    private var pages: some View {
        ScrollView {
            VStack(spacing: panelSpacing) {
                if !sailing && section != .pond {
                    if section == .practice || wristPractice {
                        PracticeRoom(pond: pond, look: .init(view.display), submit: { op, choice in submit(op, choice: choice) })
                    } else {
                        CompanionJournal(state: CompanionDay(view: view, row: day, sample: pond, readAt: readAt), pond: pond, submit: { op, choice in
                            let amount = ["health","finish"].contains(op) ? choice.flatMap { PondProgress.amount(day, kind: $0) } : nil
                            submit(op, choice: choice, amount: amount)
                        }, edit: { editing = true }, section: section)
                        if pond.duel?.done != false {
                            #if os(iOS)
                            if section == .growth { agreement }
                            #else
                            if pond.plan != nil { agreement }
                            Button { tab = .pond } label: {
                                Label(PondProgress.title(pond), systemImage: "sailboat.fill")
                                    .frame(maxWidth: .infinity, minHeight: 34)
                            }
                            #endif
                        }
                    }
                }
                if section == .pond || sailing {
                    #if os(watchOS)
                    if !sailing { Button(String(localized: "返回")) { tab = .home } }
                    #endif
                    if let boat = pond.boat { Text(boat).font(FieldInk.type(18)) }
                    PondScene(pond: pond, look: .init(view.display), personality: view.display.personality,
                              course: crossing, sailing: sailing)
                    if !feedback.isEmpty {
                        Text(feedback).font(.subheadline.bold()).foregroundStyle(.secondary)
                    }
                    if sailing { controls } else {
                        chapter
                        Divider()
                        history
                    }
                }
                if failed && demo { Text(String(localized: "演示中仅供查看")).font(.footnote) }
                else if failed {
                    Text("进度有变化或网络断开，请刷新后再试").font(.footnote).foregroundStyle(.orange)
                }
                if saving { ProgressView() }
            }
            .multilineTextAlignment(.center)
            .buttonStyle(BookSlot())
            .tint(FieldInk.red)
            #if os(watchOS)
            .padding(.horizontal, 10)
            #else
            .padding(.horizontal, 4)
            .foregroundStyle(Paper.ink)
            .transition(reduced ? .opacity : .opacity.combined(with: .offset(y: 6)))
            #endif
            .padding(.vertical, panelSpacing)
            .disabled(saving)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: sailing)
        }
        .onDisappear { stopPilot() }
        .onChange(of: pond.duel?.done) { _, done in
            if done != nil { tab = .rivals }
        }
        .id(section)
        .animation(reduced ? nil : .easeOut(duration: 0.21), value: section)
        .onChange(of: pond.report) { _, report in
            if report?.won == true { Sound.win.play() }
        }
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
    }

    private var panelSpacing: CGFloat {
        #if os(watchOS)
        4
        #else
        12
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
        if let plan = pond.plan {
            if view.rest == nil && pond.skip != today && plan.weekdays.contains(PondProgress.weekday(.now))
                && !pond.records.contains(where: { $0.date == today }) {
                Button("自己记录") { logging = true }
            }
            if let nextVisit {
                Text(String(localized: "下次") + " · " + nextVisit + " · " + PondProgress.activity(plan.kind)).font(.footnote).foregroundStyle(.secondary)
            }
            Button(String(localized: "调整约定")) { editing = true }
            if let r = pond.records.first(where: { $0.date == today && $0.source == "manual" }) {
                Text(String(localized: "自己记录") + " · " + PondProgress.quantity(r.amount, r.kind)).font(.caption)
            }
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
        if demo && ["care","duel","finish","spar","equip","unequip","health","manual","close"].contains(op) {
            failed = true
            return
        }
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
