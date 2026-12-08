import PulselingKit
import SwiftUI

/// Asked once (App Review 5.1.2(i)): may a third-party AI write the pet's words? What goes out and what never does,
/// one line each, the policy a tap away. "Not now" keeps the pet's own fixed lines; Settings has the switch.
struct AiAsk: View {
    let look: PetFigure.Look
    let answer: (Bool) -> Void

    var body: some View {
        VStack(spacing: 18) {
            PetFigure(look: look, size: 84, action: .happy)
            Text("让 AI 帮宠物说话？").font(PixelFont.font(22)).foregroundStyle(Paper.ink).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 10) {
                row("Talk", "每天的话、明信片、周信由第三方 AI 写")
                row("Keep", "只发当天的结论和宠物的性格")
                row("Guard", "不发账号、名字和原始健康数据")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Link("隐私政策", destination: Plus.privacy).font(.footnote)
            HStack(spacing: 12) {
                Button { answer(false) } label: { Text("不用").frame(maxWidth: .infinity) }
                    .otherButtonSmall()
                Button { answer(true) } label: { Text("好").frame(maxWidth: .infinity) }
                    .buttonStyle(LeatherButtonStyle())
            }
        }
        .padding(24)
        .presentationDetents([.medium, .large])
        .presentationBackground(Paper.card)
    }

    private func row(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            PixelIcon(name: icon, size: 24)
            Text(text).font(.subheadline).foregroundStyle(Paper.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}
