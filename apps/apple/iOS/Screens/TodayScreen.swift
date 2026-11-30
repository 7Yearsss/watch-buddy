import PulselingKit
import SwiftUI

/// 今天: the pet, this morning's card, today's wish with its daytime progress, letters, three lines of chat, and the feed.
struct TodayScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var openLetter: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                PetHeader(view: view)
                if let card = view.card {
                    MorningCardView(card: card, isAdult: view.display.stage == .adult, animate: model.fixedScreen == nil)
                }
                if let line = view.line {
                    Text(line).frame(maxWidth: .infinity, alignment: .leading).card(highlight: true)
                }
                if let wish = view.wish, wish.kept == nil {
                    WishCard(label: wish.label, text: wish.text, kind: wish.kind, target: wish.target, soFar: model.stepsSoFar)
                }
                if !view.letters.isEmpty {
                    LettersCard(letters: view.letters.map { .init(date: $0.date, read: $0.read) }) { openLetter = $0 }
                }
                ChatCard(model: model, view: view)
                FeedCard(feed: view.feed.map { .init(date: $0.date, text: $0.text) })
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(Text("第 \(view.dayNumber) 天"))
        .sheet(item: $openLetter) { date in
            if let letter = view.letters.first(where: { $0.date == date }) {
                LetterSheet(date: letter.date, text: letter.text)
                    .task { await model.readLetter(date) }
            }
        }
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}

/// The pet on a soft sky that follows the time of day, with its one-line greeting in a glass bubble.
struct PetHeader: View {
    let view: PetView

    var body: some View {
        VStack(spacing: 10) {
            PetFigure(look: .init(view.display), size: 150)
                .padding(.top, 18)
            if let short = view.short ?? view.wish?.short {
                Text(short)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassCapsule()
            }
            HStack(spacing: 6) {
                ForEach(Array(view.display.typeNames.enumerated()), id: \.offset) { i, name in
                    Pill(text: name, color: Palette.type(view.display.types[i]))
                }
                Pill(text: view.display.stageName.localizedCapitalized)
                Pill(text: view.display.personalityName.localizedCapitalized)
            }
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .background { Sky(type: view.display.starter.rawValue) }
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Dawn, day, dusk or night behind the pet, tinted toward its type.
struct Sky: View {
    let type: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hour = Calendar.current.component(.hour, from: .now)
        let night = hour < 6 || hour >= 21 || scheme == .dark
        LinearGradient(
            colors: night
                ? [Color(red: 0.13, green: 0.15, blue: 0.28), Palette.type(type).opacity(0.35)]
                : [Color(red: 0.80, green: 0.90, blue: 1.0), Palette.type(type).opacity(0.25)],
            startPoint: .top, endPoint: .bottom
        )
    }
}

/// This morning's card (docs/design/07 §1): last night, yesterday's 1–2 highlights, growth, the surprise. Plays one
/// step at a time the first time it's seen (tap to skip), and is simply there afterwards.
struct MorningCardView: View {
    let card: MorningCard
    let isAdult: Bool
    let animate: Bool
    @AppStorage("cardSeen") private var seenDate = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 4
    @State private var bar: Double = 0
    @State private var gain = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if shown >= 1 {
                step(Text("昨晚")) {
                    HStack {
                        Image(systemName: nightIcon).symbolRenderingMode(.multicolor)
                        Text(card.night.text)
                    }
                }
            }
            if shown >= 2 {
                step(Text("昨天")) {
                    ForEach(card.highlights, id: \.self) { Text($0) }
                }
            }
            if shown >= 3 {
                step(Text("成长")) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("+\(gain)").font(.title2.weight(.semibold).monospacedDigit())
                            .contentTransition(.numericText(value: Double(gain)))
                        (isAdult ? Text("已经是成熟体") : Text("离下一次进化 \(Int((card.to * 100).rounded()))%"))
                            .font(.subheadline).foregroundStyle(Palette.muted)
                    }
                    ProgressBar(value: bar, color: Palette.good)
                }
            }
            if shown >= 4 {
                step(Text(card.surprise.label)) {
                    Text(card.surprise.text).foregroundStyle(card.surprise.kind == .capture ? Palette.good : Palette.ink)
                    ForEach(card.extras, id: \.text) { extra in
                        Text(extra.text).font(.subheadline).foregroundStyle(extra.good ? Palette.good : Palette.muted)
                    }
                }
            }
        }
        .card()
        .contentShape(.rect)
        .onTapGesture { skip() }
        .task(id: card.date) { await play() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "全部显示") { skip() }
    }

    private var nightIcon: String {
        switch card.night.icon {
        case .good: "sun.max.fill"
        case .ok: "cloud.sun.fill"
        case .short: "moon.zzz.fill"
        case .none: "battery.100percent.bolt"
        }
    }

    private func step<Content: View>(_ title: Text, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            title.font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
            content()
        }
        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .offset(y: 8)))
    }

    /// First time today: one step every 0.9 s with the slow curve; the bar and number fill as growth arrives.
    private func play() async {
        let firstTime = animate && seenDate != card.date && !reduceMotion
        guard firstTime else {
            shown = 4
            bar = card.to
            gain = Int(card.gain)
            return
        }
        seenDate = card.date
        shown = 0
        bar = card.from
        gain = 0
        for next in 1...4 {
            try? await Task.sleep(for: .milliseconds(next == 1 ? 200 : 900))
            if Task.isCancelled || shown >= 4 { return }
            withAnimation(Motion.slow) { shown = next }
            if next == 3 {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.8)) {
                    bar = card.to
                    gain = Int(card.gain)
                }
            }
        }
    }

    private func skip() {
        guard shown < 4 else { return }
        withAnimation(Motion.fast) {
            shown = 4
            bar = card.to
            gain = Int(card.gain)
        }
    }
}

