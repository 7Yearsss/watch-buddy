import SwiftUI
import PulselingKit

struct PondEditor: View {
    let recordOnly: Bool
    let save: (PondPlan, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var plan: PondPlan
    @State private var amount: Int

    init(plan: PondPlan?, recordOnly: Bool, save: @escaping (PondPlan, Int) -> Void) {
        self.recordOnly = recordOnly
        self.save = save
        let weekday = PondProgress.weekday(.now)
        let draft = plan ?? PondPlan(kind: "walk", target: 10, minimum: 5,
                                    weekdays: [weekday, (weekday+1)%7+1, (weekday+3)%7+1].sorted(), hour: 12)
        _plan = State(initialValue: draft)
        _amount = State(initialValue: draft.target)
    }

    private var steps: Bool { plan.kind == "steps" }
    private var limit: Int { steps ? 100000 : 360 }
    private var increment: Int { steps ? 100 : 1 }

    var body: some View {
        NavigationStack {
            Form {
                if recordOnly {
                    Section(PondProgress.activity(plan.kind)) {
                        Stepper(PondProgress.quantity(amount, plan.kind), value: $amount, in: plan.minimum...limit, step: increment)
                        Text("只用于个人故事").font(.footnote)
                    }
                } else {
                    Section("今天想做什么？") {
                        Picker("活动", selection: $plan.kind) {
                            ForEach(["walk","steps","strength","cardio","interval","other"], id: \.self) { kind in
                                Text(PondProgress.activity(kind)).tag(kind)
                            }
                        }
                        .onChange(of: steps) { _, isSteps in
                            plan.target = isSteps ? 3000 : 10
                            plan.minimum = isSteps ? 1000 : 5
                        }
                        Stepper("目标 \(PondProgress.quantity(plan.target, plan.kind))",
                                value: $plan.target, in: increment...limit, step: increment)
                            .onChange(of: plan.target) { _, n in plan.minimum = min(n, plan.minimum) }
                        Stepper("短版 \(PondProgress.quantity(plan.minimum, plan.kind))",
                                value: $plan.minimum, in: increment...max(increment, plan.target), step: increment)
                        Text(steps ? "按全天累计步数" : "按当天最长一条同类训练").font(.footnote)
                    }
                    Section("每周") {
                        let labels = Calendar.current.shortWeekdaySymbols
                        ForEach(1...7, id: \.self) { day in
                            Button {
                                if plan.weekdays.contains(day) { plan.weekdays.removeAll { $0 == day } }
                                else { plan.weekdays.append(day); plan.weekdays.sort() }
                            } label: {
                                HStack {
                                    Text(labels[day % 7])
                                    Spacer()
                                    if plan.weekdays.contains(day) { Image(systemName: "checkmark.circle.fill") }
                                }
                            }
                        }
                        Stepper("约在 \(plan.hour) 点", value: $plan.hour, in: 0...23)
                    }
                }
                Button(recordOnly ? "记下这一次" : "约好了") {
                    save(plan, amount)
                    dismiss()
                }.disabled(plan.weekdays.isEmpty)
            }
            .navigationTitle(recordOnly ? "自己记录" : "我的约定")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }
}
