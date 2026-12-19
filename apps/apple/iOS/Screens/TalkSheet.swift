import Pow
import PulselingKit
import SwiftUI

/// Three lines a day. Tap a reply and the chip flies up into your bubble; the pet, a little sprite beside its own
/// bubbles, types (its face and three dots), then its line writes itself out and it reacts to what you said.
/// The talk as a sheet: open all the way, the box right there to type in; down to half to watch the island.
struct TalkSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var detent: PresentationDetent = .large

    var body: some View {
        ChatSection(model: model, view: view)
            .presentationDetents([.medium, .large], selection: $detent)
            // The island stays up there and alive: its answer floats over its head too.
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            // the journal's paper, light whatever the phone's setting, like every other sheet of the island
            .environment(\.colorScheme, .light)
            .environment(\.inJournal, true)
            .presentationBackground(Paper.card)
            .presentationCornerRadius(28)
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.light)
    }
}

struct ChatSection: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var typed = ""
    @FocusState private var typing: Bool
    /// The quick reply on its way: it left the chips and sits as your bubble until the server's line takes its place.
    @State private var pending: Pending?
    /// The reply last tapped, for how the pet takes it.
    @State private var asked: String?
    /// Today's lines already on screen; newer ones are played in one at a time.
    @State private var shown: Int?
    /// It's typing its answer (its face and three dots).
    @State private var petTyping = false
    /// The line being written out now.
    @State private var writing: String?
    /// How it feels about what you said, for a moment after its answer lands.
    @State private var mood: PetFigure.Action = .idle
    @State private var sent = 0
    @State private var landed = 0
    @State private var hearts = 0
    @State private var yawns = 0
    @State private var plusShown = false
    /// The talking days before today, oldest first, and whether there are earlier ones still (docs/design/43 §4).
    @State private var earlier: [TalkHistory.Day] = []
    @State private var earlierMore = false
    @State private var loadingEarlier = false
    /// Saying it instead of typing (on the phone's own recogniser).
    @State private var voice = VoiceInput()
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Pending: Equatable {
        let id: String
        let label: String
    }

    private struct Said: Identifiable {
        let id: String
        let mine: Bool
        let text: String
        var promise: String? = nil
        var basis: [TalkBasis]? = nil
        /// One of its free-talk answers (it can be flagged), and whether it was.
        var talk: UUID? = nil
        var flagged = false
    }
    /// The answer the one-time "not a doctor" slip sits under: the first with numbers (docs/design/44 §4).
    @AppStorage("talk.notDoctor") private var notDoctor = ""

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionHeader(title: "跟它说句话")
                        // What's left today, as dots.
                        HStack(spacing: 4) {
                            ForEach(0..<3, id: \.self) { i in
                                Circle().fill(i < view.chatsLeft ? Palette.accent : Paper.soft.opacity(0.4)).frame(width: 7, height: 7)
                                    .scaleEffect(i < view.chatsLeft ? 1 : 0.8)
                            }
                        }
                        .animation(Motion.pop, value: view.chatsLeft)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("今天还能说 \(view.chatsLeft) 句"))
                    }
                    if !earlier.isEmpty { earlierDays(proxy) }
                    VStack(alignment: .leading, spacing: 8) {
                        let lines = said
                        let typingNow = petTyping || model.talk.thinking
                        let face: String? = typingNow ? nil : lines.last(where: { !$0.mine })?.id
                        // Nothing from it yet: it waits for you, a little bored.
                        if !typingNow && !lines.contains(where: { !$0.mine }) {
                            petRow(face: true) { EmptyView() }
                                .transition(.opacity)
                        }
                        ForEach(lines) { line in
                            if line.mine {
                                mineRow(bubble(line.text, mine: true))
                                    .transition(arrives(.bottomTrailing))
                            } else {
                                petRow(face: face == line.id) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        PetBubble(text: line.text, write: writing == line.id, voice: WorldEngine.sheetBase(PetFigure.Look(view.display)))
                                            .contextMenu {
                                                if let id = line.talk, !line.flagged {
                                                    Button("这句不对", systemImage: "flag") {
                                                        withAnimation(reduceMotion ? nil : Motion.base) { model.flagTalk(id) }
                                                    }
                                                }
                                            }
                                        if line.flagged {
                                            Label("已标记", systemImage: "flag.fill")
                                                .font(.caption2)
                                                .foregroundStyle(Paper.soft)
                                                .transition(.opacity)
                                        }
                                        if let promise = line.promise { PromiseSlip(text: promise) }
                                        if let basis = line.basis {
                                            BasisChips(basis: basis)
                                                .onAppear { if notDoctor.isEmpty { notDoctor = line.id } }
                                            if notDoctor == line.id {
                                                Text("我会看你的手表数据说说话，但我不是医生。")
                                                    .font(.caption2).foregroundStyle(Paper.soft)
                                            }
                                        }
                                    }
                                }
                                .transition(arrives(.bottomLeading))
                            }
                        }
                        if let pending {
                            mineRow(bubble(pending.label, mine: true).matchedGeometryEffect(id: pending.id, in: space))
                                .transition(.asymmetric(insertion: .identity, removal: .opacity))
                        }
                        if typingNow {
                            petRow(face: true) { TypingDots() }
                                .transition(arrives(.bottomLeading))
                        }
                    }
                    .animation(Motion.pop, value: model.talk.lines.count)
                    .animation(Motion.base, value: model.talk.thinking)
                    .surface()
                }
                .padding(16)
                Color.clear.frame(height: 1).id(Self.end)
            }
            // the last week of talk comes in above today's, the view staying where it is (at the latest line)
            .task { await loadEarlier(nil) }
            // It opens at the latest line, and stays there as lines come and the keyboard rises.
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.interactively)
            // The box and the quick replies sit on the sheet's bottom edge, so the keyboard lifts them with it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    // Free talk on the device's own model, when this phone has it.
                    if model.talk.available && model.talk.left > 0 {
                        HStack(spacing: 8) {
                            TextField("", text: $typed, prompt: Text(Image(systemName: "bubble.left")))
                                .focused($typing)
                                .submitLabel(.send)
                                .onSubmit(send)
                                // A turn is at most so many characters (free 60, Plus 500): the count shows near the end.
                                .onChange(of: typed) { _, t in if t.count > model.talk.maxChars { typed = String(t.prefix(model.talk.maxChars)) } }
                                .padding(.leading, 14)
                                .padding(.trailing, typed.count >= model.talk.maxChars - 10 ? 52 : 14)
                                .frame(height: 40)
                                .background(Tone.chip, in: .capsule)
                                .overlay(alignment: .trailing) {
                                    if typed.count >= model.talk.maxChars - 10 {
                                        Text(verbatim: "\(typed.count)/\(model.talk.maxChars)")
                                            .font(.caption2.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(typed.count >= model.talk.maxChars ? AnyShapeStyle(Palette.bad) : AnyShapeStyle(Tone.muted))
                                            .contentTransition(.numericText())
                                            .padding(.trailing, 12)
                                            .transition(.opacity)
                                    }
                                }
                                .animation(Motion.fast, value: typed.count >= model.talk.maxChars - 10)
                                // what it hears goes into the box as it comes, to be fixed before sending
                                .onChange(of: voice.heard) { _, t in if voice.listening { typed = String(t.prefix(model.talk.maxChars)) } }
                            if VoiceInput.available {
                                Button {
                                    if voice.listening {
                                        voice.stop()
                                    } else {
                                        typing = false
                                        Task { _ = await voice.start() }
                                    }
                                } label: {
                                    Image(systemName: voice.listening ? "waveform" : "mic.fill")
                                        .font(.headline)
                                        .symbolEffect(.variableColor.iterative, isActive: voice.listening && !reduceMotion)
                                        .contentTransition(.symbolEffect(.replace))
                                        .frame(width: 40, height: 40)
                                }
                                .buttonStyle(PressScale())
                                .foregroundStyle(voice.listening ? .white : Palette.accent)
                                .background(voice.listening ? AnyShapeStyle(Palette.bad) : AnyShapeStyle(Tone.chip), in: .circle)
                                .animation(Motion.fast, value: voice.listening)
                                .sensoryFeedback(.impact(weight: .light), trigger: voice.listening)
                                .accessibilityLabel(Text(voice.listening ? "停" : "说"))
                            }
                            Button(action: send) {
                                Image(systemName: "arrow.up").font(.headline.weight(.bold)).frame(width: 40, height: 40)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white)
                            .background(typed.isEmpty ? Paper.soft : Palette.accent, in: .circle)
                            .disabled(typed.isEmpty || model.talk.thinking)
                            .accessibilityLabel(Text("发送"))
                        }
                    } else if model.talk.available, model.account?.plus != true {
                        // Today's turns are used: tomorrow brings more, Plus talks on.
                        Button { plusShown = true } label: {
                            HStack(spacing: 6) {
                                Text("明天还能说 \(model.talk.limit) 句")
                                Text(verbatim: "·").foregroundStyle(Tone.muted)
                                Text("Plus 不限").foregroundStyle(Palette.accent)
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(Tone.chip, in: .capsule)
                        }
                        .buttonStyle(PressScale())
                        .transition(.opacity)
                    }
                    if view.chatsLeft > 0 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(view.replies, id: \.id) { reply in
                                    let away = pending?.id == reply.id
                                    Button { say(reply.id, reply.label) } label: {
                                        Text(reply.label).font(.subheadline.weight(.medium))
                                    }
                                    .otherButtonSmall()
                                    // Where the chip takes off from (and lands back on, if it couldn't be sent).
                                    .background {
                                        if !away { Capsule().fill(.clear).matchedGeometryEffect(id: reply.id, in: space) }
                                    }
                                    .opacity(away ? 0 : 1)
                                    .scaleEffect(away ? 0.9 : 1)
                                    .disabled(model.busy != nil || pending != nil || petTyping)
                                }
                            }
                        }
                        .scrollClipDisabled()
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 8)
                // the same paper as the page, a thin rule above: the box sits on it, not on a grey slab
                .background(Paper.card)
                .overlay(alignment: .top) { Rectangle().fill(ChipPaper.rim.opacity(0.5)).frame(height: 1) }
            }
            // Whatever arrives (your line, its dots, its answer), the end stays in sight.
            .onChange(of: endKey) {
                withAnimation(reduceMotion ? nil : Motion.base) { proxy.scrollTo(Self.end, anchor: .bottom) }
            }
            .onChange(of: typing) { _, on in
                guard on else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(reduceMotion ? nil : Motion.base) { proxy.scrollTo(Self.end, anchor: .bottom) }
                }
            }
        }
        .animation(Motion.base, value: view.chatsLeft)
        .sensoryFeedback(.impact(weight: .light), trigger: sent)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: landed)
        .task(id: view.aiOk) {
            model.talk.remote = view.aiOk == true
            await model.loadTalkNotes()
        }
        .onDisappear { voice.stop() }
        .sheet(isPresented: $plusShown) { PlusSheet(model: model) }
        .task(id: view.chat.count) { await catchUp() }
        .task(id: landed) {
            // The reaction lasts a moment, then it settles.
            guard landed > 0 else { return }
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            mood = .idle
        }
        .onChange(of: model.talk.lines.count) { old, new in
            guard new > old, let last = model.talk.lines.last, !last.mine else { return }
            let id = last.id.uuidString
            writing = id
            Task {
                try? await Task.sleep(for: .seconds(Self.writeTime(last.text, reduceMotion: reduceMotion)))
                if writing == id { land(.happy) }
            }
        }
    }
}

