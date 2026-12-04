import Pow
import PulselingKit
import SwiftUI

/// 好友 (docs/design/04, 好友玩法 v2): your pet and code, the tactic friends meet when they spar with you, your friends
/// with the record between you, and the last few spars both ways. Nothing here is explained in words: the tactic
/// triangle shows what beats what, the record is numbers and icons, a spar is one tap on a sweeping bar.
struct FriendsScreen: View {
    @Bindable var model: AppModel
    let view: PetView
    @State private var adding = UserDefaults.standard.string(forKey: "screen") == "friends-add"
    @State private var sparring: Friend?
    @State private var profile: String?
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let f = model.friends {
                    me(f)
                    // Always mounted (the last gift's reveal sheet lives here even after the list empties); with
                    // nothing waiting it takes no room.
                    GiftShelf(model: model, gifts: f.gifts, friends: f.friends)
                        .frame(height: f.gifts.isEmpty ? 0 : nil)
                        .opacity(f.gifts.isEmpty ? 0 : 1)
                        .padding(.bottom, f.gifts.isEmpty ? -28 : 0)
                        .allowsHitTesting(!f.gifts.isEmpty)
                    if let squad = model.squad, !f.friends.isEmpty || !squad.invites.isEmpty {
                        SquadCard(model: model, squad: squad, friends: f.friends)
                    }
                    defence(f)
                    if f.friends.isEmpty {
                        empty(f)
                    } else {
                        WeekPodium(me: .init(view.display), myTopper: view.topper, mine: f.weekGrowth, friends: f.friends)
                        list(f)
                        if !f.news.isEmpty { news(f) }
                        if !f.recent.isEmpty { recent(f) }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .animation(Motion.slow, value: model.friends?.friends.map(\.id))
        }
        .navigationTitle("好友")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { adding = true } label: { Label("加好友", systemImage: "person.badge.plus") }
            }
        }
        .refreshable {
            await model.loadFriends()
            await model.loadSquad()
        }
        .task {
            await model.loadFriends()
            await model.loadSquad()
            if UserDefaults.standard.string(forKey: "screen") == "friends-spar" { sparring = model.friends?.friends.first }
            if UserDefaults.standard.string(forKey: "screen") == "friends-profile" { profile = model.friends?.friends.first?.id }
        }
        .onChange(of: model.invite, initial: true) { _, code in
            if code != nil { adding = true }
        }
        .sheet(isPresented: $adding, onDismiss: { model.invite = nil }) {
            AddFriendSheet(
                model: model,
                code: model.friends?.code ?? "",
                prefill: model.invite ?? "",
                me: .init(id: model.friends?.code ?? "", name: view.petName ?? view.display.stageName, starter: view.display.starter.rawValue, stage: view.display.stage.rawValue, variant: view.display.adultVariant)
            )
            .presentationDetents([.large])
        }
        .sheet(item: Binding(get: { profile.map { ProfileID(id: $0) } }, set: { profile = $0?.id })) { p in
            if let friend = model.friends?.friends.first(where: { $0.id == p.id }) {
                FriendProfile(
                    friend: friend,
                    spars: (model.friends?.recent ?? []).filter { $0.friendId == friend.id },
                    canSpar: !friend.sparredToday && (model.friends?.sparsLeft ?? 0) > 0
                ) {
                    profile = nil
                    Task { try? await Task.sleep(for: .milliseconds(350)); sparring = friend }
                } gift: {
                    Task { await model.sendGift(friend.id) }
                } wave: {
                    Task { await model.wave(at: friend.id) }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $sparring) { friend in
            SparSheet(model: model, view: view, friend: friend)
                .presentationDetents([.large])
        }
        .alert("名字", isPresented: $naming) {
            TextField(view.display.stageName, text: $name)
            Button("取消", role: .cancel) {}
            Button("好") { Task { await model.setPetName(name) } }
        }
    }

    // MARK: Me

    private func me(_ f: FriendsView) -> some View {
        HStack(spacing: 14) {
            PetFigure(look: .init(view.display), size: 72)
                .topper(view.topper, size: 72)
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    name = view.petName ?? ""
                    naming = true
                } label: {
                    HStack(spacing: 6) {
                        Text(view.petName ?? view.display.stageName.localizedCapitalized).font(.title2.weight(.heavy))
                        Image(systemName: "pencil").font(.footnote.weight(.bold)).foregroundStyle(Palette.muted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("名字"))
                .accessibilityValue(Text(view.petName ?? view.display.stageName.localizedCapitalized))
                CodeTicket(code: f.code)
            }
            Spacer(minLength: 0)
        }
        .surface()
    }

    // MARK: Defence

    private func defence(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "守擂")
            TacticTriangle(selected: f.defence.rawValue, names: f.tacticNames.additionalProperties) { t in
                Task { await model.setDefence(t) }
            }
            .frame(maxWidth: .infinity)
            .surface()
        }
    }

    // MARK: Friends

    private func empty(_ f: FriendsView) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: -18) {
                PetFigure(look: .init(view.display), size: 96)
                PetFigure(look: .pet(starter: "grass", stage: "baby", variant: nil, shiny: false), size: 96, dim: true)
                    .scaleEffect(x: -1)
            }
            Button { adding = true } label: {
                Label("加好友", systemImage: "person.badge.plus").frame(maxWidth: .infinity)
            }
            .primaryButton()
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    private func list(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "好友", trailing: f.sparsLeft < 3 ? "\(f.sparsLeft)/3" : nil)
            ForEach(f.friends, id: \.id) { friend in
                FriendCard(friend: friend, names: f.tacticNames.additionalProperties, canSpar: !friend.sparredToday && f.sparsLeft > 0) {
                    sparring = friend
                } gift: {
                    Task { await model.sendGift(friend.id) }
                } together: {
                    Task { await model.claimTogether(friend.id) }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
                .contentShape(.rect)
                .onTapGesture { profile = friend.id }
                .contextMenu {
                    Button("删除好友", systemImage: "person.badge.minus", role: .destructive) {
                        Task { await model.removeFriend(friend.id) }
                    }
                }
            }
        }
    }

    /// Friends' big moments: their pet, what happened, and a heart to cheer.
    private func news(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "动态")
            VStack(spacing: 0) {
                ForEach(f.news, id: \.key) { n in
                    NewsRow(news: n, look: look(n.friendId, in: f)) {
                        Task { await model.cheer(n.key) }
                    }
                    if n.key != f.news.last?.key { Divider().padding(.leading, 60) }
                }
            }
            .surface(padding: 8)
        }
    }

    private func recent(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "最近")
            VStack(spacing: 0) {
                ForEach(f.recent, id: \.id) { spar in
                    SparRow(spar: spar, look: look(spar.friendId, in: f)) {
                        model.sparShown = spar
                    } react: { emoji in
                        Task { await model.react(spar.id, emoji: emoji) }
                    }
                    if spar.id != f.recent.last?.id { Divider().padding(.leading, 60) }
                }
            }
            .surface(padding: 8)
        }
    }

    private func look(_ id: String, in f: FriendsView) -> PetFigure.Look {
        f.friends.first { $0.id == id }.map(\.look) ?? .pet(starter: "grass", stage: "baby", variant: nil, shiny: false)
    }
}

