import SwiftUI
import PulselingKit

/// A touch is always free. The pet remembers the first shared activity of the day.
struct CompanionJournal: View {
    let state: CompanionDay
    let pond: PondState
    let submit: (String, String?) -> Void
    let edit: () -> Void
    let section: FieldTab
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var reaction = 0
    @State private var phase = 0
    @State private var expanded = false
    @State private var practice = false
    @State private var trick: String?
    @State private var photoDay: String?

    private var current: String { PondMove.localDay }
    private var school: String { pond.equipped.map(MoveBook.school) ?? state.style }
    private var finished: Bool { pond.records.contains { $0.date == current } }
    private var active: Bool { state.scheduled && !state.resting && !finished }
    private var taught: Bool { pond.lessons?.contains { $0.style == school && $0.learned != nil } == true }
    private var response: PetFigure.Action {
        if phase > 0, let trick {
            if trick == "nest" { return .sleepy }
            if trick == "sing" { return .talk }
            return phase == 1 ? .attack : .happy
        }
        if state.resting { return phase > 0 ? .sleepy : .sleep }
        if phase == 1 { return .happy }
        if phase == 2 { return school == "force" ? .attack : .talk }
        if finished { return .happy }
        return state.gentle ? .sleepy : .idle
    }
    private var line: String {
        if let photoDay, let r = pond.records.first(where: { $0.date == photoDay }) {
            return r.date + " · " + PondProgress.quantity(r.amount, r.kind)
        }
        if phase > 0, let trick { return SharedHabit.memory(trick) }
        if phase > 0 { return state.voice }
        if pond.duel?.done == false { return RivalMatch.name(pond.duel?.foe ?? 0) + " · " + SharedHabit.form(pond.duel?.form ?? "nest") }
        return state.title
    }