extension ChatSection {
    private static let end = "end"

    /// Changes whenever something new shows at the bottom.
    private var endKey: String {
        "\(said.count)|\(petTyping || model.talk.thinking)|\(pending?.id ?? "")|\(writing ?? "")"
    }

    /// Today's lines (as far as they've been played in), then the free talk.
    private var said: [Said] {
        let chat = view.chat.prefix(shown ?? view.chat.count).enumerated().map { i, line in
            Said(id: "c\(i)", mine: line.from == .me, text: line.text)
        }
        return chat + model.talk.lines.map { Said(id: $0.id.uuidString, mine: $0.mine, text: $0.text, promise: $0.promise, basis: $0.basis, talk: $0.id, flagged: $0.flagged == true) }
    }

    // MARK: Earlier days

    /// Earlier days, each under its date, quieter than today's; "更早" at the top brings the week before.
    private func earlierDays(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if earlierMore {
                Button {
                    let first = earlier.first?.day
                    Task {
                        await loadEarlier(first)
                        // stay at the day you were reading, the older ones now above it
                        if let first { proxy.scrollTo("day-\(first)", anchor: .top) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if loadingEarlier { ProgressView().controlSize(.mini) } else { Image(systemName: "chevron.up") }
                        Text("更早")
                    }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Paper.soft)
                .disabled(loadingEarlier)
            }
            ForEach(earlier, id: \.day) { d in
                DayMark(text: Self.dayName(d.day)).id("day-\(d.day)")
                ForEach(Array(d.turns.enumerated()), id: \.offset) { _, t in
                    mineRow(bubble(t.you, mine: true))
                    petRow(face: false) { bubble(t.it, mine: false) }
                }
            }
            DayMark(text: String(localized: "今天"))
        }
        .padding(.horizontal, 4)
        .transition(.opacity)
    }

