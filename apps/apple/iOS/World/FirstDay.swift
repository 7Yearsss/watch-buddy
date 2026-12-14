import SwiftUI

/// The first day after hatching (docs/design/20): it shows you round, no words — stroke it, the pond, the notice
/// board, then the book. Kept on the phone as the steps done, comma-separated; "done" once the book has been shut
/// with every stamp on its page, and for everyone from before there was a first day.
enum FirstDay {
    enum Step: String, CaseIterable { case pet, bathe, board, book }

    static let key = "firstDay"
    static let over = "done"

    static func done(_ s: String) -> Set<Step> {
        s == over ? Set(Step.allCases) : Set(s.split(separator: ",").compactMap { Step(rawValue: String($0)) })
    }

    /// The step it's showing now (nil: all done).
    static func next(_ s: String) -> Step? {
        let d = done(s)
        return Step.allCases.first { !d.contains($0) }
    }

    static func mark(_ s: String, _ step: Step) -> String {
        guard s != over else { return s }
        let d = done(s).union([step])
        return Step.allCases.filter(d.contains).map(\.rawValue).joined(separator: ",")
    }

    /// What the island points at for a step (the book is the book button's own hop).
    @MainActor static func guide(_ s: String) -> WorldEngine.Guide? {
        switch next(s) {
        case .pet: .pet
        case .bathe: .pond
        case .board: .board
        default: nil
        }
    }
}

/// The first day on today's page: four slots, each with what to do as a picture; done, the wax seal stamps it.
struct FirstDayStamps: View {
    let done: Set<FirstDay.Step>
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            ForEach(FirstDay.Step.allCases, id: \.self) { step in
                let on = done.contains(step)
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Paper.soft.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    icon(step).opacity(on ? 0.35 : 1)
                    if on, let seal = JournalArt.seal {
                        Image(uiImage: seal).interpolation(.none).resizable().frame(width: 30, height: 30)
                            .rotationEffect(.degrees(-12))
                            .transition(reduceMotion ? .opacity : .scale(scale: 1.8).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .accessibilityElement()
                .accessibilityLabel(Text(label(step)))
                .accessibilityValue(on ? Text("完成") : Text(""))
            }
        }
        .padding(10)
        .paperCard(padding: 0)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.35), value: done)
        .sensoryFeedback(.impact(weight: .medium), trigger: done.count)
        .onChange(of: done.count) { old, new in if new > old { JournalSound.stamp() } }
    }

    @ViewBuilder private func icon(_ step: FirstDay.Step) -> some View {
        switch step {
        case .pet: art("heart")
        case .bathe: Image(systemName: "drop.fill").font(.title3).foregroundStyle(Color(red: 0.3, green: 0.6, blue: 0.85))
        case .board: art("world-i-letter")
        case .book:
            if let closed = JournalArt.closed {
                Image(uiImage: closed).interpolation(.none).resizable().frame(width: 20, height: 25)
            }
        }
    }

    @ViewBuilder private func art(_ name: String) -> some View {
        if let ui = UIImage(named: name) { Image(uiImage: ui).interpolation(.none).resizable().frame(width: 22, height: 22) }
    }

    private func label(_ step: FirstDay.Step) -> LocalizedStringKey {
        switch step {
        case .pet: "摸摸它"
        case .bathe: "洗澡"
        case .board: "出门"
        case .book: "手账"
        }
    }
}