    var body: some View {
        VStack(spacing: 12) {
            if let d = pond.duel, !d.done {
                RivalMatch(pond: pond, look: .init(state.view.display), send: submit)
            } else if section == .growth {
                #if os(iOS)
                routine
                FieldRule()
                readings
                #else
                petAtHome
                #endif
            } else {
                petAtHome
            }
        }
        .task {
            let screen = UserDefaults.standard.string(forKey: "screen")
            #if os(watchOS)
            if screen == "growth" { expanded = true }
            #endif
            if screen == "companion" && UserDefaults.standard.bool(forKey: "autoTap") {
                for (pause, gesture) in [(900, "play"), (1630, "nest"), (590, "sing"), (1750, "nest")] {
                    do { try await Task.sleep(for: .milliseconds(pause)) } catch { return }
                    trick = gesture
                    reaction += 1
                }
            }
        }
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: expanded)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: practice)
        .onChange(of: pond.report) { _, _ in practice = true }
        .onChange(of: pond.records.first?.amount) { _, _ in
            if finished { photoDay = nil; reaction += 1 }
        }
        .onChange(of: pond.bond?.days) { _, _ in
            if pond.bond?.evolved == current { reaction += 1 }
        }
        .onChange(of: pond.equipped) { _, _ in trick = nil; reaction += 1 }
    }

    private var petAtHome: some View {
        VStack(spacing: 9) {
            if section == .home || pond.bond == nil {
                Button { trick = nil; photoDay = nil; reaction += 1 } label: { field }
                    .accessibilityIdentifier("partner.pet")
                    .buttonStyle(PetPress())
                    .accessibilityLabel(String(localized: "摸摸它") + " · " + line)
                    .sensoryFeedback(.selection, trigger: reaction)
                    .task(id: reaction) {
                        guard reaction > 0 else { return }
                        phase = 1
                        do {
                            try await Task.sleep(for: .milliseconds(380))
                            phase = 2
                            try await Task.sleep(for: .milliseconds(860))
                            phase = 0
                            photoDay = nil
                        } catch { return }
                    }
            }
            BondRoom(day: state, pond: pond, send: submit, arenaOpen: section == .rivals) { action in
                trick = action
                photoDay = nil
                reaction += 1
            }
            #if os(watchOS)
            routine
            #else
            if section == .home && (active || pond.plan == nil || state.resting) { routine }
            if section == .home, let record = pond.records.first(where: { $0.date == current }) {
                HStack {
                    Text(PondProgress.activity(record.kind)).font(FieldInk.type(16))
                    Spacer()
                    Text(PondProgress.quantity(record.amount, record.kind)).font(FieldInk.type(20))
                    Text("/ " + PondProgress.quantity(record.target, record.kind)).font(.footnote)
                }
            }
            #endif
        }
    }

    private var routine: some View {
        VStack(spacing: 10) {
            if let plan = pond.plan {
                summary(plan)
            } else if !state.resting {
                Button { edit() } label: {
                    Label(String(localized: "约好第一次出门"), systemImage: "shoeprints.fill")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }.buttonStyle(BookSlot(leather: true))
            }
            if let plan = pond.plan, active, let amount = PondProgress.amount(state.latest, kind: plan.kind),
               amount > 0, amount < plan.minimum {
                Button(String(localized: "今天到这")) { submit("finish", plan.kind) }
            }
            #if os(watchOS)
            Button { expanded.toggle() } label: {
                HStack {
                    Label(String(localized: "身体与成长"), systemImage: "heart.text.square.fill")
                    Spacer(minLength: 2)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }.frame(minHeight: 32).font(.subheadline.bold())
            }
            if expanded { readings }
            Button { practice.toggle() } label: {
                VStack(spacing: 4) {
                    Label(pond.equipped.map(MoveBook.name) ?? String(localized: "试招与对战"), systemImage: "bolt.shield.fill")
                        .font(.subheadline.bold())
                    if let r = pond.report {
                        Text(r.date + " · " + MoveBook.name(r.move) + "   \(r.hp)% / \(r.enemy)%").font(.caption.monospacedDigit())
                    }
                }.frame(maxWidth: .infinity, minHeight: 36)
            }
            if practice { PracticeRoom(pond: pond, look: .init(state.view.display), submit: submit) }
            #endif
        }
    }

    private var field: some View {
        VStack(spacing: 4) {
            Text(line).font(FieldInk.type(17)).monospacedDigit()
                .padding(.horizontal, 13).padding(.vertical, 5)
                .background(FieldCut().fill(Color.black.opacity(0.64)))
                .id(line).transition(.opacity)
                .multilineTextAlignment(.center).foregroundStyle(.white)
                .contentTransition(.opacity).fixedSize(horizontal: false, vertical: true)
            GeometryReader { box in
                let width = box.size.width
                let tall = box.size.height
                let delta: CGFloat = reduced || state.resting || trick == "nest" ? 0.0 : (phase == 1 ? (taught ? 0.20 : 0.30) : phase == 2 ? 0.09 : 0)
                if state.scheduled && !state.resting && !state.gentle {
                    ZStack {
                        Capsule().fill(Color.black.opacity(0.2)).frame(height: 12)
                            .padding(.horizontal, 8)
                        ForEach(0..<9, id: \.self) { i in
                            Rectangle().fill(i < marks ? Color(red: 1, green: 0.83, blue: 0.4) : Color.white.opacity(0.4))
                                .frame(width: 5, height: 5).position(x: width * (0.1 + 0.1 * CGFloat(i)), y: tall * 0.5)
                        }
                    }.offset(y: tall * 0.36)
                }
                PondArt(name: "world-lily")
                    .frame(width: tall * 0.32).position(x: width * 0.12, y: tall * 0.71)
                KeepsakeSprite(activity: trick ?? pond.bond?.form ?? state.request, phase: phase, reduced: reduced || state.resting)
                    .frame(width: width, height: tall)
                if let form = pond.bond?.form ?? pond.bond?.favorite {
                    Image(systemName: SharedHabit.icon(form))
                        .font(.caption.bold()).foregroundStyle(.yellow)
                        .position(x: width * 0.29, y: tall * 0.22)
                        .accessibilityHidden(true)
                }
                PetFigure(look: .init(state.view.display), size: tall, action: response)
                    .shadow(color: Color.black.opacity(0.22), radius: 0, y: 2)
                    .position(x: width * (0.45 + delta), y: tall * (phase == 1 && !reduced ? 0.39 : 0.5))
                    .animation(reduced ? nil : .spring(duration: 0.34, bounce: 0.19), value: phase)
            }
            .frame(height: fieldHeight)
            if let plan = pond.plan, !state.resting, state.scheduled, !state.gentle {
                let reading = pond.records.first(where: { $0.date == current })?.amount ?? PondProgress.amount(state.latest, kind: plan.kind)
                let value = reading.map { String($0) } ?? "—"
                Text(PondProgress.activity(plan.kind) + "   " + value + " / " + PondProgress.quantity(plan.target, plan.kind))
                    .font(.footnote.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
            }
        }
        .padding(10)
        .background { ForestPlace(place: state.resting ? 2 : 0) }
        .clipShape(FieldCut())
        .overlay { FieldCut().stroke(FieldInk.text.opacity(0.65), lineWidth: 2) .allowsHitTesting(false) }
        .contentShape(Rectangle())
    }

    private var fieldHeight: CGFloat {
        #if os(watchOS)
        64
        #else
        198
        #endif
    }

    private var marks: Int {
        guard let plan = pond.plan else { return 0 }
        let amount = pond.records.first(where: { $0.date == current })?.amount ?? PondProgress.amount(state.latest, kind: plan.kind) ?? 0
        return Int(9 * min(1, Double(amount) / Double(max(1, plan.target))))
    }

    @ViewBuilder private func summary(_ plan: PondPlan) -> some View {
        if let r = pond.records.first(where: { $0.date == current }) {
            if r.short {
                if section == .growth && r.source != "closed" && !state.resting && !state.gentle {
                    Text(String(localized: "离完整约定还差") + " " + PondProgress.quantity(r.target - r.amount, r.kind)).font(.footnote)
                }
                if r.source == "health" {
                    Button(String(localized: "今天到这")) { submit("close", nil) }
                }
            }
            if r.source == "manual" { Text(String(localized: "自己记录")).font(.caption) }
            if let l = pond.lessons?.first(where: { $0.last == current }) {
                Text(MoveBook.family(l.style) + " · " + (l.learned == nil ? "1 / 2" : MoveBook.memory(l.style)))
                    .font(.subheadline.bold())
            }
        } else if state.resting {
            if pond.skip == current && state.view.rest == nil { Button(String(localized: "恢复今天的约定")) { submit("resume", nil) } }
        } else if active {
            if state.gentle { Text(state.voice).font(.footnote) }
            if let amount = PondProgress.amount(state.latest, kind: plan.kind) {
                if amount >= plan.minimum {
                    Button(String(localized: "用今天的记录")) { submit("health", plan.kind) }
                }
            } else {
                Text(String(localized: "暂时没有匹配记录")).font(.footnote).foregroundStyle(.secondary)
            }
            Button(String(localized: "今天休息")) { submit("skip", nil) }
        }
        if let miss = pond.misses?.first, miss.date >= (pond.since ?? ""), miss.date > (pond.records.first?.date ?? ""),
           miss.kind == plan.kind, !state.resting {
            Text(miss.date + " · " + PondProgress.quantity(miss.amount, miss.kind) + " / " + PondProgress.quantity(miss.target, miss.kind))
                .foregroundStyle(.orange).font(.footnote.monospacedDigit())
            Text(String(localized: "上次差一点，换个时间？")).font(.footnote)
            Button(String(localized: "换个时间")) { edit() }
        }
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: 9) {
            let yesterday = CompanionDay.yesterday()
            let last = state.view.calendar.first { $0.date == yesterday }
            let sleep = last?.sleep
            let steps = state.steps
            Text(current + " · " + String(localized: "健康记录")).font(.caption).foregroundStyle(.secondary)
            if let checked = state.readAt, state.latest != nil {
                Text(checked, style: .time).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if let steps {
                let sample = state.view.calendar.filter { $0.date < current }.suffix(7).compactMap { $0.steps }
                if sample.count >= 3 {
                    let normal = sample.reduce(0,+) / sample.count
                    Text(String(localized: "最近完整日平均") + " (\(sample.count)) · " + PondProgress.quantity(normal, "steps"))
                }
                Text(PondProgress.quantity(steps, "steps")).font(.title3.bold())
                if !state.resting, !state.gentle, let goal = state.goal {
                    Text((steps >= goal ? String(localized: "超过目标") : String(localized: "离目标还差")) + "  " + PondProgress.quantity(abs(steps - goal), "steps"))
                        .foregroundStyle(steps >= goal ? Color.green : Color.primary)
                }
                let gain = 2 * min(1, Double(steps) / 10000)
                if state.latest?.worn == true {
                    Text(String(localized: "预计积累 · 体力和速度各") + " " + gain.formatted(.number.precision(.fractionLength(1))))
                }
            } else { Text(String(localized: "今天暂无步数")) }
            Divider()
            Text(yesterday + " · " + String(localized: "睡眠")).font(.caption).foregroundStyle(.secondary)
            if let sleep {
                Text("\(sleep / 60)h \(sleep % 60)m").font(.headline)
                let previous = state.view.calendar.filter { $0.date < yesterday }.suffix(7).compactMap { $0.sleep }
                if previous.count >= 3 {
                    let delta = sleep - previous.reduce(0,+) / previous.count
                    Text(String(localized: "相比前几晚平均") + " (\(previous.count))  " + String(format: "%+d min", delta))
                        .foregroundStyle(delta < 0 ? Color.orange : Color.primary)
                }
                if sleep >= 420 { Text(String(localized: "睡眠基础成长 · 防御与恢复各积累 1.5")) }
            } else { Text(String(localized: "这晚暂无记录")) }
            if let prep = state.view.prep, !prep.counted.isEmpty, prep.counted.last == yesterday {
                Divider()
                Text(String(localized: "首领战备")).font(.subheadline.bold())
                Text(prep.counted.map { String($0.suffix(5)) }.joined(separator: "  ")).font(.caption)
                Text(String(localized: "先手回合") + "  \(prep.lead ?? 0)   " + String(localized: "伤害加成") + " +\(prep.bonus)%")
            }
            if let training = last?.move {
                Text(String(localized: "昨天训练") + "  " + PondProgress.quantity(training, "walk"))
            }
            if let gain = last?.gain {
                Text(String(localized: "当天总成长") + "  +\(gain)").font(.headline)
            }
            if let pond = state.pond {
                let misses = (pond.misses ?? []).filter { $0.date >= (pond.since ?? "") }.prefix(7)
                if !misses.isEmpty {
                    let kept = pond.records.filter { $0.date >= (misses.last?.date ?? current) }
                    Text(String(localized: "最近未达最低量") + "  \(misses.count) / \(kept.count + misses.count)")
                }
                ForEach(pond.records.prefix(7), id: \.date) { item in
                    Button {
                        photoDay = item.date
                        reaction += 1
                    } label: {
                        HStack {
                            Text(String(item.date.suffix(5)))
                            Text(PondProgress.activity(item.kind))
                            Spacer(minLength: 0)
                            Text(PondProgress.quantity(item.amount, item.kind))
                        }.font(.footnote.monospacedDigit())
                    }.buttonStyle(.plain)
                }
            }
        }
        .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}