    private func loadEarlier(_ before: String?) async {
        guard !loadingEarlier else { return }
        loadingEarlier = true
        defer { loadingEarlier = false }
        guard let r = await model.talkHistory(before: before ?? DayKey.string(.now)) else { return }
        withAnimation(reduceMotion ? nil : Motion.base) {
            earlier = r.days + earlier
            earlierMore = r.more
        }
    }

    /// "昨天", "12月7日 周一": the day in the app's language.
    private static func dayName(_ day: String) -> String {
        guard let d = DayKey.date(day) else { return day }
        if Calendar.current.isDateInYesterday(d) { return String(localized: "昨天") }
        let sameYear = Calendar.current.isDate(d, equalTo: .now, toGranularity: .year)
        return d.formatted(sameYear ? .dateTime.month().day().weekday(.abbreviated) : .dateTime.year().month().day())
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(text)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(mine ? Palette.accent : Paper.well.opacity(0.35), in: .rect(cornerRadius: 18, style: .continuous))
            .foregroundStyle(mine ? .white : Paper.ink)
    }

    private func mineRow(_ bubble: some View) -> some View {
        bubble
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 40)
    }

    /// One of its rows: its face (on the latest one only; it moves down as it says more), then what it says.
    private func petRow<Content: View>(face: Bool, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            ZStack {
                if face { avatar.matchedGeometryEffect(id: "face", in: space) }
            }
            .frame(width: 34, height: 34)
            content()
            Spacer(minLength: 36)
        }
    }

    private var avatar: some View {
        PetFigure(look: .init(view.display), size: 34, action: faceAction)
            .keyframeAnimator(initialValue: CGFloat(0), trigger: landed) { [reduceMotion] content, y in
                content.offset(y: reduceMotion ? 0 : y)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(-7, duration: 0.16)
                    SpringKeyframe(0, duration: 0.32)
                }
            }
            .changeEffect(.rise(origin: .top) { Image(systemName: "heart.fill").font(.caption2).foregroundStyle(Palette.bad) }, value: hearts, isEnabled: !reduceMotion)
            .changeEffect(.rise(origin: .top) { Image(systemName: "zzz").font(.caption2.weight(.bold)).foregroundStyle(Tone.muted) }, value: yawns, isEnabled: !reduceMotion)
    }

    private var faceAction: PetFigure.Action {
        if petTyping || model.talk.thinking || writing != nil { return .talk }
        if !said.contains(where: { !$0.mine }) { return .bored }
        return mood
    }

    private func arrives(_ corner: UnitPoint) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.6, anchor: corner).combined(with: .opacity)
    }

    /// How long a line takes to write itself out.
    static func writeTime(_ text: String, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : min(2.2, max(0.5, Double(text.count) * 0.055))
    }

    /// A quick reply: the chip flies up into your bubble right away, the server is asked, and if it couldn't take it
    /// the bubble flies back into its chip.
    private func say(_ id: String, _ label: String) {
        guard pending == nil else { return }
        asked = id
        sent += 1
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2)) { pending = Pending(id: id, label: label) }
        Task {
            let before = model.view?.chat.count ?? 0
            await model.chat(id)
            if (model.view?.chat.count ?? 0) <= before, pending?.id == id {
                withAnimation(reduceMotion ? Motion.base : Motion.pop) { pending = nil }
            }
        }
    }

    /// Plays in the lines that came since last time: yours takes the flown chip's place, then it types, writes its
    /// line out and reacts. Lines already there when the chat opens just show.
    private func catchUp() async {
        let all = view.chat
        petTyping = false
        writing = nil
        guard let from = shown, from < all.count else {
            shown = all.count
            return
        }
        for i in from..<all.count {
            let line = all[i]
            if line.from == .me {
                if pending != nil {
                    // The same bubble, now the real one: swapped without a flicker.
                    var still = Transaction()
                    still.disablesAnimations = true
                    withTransaction(still) {
                        pending = nil
                        shown = i + 1
                    }
                } else {
                    withAnimation(Motion.pop) { shown = i + 1 }
                }
                continue
            }
            withAnimation(Motion.base) { petTyping = true }
            guard await pause(reduceMotion ? 0.3 : 0.6 + min(0.8, Double(line.text.count) * 0.02)) else { return }
            withAnimation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.2)) {
                petTyping = false
                shown = i + 1
                writing = "c\(i)"
            }
            guard await pause(Self.writeTime(line.text, reduceMotion: reduceMotion)) else { return }
            land(["tired", "sleep-early"].contains(asked ?? "") ? .sleepy : .happy)
        }
    }

    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    /// Its line is out: a little hop, and a heart (or a yawn, if you said you're tired or off to bed).
    private func land(_ reaction: PetFigure.Action) {
        writing = nil
        mood = reaction
        landed += 1
        if reaction == .happy { hearts += 1 } else { yawns += 1 }
    }

    private func send() {
        voice.stop()
        let words = typed
        typed = ""
        Task {
            await model.talk.say(words, view: view, remote: view.aiOk == true ? { await model.talkRemote($0) } : nil)
        }
    }
}

