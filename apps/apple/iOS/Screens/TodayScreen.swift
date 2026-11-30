import Pow
import PulselingKit
import SwiftUI

/// 今天: the pet's world first. A full-bleed sky with the pet standing on a hill, its line in glass, and a glass HUD
/// (day, evolution, wish). Pull down and the scene stretches; scroll up and it drifts away behind the content.
struct TodayScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var offset: CGFloat = 0
    @State private var openLetter: String?
    @State private var showStory = false
    @AppStorage("storySeen") private var storySeen = ""

    private let sceneHeight: CGFloat = 470

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                scene
                VStack(alignment: .leading, spacing: 28) {
                    if let card = view.card {
                        MorningSummary(card: card) { showStory = true }
                    }
                    if let line = view.line {
                        Text(line).font(.body.weight(.medium)).surface().overlay(alignment: .topLeading) {
                            Capsule().fill(Palette.highlightLine).frame(width: 4, height: 22).padding(.leading, 0).offset(x: -2, y: 18)
                        }
                    }
                    if let wish = view.wish, wish.kept == nil {
                        WishSection(label: wish.label, text: wish.text, kind: wish.kind, target: wish.target, soFar: model.stepsSoFar)
                    }
                    if !view.letters.isEmpty {
                        LettersSection(letters: view.letters.map { .init(date: $0.date, read: $0.read) }) { openLetter = $0 }
                    }
                    ChatSection(model: model, view: view)
                    FeedSection(feed: view.feed.map { .init(date: $0.date, text: $0.text) })
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .background(Palette.bg)
            }
        }
        .background(Palette.bg)
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: CGFloat.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top
        } action: { _, y in
            offset = y
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $openLetter) { date in
            if let letter = view.letters.first(where: { $0.date == date }) {
                LetterSheet(date: letter.date, text: letter.text)
                    .task { await model.readLetter(date) }
            }
        }
        .fullScreenCover(isPresented: $showStory) {
            if let card = view.card {
                MorningStory(card: card, display: view.display, startPage: model.storyPage, autoplay: model.fixedScreen == nil) { showStory = false }
            }
        }
        .task {
            // The story plays by itself the first time the app opens on a new morning.
            guard let card = view.card else { return }
            if model.fixedScreen == "story" || (model.fixedScreen == nil && storySeen != card.date) {
                storySeen = card.date
                try? await Task.sleep(for: .milliseconds(model.tour ? 300 : 600))
                showStory = true
            }
        }
    }

    // MARK: Scene

    private var scene: some View {
        let pull = max(0, -offset)
        let lift = max(0, offset)
        return ZStack(alignment: .bottom) {
            SkyMesh(type: view.display.starter.rawValue)
            if isNight {
                Stars()
                Fireflies().opacity(0.6)
            }
            Particles(style: .ambient(Palette.type(view.display.starter.rawValue).mix(with: .white, by: 0.5)))
            Hill().fill(Palette.bg).frame(height: 120)
            VStack(spacing: 14) {
                if let short = view.short ?? view.wish?.short {
                    Text(short)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .glassCapsule()
                        .transition(.blurReplace)
                }
                LivePet(look: .init(view.display), size: 190)
                    .scaleEffect(1 + pull / 700, anchor: .bottom)
            }
            .padding(.bottom, 58)
            .offset(y: lift * 0.35)
            .opacity(1 - Double(min(1, lift / 340)))
        }
        .frame(height: sceneHeight + pull)
        .offset(y: -pull)
        .overlay(alignment: .top) { hud.padding(.top, 58).offset(y: -pull).opacity(1 - Double(min(1, lift / 160))) }
        .clipped()
    }

    private var isNight: Bool {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 6 || h >= 20
    }

    /// Day, evolution and wish chips in one glass group, and settings.
    private var hud: some View {
        HStack(spacing: 8) {
            GlassGroup {
                HStack(spacing: 8) {
                    chip { Text("第 \(view.dayNumber) 天").font(.subheadline.weight(.bold)).contentTransition(.numericText()) }
                    if view.display.evolution.nextStage != nil {
                        chip {
                            MiniRing(value: view.display.evolution.progress)
                            Text(view.display.evolution.progress, format: .percent.precision(.fractionLength(0)))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                    }
                }
            }
            Spacer()
            Button { model.showSettings = true } label: {
                Image(systemName: "gearshape.fill").font(.body.weight(.semibold)).frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .glassCircle()
            .accessibilityLabel(Text("设置"))
        }
        .padding(.horizontal, 16)
        .foregroundStyle(isNight ? .white : Palette.ink)
    }

    private func chip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 6) { content() }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .glassCapsule()
    }
}

extension String: @retroactive Identifiable {
    public var id: String { self }
}

