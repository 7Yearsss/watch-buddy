import SwiftUI
import PulselingKit

struct PondEditor: View {
    let recordOnly: Bool
    let save: (PondPlan, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var plan: PondPlan
    @State private var amount: Int
    @Environment(\.accessibilityReduceMotion) private var reduced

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

    private func flip(_ day: Int) {
        if plan.weekdays.contains(day) {
            plan.weekdays.removeAll { $0 == day }
        } else {
            plan.weekdays.append(day)
            plan.weekdays.sort()
        }
    }

    private var weekdayStamps: some View {
        let names = Calendar.current.shortWeekdaySymbols
        #if os(iOS)
        let columns = [GridItem(.adaptive(minimum: 43), spacing: 3)]
        #else
        let columns = [GridItem(.adaptive(minimum: 50), spacing: 3)]
        #endif
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(1...7, id: \.self) { day in
                let marked = plan.weekdays.contains(day)
                Button { flip(day) } label: {
                    VStack(spacing: 4) {
                        Text(names[day % 7]).font(FieldInk.type(14))
                            .fixedSize(horizontal: false, vertical: true)
                        Image(systemName: marked ? "checkmark" : "minus")
                            .font(.caption.bold()).foregroundStyle(marked ? FieldInk.red : FieldInk.quiet)
                            .contentTransition(reduced ? .opacity : .symbolEffect(.replace))
                    }.frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(BookSlot(marked: marked))
                .accessibilityLabel(Calendar.current.weekdaySymbols[day % 7])
                .accessibilityAddTraits(marked ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: plan.weekdays)
        .animation(reduced ? nil : .easeOut(duration: 0.15), value: plan.weekdays)
    }

    var body: some View {
        NavigationStack {
            Form {
                if recordOnly {
                    Section(PondProgress.activity(plan.kind)) {
                        Stepper(PondProgress.quantity(amount, plan.kind), value: $amount, in: plan.minimum...limit, step: increment)
                        Text("只用于个人故事").font(.footnote)
                    }
                    #if os(iOS)
                    .listRowBackground(Paper.card)
                    #endif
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
                    #if os(iOS)
                    .listRowBackground(Paper.card)
                    #endif
                    Section("每周") {
                        weekdayStamps
                        Stepper("约在 \(plan.hour) 点", value: $plan.hour, in: 0...23)
                    }
                    #if os(iOS)
                    .listRowBackground(Paper.card)
                    #endif
                }
                Button(recordOnly ? "记下这一次" : "约好了") {
                    save(plan, amount)
                    dismiss()
                }
                .buttonStyle(BookSlot(leather: true))
                .disabled(plan.weekdays.isEmpty)
                #if os(iOS)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                #endif
            }
            #if os(iOS)
            .scrollContentBackground(.hidden)
            .background { FieldPaper().ignoresSafeArea() }
            .tint(FieldInk.red)
            .environment(\.inJournal, true)
            .environment(\.colorScheme, .light)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationTitle(recordOnly ? "自己记录" : "我的约定")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }
}