/// Where the numbers in its answer came from (docs/design/43 §5): one chip per number, with its time; tap one for your
/// usual range, tap again to fold it.
private struct BasisChips: View {
    let basis: [TalkBasis]
    @State private var unfolded: TalkBasis?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(basis, id: \.self) { b in
                        Button {
                            withAnimation(reduceMotion ? nil : Motion.base) { unfolded = unfolded == b ? nil : b }
                        } label: {
                            Text(verbatim: b.label)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Palette.accent.opacity(unfolded == b ? 0.22 : 0.1), in: .capsule)
                                .foregroundStyle(Palette.accent)
                        }
                        .buttonStyle(PressScale())
                        .disabled(b.detail == nil)
                        .accessibilityValue(Text(verbatim: b.detail ?? ""))
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            if let detail = unfolded?.detail {
                Text(verbatim: detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Paper.soft)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .id(detail)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("依据"))
    }
}

/// Its line, written out the moment it arrives (already-said lines just show).
/// What it promised for tomorrow, as a small slip under its words: a tick and the promise.
private struct PromiseSlip: View {
    let text: String
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.seal.fill").font(.caption)
            Text(text).font(.caption.weight(.semibold))
        }
        .foregroundStyle(Palette.accent)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Palette.accent.opacity(0.12), in: .capsule)
        .scaleEffect(on || reduceMotion ? 1 : 0.85, anchor: .leading)
        .opacity(on || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(Motion.pop.delay(0.5)) { on = true } }
        .sensoryFeedback(.success, trigger: on) { _, now in now }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("约定：明天 \(text)"))
    }
}