extension Friend: Identifiable {}
extension SparSummary: Identifiable {}

extension Friend {
    var look: PetFigure.Look { .pet(starter: starter, stage: stage, variant: variant, shiny: false) }
}

// MARK: - Tactics

/// The three tactics on the corners of a triangle with arrows round it (each beats the next): the rule as a picture.
struct TacticTriangle: View {
    let selected: String?
    let names: [String: String]
    let pick: (String) -> Void
    var size: CGFloat = 220

    var body: some View {
        let corners = [CGPoint(x: 0.5, y: 0.12), CGPoint(x: 0.88, y: 0.8), CGPoint(x: 0.12, y: 0.8)]
        ZStack {
            Canvas { ctx, canvas in
                let pts = corners.map { CGPoint(x: $0.x * canvas.width, y: $0.y * canvas.height) }
                for i in 0..<3 {
                    let a = pts[i], b = pts[(i + 1) % 3]
                    let dx = b.x - a.x, dy = b.y - a.y, len = hypot(dx, dy)
                    let ux = dx / len, uy = dy / len
                    let start = CGPoint(x: a.x + ux * 40, y: a.y + uy * 40)
                    let end = CGPoint(x: b.x - ux * 40, y: b.y - uy * 40)
                    var line = Path()
                    line.move(to: start)
                    line.addLine(to: end)
                    ctx.stroke(line, with: .color(Palette.faint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    var head = Path()
                    head.move(to: end)
                    head.addLine(to: CGPoint(x: end.x - ux * 10 - uy * 6, y: end.y - uy * 10 + ux * 6))
                    head.move(to: end)
                    head.addLine(to: CGPoint(x: end.x - ux * 10 + uy * 6, y: end.y - uy * 10 - ux * 6))
                    ctx.stroke(head, with: .color(Palette.faint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
            }
            ForEach(Array(TacticLook.all.enumerated()), id: \.element) { i, t in
                let on = selected == t
                Button { pick(t) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: TacticLook.symbol(t))
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(on ? .white : TacticLook.color(t))
                            .frame(width: 56, height: 56)
                            .background(on ? AnyShapeStyle(TacticLook.color(t).gradient) : AnyShapeStyle(TacticLook.color(t).opacity(0.14)), in: .circle)
                            .scaleEffect(on ? 1.08 : 1)
                            .symbolEffect(.bounce, value: on)
                        Text(names[t] ?? t).font(.caption.weight(.heavy)).foregroundStyle(on ? Palette.ink : Palette.muted)
                    }
                }
                .buttonStyle(.plain)
                .position(x: corners[i].x * size, y: corners[i].y * size)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(width: size, height: size)
        .animation(Motion.pop, value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: - Pieces

/// The friend code as a ticket: big spaced letters, copy and share.
private struct CodeTicket: View {
    let code: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: 10) {
            Text(code)
                .font(.system(.title3, design: .monospaced).weight(.bold))
                .tracking(3)
                .textSelection(.enabled)
            Button {
                UIPasteboard.general.string = code
                copied.toggle()
            } label: {
                Image(systemName: "doc.on.doc").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.accent)
            .changeEffect(.rise(origin: .top) { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Palette.good) }, value: copied)
            .accessibilityLabel(Text("复制"))
            ShareLink(item: URL(string: "https://api.pulseling.workers.dev/f/\(code)")!) {
                Image(systemName: "square.and.arrow.up").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Palette.accent)
            .accessibilityLabel(Text("分享"))
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Palette.chip, in: .capsule)
        .sensoryFeedback(.success, trigger: copied)
    }
}

private struct FriendCard: View {
    let friend: Friend
    let names: [String: String]
    let canSpar: Bool
    let spar: () -> Void
    let gift: () -> Void
    let together: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringShown = false
    private var ringReady: Bool { friend.togetherSteps >= friend.togetherGoal && !friend.togetherClaimed }

    var body: some View {
        HStack(spacing: 12) {
            PetFigure(look: friend.look, size: 52)
                .topper(friend.topper, size: 52)
                .frame(width: 64, height: 64)
                // This week's walk together: your steps and theirs filling one ring; gold once it closes.
                .background {
                    let p = min(1, Double(friend.togetherSteps) / Double(max(1, friend.togetherGoal)))
                    ZStack {
                        Circle().stroke(Palette.line, lineWidth: 4)
                        Circle().trim(from: 0, to: ringShown ? p : 0)
                            .stroke(p >= 1 ? Color.yellow : Palette.good, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .shimmer(p >= 1)
                }
                .onAppear { withAnimation(.smooth(duration: 1).delay(0.2)) { ringShown = true } }
                // Closed and not yet taken: the ring glows; tap the pet to take the band.
                .conditionalEffect(.repeat(.glow(color: .yellow, radius: 14), every: 1.4), condition: ringReady && !reduceMotion)
                .changeEffect(.spray(origin: .center) { Image(systemName: "heart.fill").foregroundStyle(.yellow) }, value: friend.togetherClaimed, isEnabled: friend.togetherClaimed && !reduceMotion)
                .onTapGesture { if ringReady { together() } }
                .sensoryFeedback(.success, trigger: friend.togetherClaimed)
                // The walk-together ring as one element; closed and waiting, activating it takes the band.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("一起走"))
                .accessibilityValue(Text(verbatim: "\(friend.togetherSteps.formatted()) / \(friend.togetherGoal.formatted())"))
                .accessibilityAddTraits(ringReady ? .isButton : [])
                .accessibilityAction { if ringReady { together() } }
                .overlay(alignment: .bottomTrailing) {
                    if friend.rival {
                        Image(systemName: "bolt.circle.fill").font(.title3).foregroundStyle(.yellow, .black.opacity(0.7))
                            .accessibilityLabel(Text("宿敌"))
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(friend.name).font(.headline)
                    if let title = friend.title {
                        Label(title, systemImage: "crown.fill")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.22), in: .capsule)
                            .foregroundStyle(Color.orange)
                            .lineLimit(1)
                    }
                }
                HStack(spacing: 8) {
                    Text("\(friend.wins)–\(friend.losses)").font(.subheadline.weight(.bold).monospacedDigit())
                    if friend.streak >= 2 {
                        Label("\(friend.streak)", systemImage: "flame.fill").font(.caption.weight(.bold)).foregroundStyle(.orange)
                    }
                    if friend.bestCatch > 0 {
                        Label("\(friend.bestCatch)", systemImage: "basket.fill").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.green)
                    }
                    if friend.grudge > 0 {
                        HStack(spacing: 1) {
                            ForEach(0..<friend.grudge, id: \.self) { _ in Image(systemName: "bolt.fill") }
                        }
                        .font(.caption2.weight(.bold)).foregroundStyle(Palette.bad)
                        .accessibilityLabel(Text("不服气 \(friend.grudge)"))
                    }
                }
                // Their last defences, newest first: the read on what they'll do.
                HStack(spacing: 4) {
                    ForEach(Array(friend.defenceHistory.prefix(5).enumerated()), id: \.offset) { i, t in
                        Image(systemName: TacticLook.symbol(t.rawValue))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(TacticLook.color(t.rawValue))
                            .opacity(1 - Double(i) * 0.16)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(friend.defenceHistory.map { names[$0.rawValue] ?? $0.rawValue }.joined(separator: "、")))
            }
            Spacer(minLength: 0)
            // Today's gift: a box that bursts into hearts as it's sent, then sits there filled.
            Button(action: gift) {
                Image(systemName: friend.giftedToday ? "gift.fill" : "gift")
                    .font(.headline.weight(.bold))
                    .frame(width: 40, height: 40)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .foregroundStyle(friend.giftedToday ? AnyShapeStyle(Palette.faint) : AnyShapeStyle(Color.pink))
            .background(Palette.chip, in: .circle)
            .changeEffect(.spray(origin: .center) { Image(systemName: "heart.fill").foregroundStyle(.pink) }, value: friend.giftedToday, isEnabled: friend.giftedToday && !reduceMotion)
            .disabled(friend.giftedToday)
            .sensoryFeedback(.impact(weight: .light), trigger: friend.giftedToday)
            .sound(.soft, trigger: friend.giftedToday)
            .accessibilityLabel(Text("送礼物"))
            Button(action: spar) {
                Image(systemName: friend.sparredToday ? "checkmark" : "figure.boxing")
                    .font(.headline.weight(.bold))
                    .frame(width: 48, height: 48)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .foregroundStyle(canSpar ? .white : Palette.muted)
            .background(canSpar ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.chip), in: .circle)
            .disabled(!canSpar)
            .accessibilityLabel(Text("切磋"))
        }
        .surface(padding: 14)
    }
}

private struct SparRow: View {
    let spar: SparSummary
    let look: PetFigure.Look
    let open: () -> Void
    let react: (String) -> Void

    static let emoji = ["grr": "😤", "respect": "🤝", "lol": "😂"]

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    PetFigure(look: look, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: spar.challenged ? "arrow.up.right" : "arrow.down.left").font(.caption.weight(.bold)).foregroundStyle(Palette.muted)
                            Text(spar.friendName).font(.subheadline.weight(.semibold))
                        }
                        HStack(spacing: 6) {
                            Image(systemName: TacticLook.symbol(spar.challenged ? spar.attack.rawValue : spar.defence.rawValue))
                                .foregroundStyle(TacticLook.color(spar.challenged ? spar.attack.rawValue : spar.defence.rawValue))
                            if spar.guess == .me { Image(systemName: "scope").foregroundStyle(Palette.good) }
                            if let theirs = spar.theirReaction { Text(Self.emoji[theirs] ?? "") }
                        }
                        .font(.caption.weight(.bold))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: spar.won == true ? "crown.fill" : spar.won == false ? "arrow.counterclockwise" : "equal")
                        .font(.headline)
                        .foregroundStyle(spar.won == true ? .yellow : Palette.muted)
                        .accessibilityLabel(spar.won == true ? Text("赢了") : spar.won == false ? Text("差一点") : Text("平局"))
                }
            }
            .buttonStyle(.plain)
            if let mine = spar.myReaction {
                Text(Self.emoji[mine] ?? "").font(.title3).frame(width: 36)
            } else {
                Menu {
                    ForEach(["grr", "respect", "lol"], id: \.self) { e in
                        Button(Self.emoji[e] ?? e) { react(e) }
                    }
                } label: {
                    Image(systemName: "face.smiling").font(.title3).foregroundStyle(Palette.muted).frame(width: 36, height: 36)
                }
                .accessibilityLabel(Text("回应"))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
    }
}

// MARK: - Adding

/// Six boxes that fill as you type (or paste); a wrong code shakes them.
private struct AddFriendSheet: View {
    @Bindable var model: AppModel
    let code: String
    /// From an invite link: typed in already, and sent.
    var prefill = ""
    /// How this phone shows up on other phones nearby.
    let me: NearbyPlayers.Player
    @State private var nearby = NearbyPlayers()
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var wrong = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 24) {
            Text("加好友").font(.title2.weight(.bold)).padding(.top, 24)
            ZStack {
                TextField("", text: $typed)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($focused)
                    .opacity(0.02)
                    .accessibilityLabel(Text("加好友"))
                    .onChange(of: typed) { _, new in
                        typed = String(new.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                        if typed.count == 6 { submit() }
                    }
                HStack(spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        let ch = typed.count > i ? String(typed[typed.index(typed.startIndex, offsetBy: i)]) : ""
                        Text(ch)
                            .font(.system(.title, design: .monospaced).weight(.bold))
                            .frame(width: 44, height: 56)
                            .background(Palette.chip, in: .rect(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(i == typed.count && focused ? Palette.accent : .clear, lineWidth: 2)
                            }
                            .contentTransition(.numericText())
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .changeEffect(.shake(rate: .fast), value: wrong)
            }
            .onTapGesture { focused = true }
            HStack(spacing: 12) {
                PasteButton(payloadType: String.self) { strings in
                    if let s = strings.first { typed = s }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                ShareLink(item: URL(string: "https://api.pulseling.workers.dev/f/\(code)")!) {
                    Label(code, systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold).monospaced())
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
            // Phones nearby on this same page: their pets show up on the radar, a tap adds them.
            Radar(players: nearby.players) { code in
                typed = code
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .onAppear {
            if prefill.isEmpty { focused = !model.demo } else { typed = prefill }
            if model.demo {
                nearby.demo(.init(id: "K7Q2PX", name: "小眠", starter: "grass", stage: "juvenile", variant: nil))
            } else if !me.id.isEmpty {
                nearby.start(me: me)
            }
        }
        .onDisappear { nearby.stop() }
        .sensoryFeedback(.error, trigger: wrong)
        .animation(Motion.fast, value: typed)
    }

    private func submit() {
        Task {
            if await model.addFriend(typed) {
                dismiss()
            } else {
                wrong += 1
                try? await Task.sleep(for: .milliseconds(350))
                typed = ""
            }
        }
    }
}

// MARK: - A spar

/// Pick an attack on the triangle (their last defences shown above it), then one tap on the sweeping bar: closer to
/// the middle, harder the opening hit. The two tactics meet, then the fight plays full screen.
private struct SparSheet: View {
    @Bindable var model: AppModel
    let view: PetView
    let friend: Friend
    @Environment(\.dismiss) private var dismiss
    @State private var attack: String?
    @State private var start = Date.now
    @State private var stopped: Double?
    @State private var reveal: SparSummary?

    private let period = 1.3

    var body: some View {
        VStack(spacing: 20) {
            HStack(alignment: .bottom) {
                PetFigure(look: .init(view.display), size: 96)
                Spacer()
                Image(systemName: "bolt.fill").font(.title2).foregroundStyle(Palette.faint).padding(.bottom, 30)
                    .accessibilityHidden(true)
                Spacer()
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(Array(friend.defenceHistory.prefix(5).enumerated()), id: \.offset) { i, t in
                            Image(systemName: TacticLook.symbol(t.rawValue))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(TacticLook.color(t.rawValue))
                                .opacity(1 - Double(i) * 0.16)
                        }
                    }
                    // Their last defences, as on their card.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(friend.defenceHistory.map { model.friends?.tacticNames.additionalProperties[$0.rawValue] ?? $0.rawValue }.joined(separator: "、")))
                    PetFigure(look: friend.look, size: 96).scaleEffect(x: -1)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)

            if let reveal {
                Faceoff(mine: reveal.attack.rawValue, theirs: reveal.defence.rawValue, guess: reveal.guess?.rawValue)
                    .frame(height: 220)
                    .transition(.opacity)
            } else {
                TacticTriangle(selected: attack, names: model.friends?.tacticNames.additionalProperties ?? [:]) { attack = $0 }
            }

            Spacer(minLength: 0)

            if reveal == nil {
                ChargeBar(start: start, period: period, stopped: stopped)
                    .frame(height: 28)
                    .padding(.horizontal, 28)
                    .opacity(attack == nil ? 0.3 : 1)
                Button(action: go) {
                    if model.busy == "spar" { ProgressView().tint(.white).frame(maxWidth: .infinity) }
                    else { Label("开打", systemImage: "bolt.fill").font(.title3.weight(.black)).frame(maxWidth: .infinity) }
                }
                .primaryButton()
                .disabled(attack == nil || stopped != nil)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
        .animation(Motion.slow, value: reveal?.id)
        .onAppear {
            if UserDefaults.standard.string(forKey: "screen") == "friends-spar" { attack = "assault" }
        }
    }

    /// The tap: freeze the marker, read how close to the middle it was, fight, show the tactics meet, then play.
    private func go() {
        guard let attack else { return }
        let t = Date.now.timeIntervalSince(start).truncatingRemainder(dividingBy: period) / period
        let pos = t < 0.5 ? t * 2 : 2 - t * 2
        withAnimation(Motion.fast) { stopped = pos }
        let charge = max(0, 1 - abs(pos - 0.5) * 2)
        Task {
            guard let spar = await model.spar(friend.id, attack: attack, charge: charge) else {
                stopped = nil
                return
            }
            withAnimation(Motion.slow) { reveal = spar }
            try? await Task.sleep(for: .seconds(1.6))
            dismiss()
            try? await Task.sleep(for: .milliseconds(350))
            model.sparShown = spar
        }
    }
}

/// A marker sweeping left and right over a bar with a bright middle; frozen where it was tapped.
private struct ChargeBar: View {
    let start: Date
    let period: Double
    let stopped: Double?

    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(paused: stopped != nil)) { ctx in
                let t = ctx.date.timeIntervalSince(start).truncatingRemainder(dividingBy: period) / period
                let pos = stopped ?? (t < 0.5 ? t * 2 : 2 - t * 2)
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Palette.chip, Color.yellow.opacity(0.85), Palette.chip], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 12)
                    Capsule().fill(Palette.ink)
                        .frame(width: 6, height: 28)
                        .offset(x: pos * (g.size.width - 6))
                }
                .frame(maxHeight: .infinity)
            }
        }
        .overlay(alignment: .top) {
            if let stopped {
                Text("+\(Int((max(0, 1 - abs(stopped - 0.5) * 2) * 6).rounded()))%")
                    .font(.headline.weight(.black).monospacedDigit())
                    .foregroundStyle(.orange)
                    .offset(y: -28)
                    .transition(.movingParts.pop(.orange))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The two tactics fly in and meet; the one that reads the other grows and glows, the other shrinks.
private struct Faceoff: View {
    let mine: String
    let theirs: String
    /// "me", "them" or nil.
    let guess: String?
    @State private var met = false

    var body: some View {
        HStack(spacing: met ? -6 : 120) {
            bubble(mine, wins: guess == "me", side: -1)
            bubble(theirs, wins: guess == "them", side: 1)
        }
        .onAppear { withAnimation(.spring(duration: 0.45, bounce: 0.35).delay(0.1)) { met = true } }
        .sensoryFeedback(.impact(weight: .heavy), trigger: met)
        .sound(.crit, trigger: met)
    }

    private func bubble(_ t: String, wins: Bool, side: CGFloat) -> some View {
        Image(systemName: TacticLook.symbol(t))
            .font(.system(size: 40, weight: .black))
            .foregroundStyle(.white)
            .frame(width: 104, height: 104)
            .background(TacticLook.color(t).gradient, in: .circle)
            .scaleEffect(met ? (wins ? 1.18 : guess == nil ? 1 : 0.78) : 1)
            .opacity(met && !wins && guess != nil ? 0.55 : 1)
            .conditionalEffect(.repeat(.glow(color: TacticLook.color(t), radius: 24), every: 1), condition: met && wins)
            .zIndex(wins ? 1 : 0)
    }
}

// MARK: - Playing a spar

/// A spar full screen: the fight, then the result (the same pieces as the boss fight).
struct SparPlayback: View {
    @Bindable var model: AppModel
    let spar: SparSummary
    let display: PetDisplay
    let foe: PetFigure.Look
    let close: () -> Void
    @State private var done = false

    var body: some View {
        ZStack {
            // The generated client types every BattleReplay as optional (the schema is shared with PetView.battle).
            if let replay = spar.replay {
                if done {
                    BattleResult(replay: replay, display: display, foe: foe, replayAgain: {
                        withAnimation(Motion.base) { done = false }
                    }, close: close, share: model.view)
                    .transition(.opacity)
                } else {
                    BattleReplayView(replay: replay, display: display, foe: foe, startAt: nil, close: close) {
                        withAnimation(Motion.base) { done = true }
                    }
                    .transition(.opacity)
                }
            }
        }
        .statusBarHidden()
    }
}

private struct NewsRow: View {
    let news: FriendNews
    let look: PetFigure.Look
    let cheer: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var icon: String {
        switch news.kind {
        case "evolve": "sparkles"
        case "capture": "circle.circle.fill"
        default: "star.fill"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            PetFigure(look: look, size: 40)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(4).background(Color.orange.gradient, in: .circle).offset(x: 4, y: 4)
                        .accessibilityHidden(true)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(news.text).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(news.date.dropFirst(5).replacingOccurrences(of: "-", with: "/")).font(.caption.monospacedDigit()).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Button(action: cheer) {
                Image(systemName: news.cheered ? "heart.fill" : "heart")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(news.cheered ? AnyShapeStyle(Color.pink) : AnyShapeStyle(Palette.muted))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(news.cheered)
            .changeEffect(.spray(origin: .center) { Image(systemName: "heart.fill").foregroundStyle(.pink) }, value: news.cheered, isEnabled: news.cheered && !reduceMotion)
            .sensoryFeedback(.impact(weight: .light), trigger: news.cheered)
            .accessibilityLabel(Text("喝彩"))
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
    }
}

/// Rings spreading out from the middle while it looks; nearby pets pop in around them.
private struct Radar: View {
    let players: [NearbyPlayers.Player]
    let add: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .stroke(Palette.accent.opacity(0.35), lineWidth: 1.5)
                    .phaseAnimator([0.0, 1.0]) { content, p in
                        content.scaleEffect(0.25 + 0.75 * p).opacity(reduceMotion ? 0.3 : 1 - p)
                    } animation: { p in
                        p == 1 ? .easeOut(duration: 2.4).delay(Double(i) * 0.8) : .linear(duration: 0)
                    }
            }
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            ForEach(Array(players.enumerated()), id: \.element.id) { i, p in
                Button { add(p.id) } label: {
                    VStack(spacing: 2) {
                        PetFigure(look: .pet(starter: p.starter, stage: p.stage, variant: p.variant, shiny: false), size: 52)
                        Text(p.name).font(.caption2.weight(.semibold)).lineLimit(1)
                    }
                }
                .buttonStyle(PressScale())
                .offset(x: cos(Double(i) * 2.4 - 0.6) * 78, y: sin(Double(i) * 2.4 - 0.6) * 62)
                .transition(.scale(scale: 0.3).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 190)
        .animation(Motion.pop, value: players)
        .sensoryFeedback(.impact(weight: .light), trigger: players.count)
    }
}

private struct ProfileID: Identifiable { let id: String }

/// A friend up close: their pet big (with its topper), name and title, how long it's been around, the record between
/// you (and your last few spars with them as pips), this week's walk together, their best fruit round; a gift and a
/// spar one tap away. A rival (sparred 7 days running) wears the bolt badge, glowing.
private struct FriendProfile: View {
    let friend: Friend
    /// Your recent spars with this friend, newest first (FriendsView.recent, last 3 days).
    let spars: [SparSummary]
    let canSpar: Bool
    let spar: () -> Void
    let gift: () -> Void
    let wave: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var waved = 0

    var body: some View {
        VStack(spacing: 16) {
            PetFigure(look: friend.look, size: 120, action: shown ? .happy : .idle)
                .topper(friend.topper, size: 120)
                // Rival: the same bolt badge as on their card, landing a beat after the pet and glowing.
                .overlay(alignment: .bottomTrailing) {
                    if friend.rival {
                        Image(systemName: "bolt.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.yellow, .black.opacity(0.7))
                            .scaleEffect(shown || reduceMotion ? 1 : 0.01)
                            .opacity(shown ? 1 : 0)
                            .animation(reduceMotion ? Motion.base : .spring(duration: 0.45, bounce: 0.5).delay(0.3), value: shown)
                            .conditionalEffect(.repeat(.glow(color: .yellow, radius: 12), every: 1.6), condition: shown && !reduceMotion)
                            .accessibilityLabel(Text("宿敌"))
                    }
                }
                // Waved at: it waves back, rocking side to side.
                .keyframeAnimator(initialValue: 0.0, trigger: waved) { content, a in content.rotationEffect(.degrees(a), anchor: .bottom) } keyframes: { _ in
                    SpringKeyframe(-9, duration: 0.15)
                    SpringKeyframe(9, duration: 0.18)
                    SpringKeyframe(-6, duration: 0.18)
                    SpringKeyframe(6, duration: 0.18)
                    SpringKeyframe(0, duration: 0.2)
                }
                .scaleEffect(shown ? 1 : 0.7)
                .padding(.top, 20)
            VStack(spacing: 6) {
                Text(friend.name).font(.title2.weight(.heavy))
                HStack(spacing: 6) {
                    if let title = friend.title {
                        Label(title, systemImage: "crown.fill").font(.caption.weight(.bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.yellow.opacity(0.22), in: .capsule)
                            .foregroundStyle(.orange)
                    }
                    Text("第 \(friend.dayNumber) 天").font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                }
            }
            HStack(spacing: 22) {
                stat(Text(verbatim: "\(friend.wins)–\(friend.losses)"), "figure.boxing")
                ZStack {
                    Circle().stroke(Palette.chip, lineWidth: 5)
                    Circle().trim(from: 0, to: shown ? min(1, Double(friend.togetherSteps) / Double(max(1, friend.togetherGoal))) : 0)
                        .stroke(friend.togetherSteps >= friend.togetherGoal ? Color.yellow : Palette.good, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "figure.2").font(.caption.weight(.bold)).foregroundStyle(Palette.good)
                }
                .frame(width: 46, height: 46)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("一起走"))
                .accessibilityValue(Text(verbatim: "\(friend.togetherSteps.formatted()) / \(friend.togetherGoal.formatted())"))
                stat(Text(verbatim: "\(friend.bestCatch)"), "basket.fill")
            }
            if !spars.isEmpty || friend.streak >= 2 { form }
            HStack(spacing: 12) {
                Button(action: gift) {
                    Image(systemName: friend.giftedToday ? "gift.fill" : "gift").font(.title3.weight(.bold)).frame(width: 56, height: 56)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .foregroundStyle(friend.giftedToday ? AnyShapeStyle(Palette.faint) : AnyShapeStyle(Color.pink))
                .background(Palette.chip, in: .circle)
                .disabled(friend.giftedToday)
                .accessibilityLabel(Text("送礼物"))
                Button {
                    waved += 1
                    wave()
                } label: {
                    Image(systemName: "hand.wave.fill").font(.title3.weight(.bold)).frame(width: 56, height: 56)
                        .symbolEffect(.wiggle, value: waved)
                }
                .buttonStyle(.plain)
                .foregroundStyle(friend.wavedToday ? AnyShapeStyle(Palette.faint) : AnyShapeStyle(Color.orange))
                .background(Palette.chip, in: .circle)
                .disabled(friend.wavedToday)
                .sensoryFeedback(.impact(weight: .light), trigger: waved)
                .accessibilityLabel(Text("打招呼"))
                Button(action: spar) {
                    Label("切磋", systemImage: "figure.boxing").frame(maxWidth: .infinity)
                }
                .primaryButton()
                .disabled(!canSpar)
                .opacity(canSpar ? 1 : 0.4)
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
        .animation(.spring(duration: 0.5, bounce: 0.35), value: shown)
        .animation(.smooth(duration: 0.9), value: shown)
        .onAppear { shown = true }
    }

    private func stat(_ value: Text, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(Palette.accent)
            value.font(.headline.monospacedDigit())
        }
        .frame(minWidth: 56)
        .accessibilityElement(children: .combine)
    }

    /// Your recent spars with them as pips, oldest to newest so the latest lands last: a gold crown for a win, a
    /// grey retry for a loss, an equals for a draw (the same icons as the 最近 list). A win streak ends it in a flame.
    private var form: some View {
        let pips = Array(spars.prefix(7).reversed())
        return HStack(spacing: 6) {
            ForEach(Array(pips.enumerated()), id: \.element.id) { i, s in
                Image(systemName: s.won == true ? "crown.fill" : s.won == false ? "arrow.counterclockwise" : "equal")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(s.won == true ? AnyShapeStyle(Color.white) : AnyShapeStyle(Palette.muted))
                    .frame(width: 24, height: 24)
                    .background(s.won == true ? AnyShapeStyle(Color.yellow.gradient) : AnyShapeStyle(Palette.chip), in: .circle)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                    .opacity(shown ? 1 : 0)
                    .animation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.5).delay(0.35 + Double(i) * 0.08), value: shown)
                    .accessibilityLabel(s.won == true ? Text("赢了") : s.won == false ? Text("差一点") : Text("平局"))
            }
            if friend.streak >= 2 {
                Label("\(friend.streak)", systemImage: "flame.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.orange)
                    .padding(.leading, 2)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                    .opacity(shown ? 1 : 0)
                    .animation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.5).delay(0.35 + Double(pips.count) * 0.08), value: shown)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// This week's growth, you and your friends side by side: the pets on bars that rise to their height, tallest first,
/// yours in colour. Growth, not steps: pets compete, health numbers stay private.
private struct WeekPodium: View {
    let me: PetFigure.Look
    let myTopper: String?
    let mine: Int
    let friends: [Friend]
    @State private var shown = false

    private struct Entry: Identifiable { let id: String; let look: PetFigure.Look; let topper: String?; let growth: Int; var name: String? = nil }

    var body: some View {
        let all = ([Entry(id: "me", look: me, topper: myTopper, growth: mine)] + friends.map { Entry(id: $0.id, look: $0.look, topper: $0.topper, growth: $0.weekGrowth, name: $0.name) })
            .sorted { $0.growth > $1.growth }
            .prefix(5)
        let top = max(1, all.first?.growth ?? 1)
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, e in
                VStack(spacing: 4) {
                    if i == 0 { Image(systemName: "crown.fill").font(.caption).foregroundStyle(.yellow) }
                    PetFigure(look: e.look, size: 40).topper(e.topper, size: 40)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(e.id == "me" ? AnyShapeStyle(Palette.accent.gradient) : AnyShapeStyle(Palette.chip))
                        .frame(width: 36, height: shown ? 14 + 70 * Double(e.growth) / Double(top) : 8)
                    Text(verbatim: "\(e.growth)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(Palette.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(e.name.map { Text($0) } ?? Text("我"))
                .accessibilityValue(Text(verbatim: "\(e.growth)"))
                .animation(.spring(duration: 0.6, bounce: 0.3).delay(Double(i) * 0.06), value: shown)
            }
        }
        .frame(maxWidth: .infinity)
        .surface()
        .onAppear { shown = true }
    }
}
