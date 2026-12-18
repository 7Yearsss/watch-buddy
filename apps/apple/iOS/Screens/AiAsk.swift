import PulselingKit
import SwiftUI

/// Asked once (App Review 5.1.2(i)): may a third-party AI write the pet's words? What goes out (chat text and memories
/// included) and what never does, one line each; the policy, a tap away, names the AI companies. "Not now" keeps the pet's own fixed lines; Settings has the switch.
struct AiAsk: View {
    let look: PetFigure.Look
    let answer: (Bool) -> Void

    var body: some View {
        // The answer buttons stay pinned at the bottom: at the medium height, on a small phone or with large text, the
        // explanation scrolls instead of pushing the choice off the sheet.
        ScrollView {
            VStack(spacing: 18) {
                PetFigure(look: look, size: 84, action: .happy)
                Text("让 AI 帮宠物说话？").font(PixelFont.font(22)).foregroundStyle(Paper.ink).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 10) {
                    row("Talk", "每天的话、聊天回复、明信片和周信由第三方 AI 服务写")
                    row("Keep", "会发出：当天的结论、你打的话、宠物记得的事；问到身体时还有按天汇总的数字（HRV、心率、睡眠）")
                    row("Guard", "不发账号、名字、邮箱，也不发逐分钟的数据")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Link("隐私政策", destination: Plus.privacy).font(.footnote)
            }
            .padding([.horizontal, .top], 24)
            .padding(.bottom, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button { answer(false) } label: { Text("不用").frame(maxWidth: .infinity) }
                    .otherButtonSmall()
                Button { answer(true) } label: { Text("好").frame(maxWidth: .infinity) }
                    .buttonStyle(LeatherButtonStyle())
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Paper.card)
        }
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