private struct PetBubble: View {
    let text: String
    let voice: String
    @State private var progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(text: String, write: Bool, voice: String) {
        self.text = text
        self.voice = voice
        _progress = State(initialValue: write ? 0 : 1)
    }

    var body: some View {
        Text(text)
            .textRenderer(WriteOut(progress: progress))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Tone.chip, in: .rect(cornerRadius: 18, style: .continuous))
            .foregroundStyle(Tone.ink)
            .onAppear {
                guard progress < 1 else { return }
                // Written out as it arrives, it is also said, in its own voice.
                Babble.speak(text, seed: voice, volume: 0.4)
                if reduceMotion {
                    progress = 1
                } else {
                    withAnimation(.linear(duration: ChatSection.writeTime(text, reduceMotion: false))) { progress = 1 }
                }
            }
    }
}

/// Three dots bouncing in turn: it is thinking of what to say. (Reduce Motion: they glow in turn instead.)
struct TypingDots: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Tone.muted).frame(width: 7, height: 7)
                    .offset(y: on && !reduceMotion ? -4 : 0)
                    .opacity(on && reduceMotion ? 0.35 : 1)
                    .animation(.easeInOut(duration: 0.4).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Tone.chip, in: .rect(cornerRadius: 18, style: .continuous))
        .onAppear { on = true }
        .accessibilityHidden(true)
    }
}

/// A day's mark in the talk: its date between two hairlines.
private struct DayMark: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(Palette.line).frame(height: 1)
            Text(verbatim: text).font(.caption2.weight(.semibold)).foregroundStyle(Palette.faint).fixedSize()
            Rectangle().fill(Palette.line).frame(height: 1)
        }
        .padding(.vertical, 6)
        .accessibilityAddTraits(.isHeader)
    }
}
