import SwiftUI

/// What it would like to go and do (docs/design/45 §5): asked in talk ("那我去送信？"), or its own idea for the day
/// (board.pick). Nothing happens until yes; the cross, or leaving it, lets it go. One card at a time, over the talk
/// button, so the island stays usable around it.
struct AskCard: View {
    struct Ask: Equatable, Hashable {
        /// work, study or trip
        let tool: String
        let arg: String
    }

    let ask: Ask
    let busy: Bool
    let yes: () -> Void
    let no: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Art(tool: ask.tool, arg: ask.arg).frame(width: 30, height: 30)
            label
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Paper.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button(action: yes) {
                Text("好").frame(minWidth: 36)
            }
            .mainButtonSmall()
            .disabled(busy)
            Button(action: no) {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(Text("不用"))
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Paper.card))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ChipPaper.rim, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.18), radius: 0, y: 3)
        .accessibilityElement(children: .contain)
    }

    /// What it is, and where or which: 打工 · 送信, 上课 · 体力, 旅行 · 海边.
    private var label: Text {
        let dot = Text(verbatim: " · ")
        switch ask.tool {
        case "work": return Text("打工") + dot + Text(Board.job(ask.arg))
        case "study": return Text("上课") + dot + Text(Board.course(ask.arg))
        default: return Text("旅行") + dot + Text(Trips.name(ask.arg))
        }
    }

    /// The little picture for a job, a class or a trip (also on today's choice of two).
    struct Art: View {
        let tool: String
        let arg: String
        var body: some View {
            switch tool {
            case "work":
                if let ui = UIImage(named: Board.jobArt(arg)) {
                    Image(uiImage: ui).interpolation(.none).resizable().scaledToFit()
                }
            case "study": PixelIcon(name: Board.coursePixel(arg), size: 26)
            default: PixelIcon(name: Trips.pixel(arg), size: 26)
            }
        }
    }
}
