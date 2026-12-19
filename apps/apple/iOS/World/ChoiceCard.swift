import SwiftUI

/// Today's choice of two (docs/design/56 §3): the class and the shift side by side, each with what it gets and what it
/// costs, so the day's main decision is a real one. Its own pick carries a small mark; nothing happens until you tap
/// one, and the cross (or leaving it) lets it go, like the single ask it replaces.
struct ChoiceCard: View {
    struct Look: Equatable, Hashable {
        let kind: String
        let id: String
        let gain: Int
        let grade: String?
        let beansMin: Int?
        let beansMax: Int?
        let opensJob: String?
        let opensLeft: Int?
        let full: Int
        let suggested: Bool
    }

    let options: [Look]
    let busy: Bool
    let go: (Look) -> Void
    let no: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("今天去哪？")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Paper.soft)
                Spacer()
                Button(action: no) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text("都不去"))
            }
            ForEach(options, id: \.self) { o in
                row(o)
                if o != options.last { Rectangle().fill(ChipPaper.rim.opacity(0.5)).frame(height: 1) }
            }
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.top, 2).padding(.bottom, 8)
        .frame(maxWidth: 360)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Paper.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.18), radius: 0, y: 3)
        .accessibilityElement(children: .contain)
    }

    private func row(_ o: Look) -> some View {
        HStack(spacing: 10) {
            AskCard.Art(tool: o.kind, arg: o.id).frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    title(o).font(.subheadline.weight(.semibold)).foregroundStyle(Paper.ink)
                    if o.suggested {
                        Text("它想去").font(.caption2.weight(.semibold)).foregroundStyle(Paper.night)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Paper.night.opacity(0.12)))
                    }
                }
                .lineLimit(1)
                gets(o).font(.caption).foregroundStyle(Paper.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Button { go(o) } label: { Text("去").frame(minWidth: 36) }
                .mainButtonSmall()
                .disabled(busy)
                .accessibilityLabel(Text("去") + Text(verbatim: " ") + title(o))
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ o: Look) -> Text {
        let dot = Text(verbatim: " · ")
        return o.kind == "work" ? Text("打工") + dot + Text(Board.job(o.id)) : Text("上课") + dot + Text(Board.course(o.id))
    }

    /// What it gets, from the rules: the class's points at today's grade and the job it leads to; the shift's beans
    /// for walking; then how hungry it comes home.
    private func gets(_ o: Look) -> Text {
        let hungry = Text(verbatim: " · ") + Text("饱腹 -\(o.full)")
        if o.kind == "work" {
            return Text("每走 1000 步 +\(o.gain) 豆，最多 \(o.beansMax ?? 15)") + hungry
        }
        var t = Text("\(o.grade ?? "B") 等 · +\(o.gain)")
        if let job = o.opensJob, let left = o.opensLeft {
            t = t + Text(verbatim: " · ") + (left == 0 ? Text("上完能做\(Text(Board.job(job)))") : Text("再 \(left) 节能做\(Text(Board.job(job)))"))
        }
        return t + hungry
    }
}