/// This morning in one row; tap to replay the story.
struct MorningSummary: View {
    let card: MorningCard
    let open: () -> Void
    @State private var appeared = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Palette.good.opacity(0.15))
                    Text("+\(Int(card.gain))").font(.headline.monospacedDigit()).foregroundStyle(Palette.good)
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("今天早上").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                    Text(card.headline).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    Text(card.surprise.short).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Palette.accent)
                    .symbolEffect(.breathe)
            }
            .surface(padding: 14)
        }
        .buttonStyle(PressScale())
        .changeEffect(.shine(angle: .degrees(60), duration: 1.1).delay(0.5), value: appeared)
        .onAppear { appeared = true }
        .accessibilityHint(Text("重看今天早上"))
    }
}

/// Today's optional wish, with how far the day has got (read on this phone, never uploaded).
struct WishSection: View {
    let label: String
    let text: String
    let kind: String
    let target: Double
    let soFar: Double?
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "今天的小心愿", trailing: label)
            HStack(spacing: 16) {
                if kind == "walk", let soFar {
                    ZStack {
                        MiniRing(value: shown ? soFar / target : 0, color: Palette.accent, size: 64)
                        Image(systemName: "figure.walk").font(.title3).foregroundStyle(Palette.accent)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(text).font(.body)
                    if kind == "walk", let soFar {
                        let left = max(0, Int(target - soFar))
                        (left > 0 ? Text("还差 \(left) 步") : Text("做到了！明早见分晓"))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(left > 0 ? Palette.accent : Palette.good)
                            .contentTransition(.numericText())
                    }
                }
            }
            .surface()
        }
        .onAppear { withAnimation(.smooth(duration: 1.1).delay(0.2)) { shown = true } }
    }
}

struct LettersSection: View {
    struct Row: Hashable {
        let date: String
        let read: Bool
    }

    let letters: [Row]
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "来信", trailing: letters.contains { !$0.read } ? String(localized: "未读") : nil)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(letters.prefix(6), id: \.date) { letter in
                        Button { open(letter.date) } label: {
                            VStack(alignment: .leading, spacing: 18) {
                                Image(systemName: letter.read ? "envelope.open.fill" : "envelope.fill")
                                    .font(.title2)
                                    .foregroundStyle(letter.read ? Palette.muted : Palette.accent)
                                    .symbolEffect(.breathe, isActive: !letter.read)
                                Text("\(Self.monthDay(letter.date)) 的周信").font(.subheadline.weight(.semibold))
                            }
                            .frame(width: 128, alignment: .leading)
                            .surface(padding: 14)
                        }
                        .buttonStyle(PressScale())
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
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
                    .lineSpacing(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(24)
            }
            .navigationTitle(Text("\(LettersSection.monthDay(date)) 的周信"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("好") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.regularMaterial)
    }
}

/// Three lines a day. Replies are glass chips; the pet's answer slides in under yours.
struct ChatSection: View {
    @Bindable var model: AppModel
    let view: PetView

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "跟它说句话", trailing: view.chatsLeft > 0 ? String(localized: "今天还能说 \(view.chatsLeft) 句") : nil)
            VStack(alignment: .leading, spacing: 8) {
                if view.chat.isEmpty {
                    Text("每天可以说 3 句。说出口的承诺它会记得，第二天对照你的数据。")
                        .font(.subheadline).foregroundStyle(Palette.muted)
                }
                ForEach(Array(view.chat.enumerated()), id: \.offset) { _, line in
                    let mine = line.from == .me
                    Text(line.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(mine ? Palette.accent : Palette.chip, in: .rect(cornerRadius: 18, style: .continuous))
                        .foregroundStyle(mine ? .white : Palette.ink)
                        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                        .transition(.asymmetric(insertion: .push(from: .bottom).combined(with: .opacity), removal: .opacity))
                }
            }
            .surface()
            if view.chatsLeft > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(view.replies, id: \.id) { reply in
                            Button { Task { await model.chat(reply.id) } } label: {
                                Text(reply.label).font(.subheadline.weight(.medium))
                            }
                            .secondaryButtonSmall()
                            .disabled(model.busy != nil)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
        .animation(.smooth, value: view.chat.count)
        .changeEffect(.rise(origin: .center) { Image(systemName: "heart.fill").foregroundStyle(Palette.bad) }, value: view.chat.count)
        .sensoryFeedback(.selection, trigger: view.chat.count)
    }
}

extension View {
    @ViewBuilder
    func secondaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).controlSize(.regular)
        } else {
            buttonStyle(.bordered).controlSize(.regular)
        }
    }
}

/// The feed as a quiet timeline.
struct FeedSection: View {
    struct Row: Hashable {
        let date: String
        let text: String
    }

    let feed: [Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "动态")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(feed.prefix(10).enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle().fill(i == 0 ? Palette.accent : Palette.faint).frame(width: 8, height: 8).padding(.top, 6)
                            if i < min(feed.count, 10) - 1 { Rectangle().fill(Palette.line).frame(width: 1.5) }
                        }
                        .frame(width: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(LettersSection.monthDay(item.date)).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted)
                            Text(item.text).font(.subheadline)
                        }
                        .padding(.bottom, 14)
                    }
                }
            }
            .surface()
        }
    }
}