/// Today's optional wish, with how far the day has got so far (read on this phone, never uploaded).
struct WishCard: View {
    let label: String
    let text: String
    let kind: String
    let target: Double
    let soFar: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("今天的小心愿", trailing: label)
            Text(text)
            if kind == "walk", let soFar {
                let left = max(0, target - soFar)
                ProgressBar(value: soFar / target, color: Palette.accent)
                    .animation(Motion.base, value: soFar)
                (left > 0 ? Text("还差 \(Int(left)) 步") : Text("做到了！明早见分晓"))
                    .font(.subheadline).foregroundStyle(left > 0 ? Palette.muted : Palette.good)
                    .contentTransition(.numericText())
            }
            Text("可选的，没做到也什么都不扣。").font(.caption).foregroundStyle(Palette.muted)
        }
        .card()
    }
}

struct LettersCard: View {
    struct Row: Hashable {
        let date: String
        let read: Bool
    }

    let letters: [Row]
    let open: (String) -> Void

    var body: some View {
        let unread = letters.contains { !$0.read }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("来信").font(.headline)
                if unread { Pill(text: String(localized: "未读"), color: Palette.accent) }
            }
            ForEach(letters.prefix(4), id: \.date) { letter in
                Button { open(letter.date) } label: {
                    HStack {
                        Image(systemName: letter.read ? "envelope.open" : "envelope.fill")
                            .foregroundStyle(letter.read ? Palette.muted : Palette.accent)
                        Text("\(Self.monthDay(letter.date)) 的周信")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.faint)
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .card(highlight: unread)
    }

    static func monthDay(_ date: String) -> String {
        String(date.dropFirst(5)).replacingOccurrences(of: "-", with: "/")
    }
}

struct LetterSheet: View {
    let date: String
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.body)
                    .lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .navigationTitle(Text("\(LettersCard.monthDay(date)) 的周信"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("好") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Three lines a day. Replies are glass chips; the pet's answer slides in under yours.
struct ChatCard: View {
    @Bindable var model: AppModel
    let view: PetView

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardTitle("跟它说句话", trailing: view.chatsLeft > 0 ? String(localized: "今天还能说 \(view.chatsLeft) 句") : nil)
            if view.chat.isEmpty {
                Text("每天可以说 3 句。说出口的承诺它会记得，第二天对照你的数据。")
                    .font(.subheadline).foregroundStyle(Palette.muted)
            }
            ForEach(Array(view.chat.enumerated()), id: \.offset) { _, line in
                let mine = line.from == .me
                Text(line.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(mine ? Palette.accent : Palette.chip, in: .rect(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(mine ? .white : Palette.ink)
                    .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
            if view.chatsLeft > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(view.replies, id: \.id) { reply in
                            Button {
                                Task { await model.chat(reply.id) }
                            } label: {
                                Text(reply.label).font(.subheadline)
                            }
                            .secondaryButtonSmall()
                            .disabled(model.busy != nil)
                        }
                    }
                }
                .scrollClipDisabled()
            } else {
                Text("今天说够了，明天再聊").font(.subheadline).foregroundStyle(Palette.muted)
            }
        }
        .card()
        .animation(Motion.base, value: view.chat.count)
        .sensoryFeedback(.selection, trigger: view.chat.count)
    }
}

extension View {
    @ViewBuilder
    func secondaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).controlSize(.small)
        } else {
            buttonStyle(.bordered).controlSize(.small)
        }
    }
}

struct FeedCard: View {
    struct Row: Hashable {
        let date: String
        let text: String
    }

    let feed: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("动态").font(.headline)
            ForEach(Array(feed.prefix(12).enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(LettersCard.monthDay(item.date))
                        .font(.caption.monospacedDigit()).foregroundStyle(Palette.muted)
                        .frame(width: 40, alignment: .leading)
                    Text(item.text).font(.subheadline)
                }
            }
        }
        .card()
    }
}
