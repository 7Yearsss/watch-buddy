import PulselingKit
import SwiftUI

/// The soft Plus invitation (docs/design/06, decision 68): the server says when (the day it first wants to talk, the
/// first weekly letter, the first evolution), the journal shows one quiet card that never blocks play. "Put away" hides
/// it for three days; Plus players never see it.
struct PlusInvite: View {
    let kind: String
    let open: () -> Void
    let putAway: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color(red: 0.55, green: 0.27, blue: 0.16))
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Paper.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(action: open) { Text("看看 Plus").font(.subheadline.weight(.bold)) }
                        .buttonStyle(LeatherButtonStyle())
                    Button(action: putAway) { Text("收起").font(.subheadline) }
                        .otherButtonSmall()
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .paperCard()
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch kind {
        case "letter": "envelope.fill"
        case "evolve": "book.closed.fill"
        default: "bubble.left.and.text.bubble.right.fill"
        }
    }

    private var title: LocalizedStringKey {
        switch kind {
        case "letter": "第一封周信到了"
        case "evolve": "它长大了一截"
        default: "它想多和你聊聊"
        }
    }

    private var detail: LocalizedStringKey {
        switch kind {
        case "letter": "有 Plus，每周都有一封它亲手写的信。不开也照样玩。"
        case "evolve": "有 Plus，它会把你们的一年写成故事。不开也照样玩。"
        default: "有 Plus，想聊多久聊多久。不开也照样玩。"
        }
    }
}

/// When the invitation was last put away (a day key); it stays away for three days.
enum PlusInviteRest {
    static let key = "plusInvite.putAway"
    static let days = 3

    static func showing(putAway: String, today: Date = .now) -> Bool {
        guard let last = DayKey.date(putAway) else { return true }
        let gone = Calendar.current.dateComponents([.day], from: last, to: DayKey.date(DayKey.string(today)) ?? today).day ?? days
        return gone >= days
    }
}
