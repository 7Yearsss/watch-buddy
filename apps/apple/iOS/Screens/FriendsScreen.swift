import Pow
import PulselingKit
import SwiftUI

/// 好友 (docs/design/04, 好友玩法 v2): your pet and code, the tactic friends meet when they spar with you, your friends
/// with the record between you, and the last few spars both ways. Nothing here is explained in words: the tactic
/// triangle shows what beats what, the record is numbers and icons, a spar is one tap on a sweeping bar.
struct FriendsScreen: View {
    @Bindable var model: AppModel
    let view: PetView

    /// What in the pocket can go to a friend instead of the day's gift (packages/game POCKET_GIFTS).
    static func giftable(_ view: PetView) -> [String] {
        (view.world?.pocket ?? []).filter { $0.count > 0 && (PocketSheet.foods.contains($0.item) || PocketSheet.keepsakes.contains($0.item) || $0.item == "seed") }
            .map(\.item).sorted { PocketSheet.order($0) < PocketSheet.order($1) }
    }
    @State private var sparring: Friend?
    @State private var profile: String?
    /// The friend whose card was held: its little paper menu.
    @State private var menuFor: String?
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                PageSceneSlot(h: 16, gap: 28)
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
                    if f.friends.isEmpty {
                        empty(f)
                    } else {
                        WeekPodium(me: .init(view.display), myTopper: view.topper, mine: f.weekGrowth, friends: f.friends)
                        list(f)
                        if !f.news.isEmpty { news(f) }
                        Button { model.addingFriend = true } label: {
                            HStack(spacing: 8) {
                                PixelGlyph(kind: .plus, color: Color(red: 1, green: 0.94, blue: 0.80), size: 14)
                                Text("加好友")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .mainButton()
                    }
                    if !islandFriends.isEmpty { island }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .animation(Motion.slow, value: model.friends?.friends.map(\.id))
        }
        .navigationTitle("好友")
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
            if code != nil { model.addingFriend = true }
        }
        .sheet(isPresented: $model.addingFriend, onDismiss: { model.invite = nil }) {
            AddFriendSheet(
                model: model,
                code: model.friends?.code ?? "",
                prefill: model.invite ?? "",
                me: .init(id: model.friends?.code ?? "", name: view.petName ?? view.display.stageName, starter: view.display.starter.rawValue, stage: view.display.stage.rawValue, variant: view.display.adultForm ?? view.display.adultVariant)
            )
            .presentationDetents([.large])
        }
        .sheet(item: Binding(get: { profile.map { ProfileID(id: $0) } }, set: { profile = $0?.id })) { p in
            if let friend = model.friends?.friends.first(where: { $0.id == p.id }) {
                FriendProfile(
                    friend: friend,
                    spars: (model.friends?.recent ?? []).filter { $0.friendId == friend.id },
                    canSpar: !friend.sparredToday && (model.friends?.sparsLeft ?? 0) > 0,
                    pocket: Self.giftable(view)
                ) {
                    profile = nil
                    Task { try? await Task.sleep(for: .milliseconds(350)); sparring = friend }
                } gift: { item in
                    Task { await model.sendGift(friend.id, item: item) }
                } wave: {
                    Task { await model.wave(at: friend.id) }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Paper.card)
                .environment(\.colorScheme, .light)
                .environment(\.inJournal, true)
            }
        }
        .sheet(item: $sparring) { friend in
            SparSheet(model: model, view: view, friend: friend)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $naming) {
            PaperNameSheet(name: $name, placeholder: view.display.stageName) { new in Task { await model.setPetName(new) } }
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
                        Text(view.petName ?? view.display.stageName.localizedCapitalized).font(PixelFont.font(24)).foregroundStyle(Paper.ink)
                        PixelIcon(name: "Scroll", size: 16).opacity(0.6)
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

    // MARK: Friends

    private func empty(_ f: FriendsView) -> some View {
        VStack(spacing: 18) {
            HStack(spacing: -18) {
                PetFigure(look: .init(view.display), size: 96)
                PetFigure(look: .pet(starter: "grass", stage: "baby", variant: nil, shiny: false), size: 96, dim: true)
                    .scaleEffect(x: -1)
            }
            // What a friend brings, an icon and a word each (no sentence), so the empty page says why to add one.
            HStack(spacing: 0) {
                ForEach([("Spar", "切磋"), ("Gift", "礼物"), ("Trophy", "周榜"), ("Wave", "打招呼")], id: \.0) { item in
                    VStack(spacing: 5) {
                        PixelIcon(name: item.0, size: 26)
                            .frame(width: 44, height: 44)
                            .pixelBox(fill: Paper.well.opacity(0.3), border: Paper.soft.opacity(0.5), notch: 4)
                        Text(LocalizedStringKey(item.1)).font(.caption.weight(.bold)).foregroundStyle(Paper.soft)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .combine)
            Button { model.addingFriend = true } label: {
                HStack(spacing: 8) {
                    PixelGlyph(kind: .plus, color: Color(red: 1, green: 0.94, blue: 0.80), size: 14)
                    Text("加好友")
                }
                .frame(maxWidth: .infinity)
            }
            .mainButton()
        }
        .frame(maxWidth: .infinity)
        .surface()
    }

    /// The wild ones it made friends with (visitors at home, residents of the places, eggs from a trip): friends too,
    /// so the page has someone on it before any person is added. Each with its name and where it lives.
    private var islandFriends: [String] {
        view.roster.filter { $0.captured && $0.how != nil && $0.how?.rawValue != "beat" }.map(\.id)
    }

    private var island: some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "Heart", title: Text("岛上的朋友"), right: "\(islandFriends.count)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], spacing: 12) {
                ForEach(islandFriends, id: \.self) { id in
                    let r = view.roster.first { $0.id == id }
                    VStack(spacing: 4) {
                        PetFigure(look: .wild(id: id, caught: true), size: 52)
                        Text(verbatim: r?.name ?? "").font(.caption.weight(.semibold)).lineLimit(1)
                        if let land = r?.land {
                            Text(Trips.name(land)).font(.caption2).foregroundStyle(Paper.soft)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .surface()
    }

    private func list(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "Friends", title: Text("好友"), right: "\(f.friends.count)")
            ForEach(f.friends, id: \.id) { friend in
                FriendCard(friend: friend, names: f.tacticNames.additionalProperties, sparsLeft: f.sparsLeft) {
                    sparring = friend
                } gift: {
                    Task { await model.sendGift(friend.id) }
                } wave: {
                    Task { await model.wave(at: friend.id) }
                } together: {
                    Task { await model.claimTogether(friend.id) }
                }
                .transition(.scale(scale: 0.92).combined(with: .opacity))
                .contentShape(.rect)
                .onTapGesture { profile = friend.id }
                .onLongPressGesture(minimumDuration: 0.4) { menuFor = friend.id }
                .popover(isPresented: Binding(get: { menuFor == friend.id }, set: { if !$0 { menuFor = nil } }), arrowEdge: .top) {
                    FriendMenu(name: friend.name) {
                        menuFor = nil
                        model.pendingVisit = friend.id
                    } remove: {
                        menuFor = nil
                        Task { await model.removeFriend(friend.id) }
                    }
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Paper.card)
                }
            }
        }
    }

    /// Friends' big moments: their pet, what happened, and a heart to cheer.
    private func news(_ f: FriendsView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PixelHead(icon: "News", title: Text("动态"))
            VStack(spacing: 0) {
                ForEach(f.news, id: \.key) { n in
                    NewsRow(news: n, look: look(n.friendId, in: f)) {
                        Task { await model.cheer(n.key) }
                    }
                    if n.key != f.news.last?.key { DottedRule().padding(.leading, 60).padding(.vertical, 2) }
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
    var look: PetFigure.Look { .pet(starter: starter, stage: stage, variant: form ?? variant, shiny: false) }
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
                    ctx.stroke(line, with: .color(Paper.soft.opacity(0.4)), style: StrokeStyle(lineWidth: 2.5, dash: [2, 4]))
                    var head = Path()
                    head.move(to: end)
                    head.addLine(to: CGPoint(x: end.x - ux * 10 - uy * 6, y: end.y - uy * 10 + ux * 6))
                    head.move(to: end)
                    head.addLine(to: CGPoint(x: end.x - ux * 10 + uy * 6, y: end.y - uy * 10 - ux * 6))
                    ctx.stroke(head, with: .color(Paper.soft.opacity(0.4)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
            }
            ForEach(Array(TacticLook.all.enumerated()), id: \.element) { i, t in
                let on = selected == t
                Button { pick(t) } label: {
                    VStack(spacing: 4) {
                        PixelIcon(name: TacticLook.pixel(t), size: 32)
                            .frame(width: 56, height: 56)
                            .pixelBox(fill: TacticLook.color(t).opacity(on ? 0.4 : 0.16), border: on ? Paper.ink : Paper.soft.opacity(0.35), notch: 6)
                            .scaleEffect(on ? 1.08 : 1)
                        Text(names[t] ?? t).font(.caption.weight(.heavy)).foregroundStyle(on ? Paper.ink : Paper.soft)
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
                .font(PixelFont.font(20))
                .foregroundStyle(Paper.ink)
                .tracking(3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .layoutPriority(1)
                .textSelection(.enabled)
            Button {
                UIPasteboard.general.string = code
                copied.toggle()
            } label: {
                VStack(spacing: 1) {
                    PixelIcon(name: "Invite", size: 18)
                    Text("复制").font(PixelFont.font(10)).foregroundStyle(Paper.soft)
                }
                .frame(minWidth: 32, minHeight: 36).contentShape(.rect)
            }
            .buttonStyle(PressScale())
            .changeEffect(.rise(origin: .top) { PixelGlyph(kind: .check, color: Paper.good, size: 12) }, value: copied)
            .accessibilityLabel(Text("复制"))
            ShareLink(item: URL(string: "https://api.pulseling.workers.dev/f/\(code)")!) {
                VStack(spacing: 1) {
                    PixelIcon(name: "Arrow", size: 18)
                    Text("分享").font(PixelFont.font(10)).foregroundStyle(Paper.soft)
                }
                .frame(minWidth: 32, minHeight: 36).contentShape(.rect)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .pixelBox(fill: Paper.well.opacity(0.3), border: Paper.soft.opacity(0.5), notch: 4)
        .sensoryFeedback(.success, trigger: copied)
    }
}

private struct FriendCard: View {
    let friend: Friend
    let names: [String: String]
    /// Spars left today (3 a day across all friends).
    let sparsLeft: Int
    let spar: () -> Void
    let gift: () -> Void
    let wave: () -> Void
    let together: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringShown = false
    private var ringReady: Bool { friend.togetherSteps >= friend.togetherGoal && !friend.togetherClaimed }
    private var canSpar: Bool { !friend.sparredToday && sparsLeft > 0 }

    private var walked: Double { min(1, Double(friend.togetherSteps) / Double(max(1, friend.togetherGoal))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                avatar
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(friend.name).font(PixelFont.font(16)).foregroundStyle(Paper.ink).lineLimit(1)
                        if let title = friend.title {
                            HStack(spacing: 3) {
                                PixelGlyph(kind: .star, color: ItemLook.gold, size: 10)
                                Text(title).font(PixelFont.font(12)).foregroundStyle(Paper.ink).lineLimit(1)
                            }
                            .padding(.horizontal, 6).frame(height: 20)
                            .pixelBox(fill: ItemLook.gold.opacity(0.25), border: Paper.soft.opacity(0.5), notch: 2)
                        }
                    }
                    HStack(spacing: 10) {
                        stat(Text("胜负"), Text(verbatim: "\(friend.wins)–\(friend.losses)"), color: Paper.ink)
                        if friend.streak >= 2 {
                            stat(Text("连胜"), Text(verbatim: "\(friend.streak)"), color: Paper.fire)
                        }
                        if friend.bestCatch > 0 {
                            stat(Text("接果"), Text(verbatim: "\(friend.bestCatch)"), color: Paper.good)
                        }
                        if friend.grudge > 0 {
                            stat(Text("不服"), Text(verbatim: "\(friend.grudge)"), color: Paper.fire)
                        }
                    }
                    // This week's walk together: your steps and theirs filling one bar; gold once it closes.
                    HStack(spacing: 6) {
                        Text("一起走").font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                        PixelBar(value: ringShown ? walked : 0, color: walked >= 1 ? ItemLook.gold : Paper.good, segments: 10, height: 6)
                    }
                    .accessibilityHidden(true)
                    // Their last defences, newest first: the read on what they'll do.
                    if !friend.defenceHistory.isEmpty {
                        HStack(spacing: 4) {
                            Text("守过").font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
                            ForEach(Array(friend.defenceHistory.prefix(5).enumerated()), id: \.offset) { i, t in
                                PixelIcon(name: TacticLook.pixel(t.rawValue), size: 16)
                                    .opacity(1 - Double(i) * 0.16)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(friend.defenceHistory.map { names[$0.rawValue] ?? $0.rawValue }.joined(separator: "、")))
                    }
                }
                Spacer(minLength: 0)
            }
            // Today's three: each named; once done it fades and says so.
            HStack(spacing: 8) {
                action(icon: "Gift", done: friend.giftedToday, enabled: !friend.giftedToday, tint: Color.pink.opacity(0.22),
                       title: friend.giftedToday ? Text("已送") : Text("送礼"), run: gift)
                    .changeEffect(.spray(origin: .center) { PixelGlyph(kind: .heart, color: .pink, size: 12) }, value: friend.giftedToday, isEnabled: friend.giftedToday && !reduceMotion)
                    .sound(.soft, trigger: friend.giftedToday)
                action(icon: "Wave", done: friend.wavedToday, enabled: !friend.wavedToday, tint: Paper.walk.opacity(0.22),
                       title: friend.wavedToday ? Text("挥过") : Text("挥手"), run: wave)
                action(icon: "Spar", done: friend.sparredToday, enabled: canSpar, tint: Paper.fire.opacity(0.3),
                       title: friend.sparredToday ? Text("切过") : Text("切磋 \(sparsLeft)/3"), run: spar)
            }
        }
        .surface(padding: 14)
    }

    private func stat(_ name: Text, _ value: Text, color: Color) -> some View {
        HStack(spacing: 3) {
            name.font(.caption2.weight(.semibold)).foregroundStyle(Paper.soft)
            value.font(PixelFont.font(14)).monospacedDigit().foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }

    private func action(icon: String, done: Bool, enabled: Bool, tint: Color, title: Text, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 5) {
                PixelIcon(name: icon, size: 20)
                title.font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.opacity)
            }
            .foregroundStyle(Paper.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .opacity(enabled ? 1 : 0.45)
            .pixelBox(fill: enabled ? tint : Paper.well.opacity(0.25), border: enabled ? Paper.ink : Paper.soft.opacity(0.35), notch: 4)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .sensoryFeedback(.impact(weight: .light), trigger: done)
        .animation(Motion.base, value: done)
    }

    /// The pet in a box; once the walk together closes and the band is not yet taken the box glows gold: tap it.
    private var avatar: some View {
        PetFigure(look: friend.look, size: 52)
            .topper(friend.topper, size: 52)
            .frame(width: 64, height: 64)
            .pixelBox(fill: Paper.well.opacity(0.3), border: walked >= 1 ? ItemLook.gold : Paper.soft.opacity(0.5), notch: 6)
            .shimmer(walked >= 1)
            .onAppear { withAnimation(.smooth(duration: 1).delay(0.2)) { ringShown = true } }
            .conditionalEffect(.repeat(.glow(color: .yellow, radius: 14), every: 1.4), condition: ringReady && !reduceMotion)
            .changeEffect(.spray(origin: .center) { PixelGlyph(kind: .heart, color: ItemLook.gold, size: 12) }, value: friend.togetherClaimed, isEnabled: friend.togetherClaimed && !reduceMotion)
            .onTapGesture { if ringReady { together() } }
            .sensoryFeedback(.success, trigger: friend.togetherClaimed)
            // The walk-together box as one element; closed and waiting, activating it takes the band.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("一起走"))
            .accessibilityValue(Text(verbatim: "\(friend.togetherSteps.formatted()) / \(friend.togetherGoal.formatted())"))
            .accessibilityAddTraits(ringReady ? .isButton : [])
            .accessibilityAction { if ringReady { together() } }
            .overlay(alignment: .bottomTrailing) {
                if friend.rival {
                    PixelIcon(name: "Explosion", size: 22).offset(x: 4, y: 4)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("宿敌"))
                }
            }
    }
}

struct SparRow: View {
    let spar: SparSummary
    let look: PetFigure.Look
    let open: () -> Void
    let react: (String) -> Void

    static let emoji = ["grr": "😤", "respect": "🤝", "lol": "😂"]
    @State private var reacting = false

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    PetFigure(look: look, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(verbatim: spar.challenged ? "→" : "←").font(PixelFont.font(12)).foregroundStyle(Paper.soft)
                            Text(spar.friendName).font(.subheadline.weight(.semibold))
                        }
                        HStack(spacing: 6) {
                            PixelIcon(name: TacticLook.pixel(spar.challenged ? spar.attack.rawValue : spar.defence.rawValue), size: 18)
                            if spar.guess == .me { PixelIcon(name: "Vision", size: 18) }
                            if let theirs = spar.theirReaction { Text(Self.emoji[theirs] ?? "") }
                        }
                        .font(.caption.weight(.bold))
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        if spar.won == true {
                            PixelGlyph(kind: .star, color: ItemLook.gold, size: 16)
                        } else if spar.won == false {
                            PixelGlyph(kind: .question, color: Paper.soft, size: 16)
                        } else {
                            Rectangle().fill(Paper.soft).frame(width: 12, height: 2)
                        }
                    }
                    .frame(width: 20, height: 20)
                        .accessibilityLabel(spar.won == true ? Text("赢了") : spar.won == false ? Text("差一点") : Text("平局"))
                }
            }
            .buttonStyle(.plain)
            if let mine = spar.myReaction {
                Text(Self.emoji[mine] ?? "").font(.title3).frame(width: 36)
            } else {
                Button { reacting = true } label: {
                    PixelIcon(name: "Wave", size: 22).opacity(0.7).frame(width: 36, height: 36)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel(Text("回应"))
                .popover(isPresented: $reacting) {
                    HStack(spacing: 6) {
                        ForEach(["grr", "respect", "lol"], id: \.self) { e in
                            Button { reacting = false; react(e) } label: { Text(Self.emoji[e] ?? e).font(.title).frame(width: 48, height: 48) }
                                .buttonStyle(PressScale())
                        }
                    }
                    .padding(8)
                    .presentationCompactAdaptation(.popover)
                    .presentationBackground(Paper.card)
                }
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
                            .background(Tone.chip, in: .rect(cornerRadius: 12))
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
                .buttonBorderShape(.roundedRectangle(radius: 8))
                .tint(Paper.well)
                ShareLink(item: URL(string: "https://api.pulseling.workers.dev/f/\(code)")!) {
                    HStack(spacing: 6) {
                        PixelIcon(name: "Arrow", size: 18)
                        Text(verbatim: code)
                    }
                }
                .otherButtonSmall()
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
                PixelIcon(name: "Fireball", size: 28).opacity(0.4).padding(.bottom, 30)
                    .accessibilityHidden(true)
                Spacer()
                VStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ForEach(Array(friend.defenceHistory.prefix(5).enumerated()), id: \.offset) { i, t in
                            PixelIcon(name: TacticLook.pixel(t.rawValue), size: 16)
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
                    else {
                        HStack(spacing: 8) {
                            PixelIcon(name: "Fireball", size: 24)
                            Text("开打")
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .mainButton()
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
                    Capsule().fill(Tone.ink)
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
        PixelIcon(name: TacticLook.pixel(t), size: 56)
            .frame(width: 104, height: 104)
            .pixelBox(fill: TacticLook.color(t).opacity(0.45), notch: 8)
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
        case "evolve": "Upgrade"
        case "capture": "OrbLight"
        default: "News"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            PetFigure(look: look, size: 40)
                .overlay(alignment: .bottomTrailing) {
                    PixelIcon(name: icon, size: 16).offset(x: 6, y: 6)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(news.text).font(.subheadline.weight(.semibold)).foregroundStyle(Paper.ink).lineLimit(2)
                Text(news.date.dropFirst(5).replacingOccurrences(of: "-", with: "/")).font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.soft)
            }
            Spacer(minLength: 0)
            Button(action: cheer) {
                PixelGlyph(kind: .heart, color: news.cheered ? .pink : Paper.soft.opacity(0.5), filled: news.cheered, size: 20)
                    .scaleEffect(news.cheered ? 1.1 : 1)
                    .animation(Motion.pop, value: news.cheered)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(news.cheered)
            .changeEffect(.spray(origin: .center) { PixelGlyph(kind: .heart, color: .pink, size: 12) }, value: news.cheered, isEnabled: news.cheered && !reduceMotion)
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
            PixelIcon(name: "Vision", size: 28)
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
    /// What in the pocket could go instead of the day's gift (held down on the gift button).
    let pocket: [String]
    let spar: () -> Void
    /// nil: the day's own gift.
    let gift: (String?) -> Void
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
                        PixelIcon(name: "Explosion", size: 34)
                            .scaleEffect(shown || reduceMotion ? 1 : 0.01)
                            .opacity(shown ? 1 : 0)
                            .animation(reduceMotion ? Motion.base : .spring(duration: 0.45, bounce: 0.5).delay(0.3), value: shown)
                            .conditionalEffect(.repeat(.glow(color: .yellow, radius: 12), every: 1.6), condition: shown && !reduceMotion)
                            .accessibilityElement(children: .ignore)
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
                Text(friend.name).font(PixelFont.font(24)).foregroundStyle(Paper.ink)
                HStack(spacing: 6) {
                    if let title = friend.title {
                        HStack(spacing: 3) {
                            PixelGlyph(kind: .star, color: ItemLook.gold, size: 10)
                            Text(title).font(PixelFont.font(12)).foregroundStyle(Paper.ink)
                        }
                        .padding(.horizontal, 8).frame(height: 22)
                        .pixelBox(fill: ItemLook.gold.opacity(0.25), border: Paper.soft.opacity(0.5), notch: 2)
                    }
                    Text("第 \(friend.dayNumber) 天").font(PixelFont.font(12)).foregroundStyle(Paper.soft)
                }
            }
            HStack(spacing: 22) {
                stat(Text(verbatim: "\(friend.wins)–\(friend.losses)"), "Punch")
                VStack(spacing: 6) {
                    PixelIcon(name: "Boot", size: 22)
                    PixelBar(value: shown ? min(1, Double(friend.togetherSteps) / Double(max(1, friend.togetherGoal))) : 0,
                             color: friend.togetherSteps >= friend.togetherGoal ? ItemLook.gold : Paper.good, segments: 8, height: 6)
                        .frame(width: 64)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("一起走"))
                .accessibilityValue(Text(verbatim: "\(friend.togetherSteps.formatted()) / \(friend.togetherGoal.formatted())"))
                stat(Text(verbatim: "\(friend.bestCatch)"), "Harvest")
            }
            if !spars.isEmpty || friend.streak >= 2 { form }
            HStack(spacing: 12) {
                // A tap gives the day's gift; held, it offers what's in the pocket instead.
                Menu {
                    ForEach(pocket, id: \.self) { item in
                        Button { gift(item) } label: { Text(PocketSheet.name(item)) }
                    }
                } label: {
                    ZStack {
                        PixelIcon(name: "Gift", size: 30).opacity(friend.giftedToday ? 0.35 : 1)
                        if friend.giftedToday { PixelGlyph(kind: .check, color: Paper.good, size: 16) }
                    }
                    .frame(width: 56, height: 56)
                    .pixelBox(fill: friend.giftedToday ? Paper.well.opacity(0.25) : Color.pink.opacity(0.22), border: friend.giftedToday ? Paper.soft.opacity(0.35) : Paper.ink, notch: 6)
                } primaryAction: {
                    gift(nil)
                }
                .menuStyle(.button)
                .buttonStyle(PressScale())
                .disabled(friend.giftedToday)
                .accessibilityLabel(Text("送礼物"))
                Button {
                    waved += 1
                    wave()
                } label: {
                    PixelIcon(name: "Wave", size: 30).opacity(friend.wavedToday ? 0.35 : 1)
                        .frame(width: 56, height: 56)
                        .pixelBox(fill: friend.wavedToday ? Paper.well.opacity(0.25) : Paper.fire.opacity(0.22), border: friend.wavedToday ? Paper.soft.opacity(0.35) : Paper.ink, notch: 6)
                }
                .buttonStyle(PressScale())
                .disabled(friend.wavedToday)
                .sensoryFeedback(.impact(weight: .light), trigger: waved)
                .accessibilityLabel(Text("打招呼"))
                Button(action: spar) {
                    HStack(spacing: 8) {
                        PixelIcon(name: "Punch", size: 22)
                        Text("切磋")
                    }
                    .frame(maxWidth: .infinity)
                }
                .mainButton()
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
            PixelIcon(name: icon, size: 22)
            value.font(PixelFont.font(16)).monospacedDigit().foregroundStyle(Paper.ink)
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
                ZStack {
                    if s.won == true {
                        PixelGlyph(kind: .star, color: .white, size: 12)
                    } else if s.won == false {
                        PixelGlyph(kind: .question, color: Paper.soft, size: 12)
                    } else {
                        Rectangle().fill(Paper.soft).frame(width: 10, height: 2)
                    }
                }
                    .frame(width: 24, height: 24)
                    .pixelBox(fill: s.won == true ? ItemLook.gold : Paper.well.opacity(0.4), border: Paper.ink, notch: 2)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                    .opacity(shown ? 1 : 0)
                    .animation(reduceMotion ? Motion.base : .spring(duration: 0.4, bounce: 0.5).delay(0.35 + Double(i) * 0.08), value: shown)
                    .accessibilityLabel(s.won == true ? Text("赢了") : s.won == false ? Text("差一点") : Text("平局"))
            }
            if friend.streak >= 2 {
                HStack(spacing: 2) {
                    PixelIcon(name: "Fireball", size: 18)
                    Text(verbatim: "\(friend.streak)").font(PixelFont.font(12)).foregroundStyle(Paper.fire)
                }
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
        VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: "Trophy", title: Text("本周成长"))
            HStack(alignment: .bottom, spacing: 14) {
            ForEach(Array(all.enumerated()), id: \.element.id) { i, e in
                VStack(spacing: 4) {
                    if i == 0 { PixelGlyph(kind: .star, color: ItemLook.gold, size: 12) } else { Color.clear.frame(width: 12, height: 12) }
                    PetFigure(look: e.look, size: 40).topper(e.topper, size: 40)
                    Group { if let n = e.name { Text(verbatim: n) } else { Text("我") } }
                        .font(.caption2.weight(.semibold)).foregroundStyle(Paper.ink).lineLimit(1).frame(maxWidth: 48)
                    Color.clear
                        .frame(width: 36, height: shown ? 14 + 70 * Double(e.growth) / Double(top) : 8)
                        .pixelBox(fill: e.id == "me" ? Paper.good.opacity(0.75) : Paper.well.opacity(0.6), border: Paper.ink, notch: 2)
                    Text(verbatim: "\(e.growth)").font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.soft)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(e.name.map { Text($0) } ?? Text("我"))
                .accessibilityValue(Text(verbatim: "\(e.growth)"))
                .animation(.spring(duration: 0.6, bounce: 0.3).delay(Double(i) * 0.06), value: shown)
            }
            }
            .frame(maxWidth: .infinity)
        }
        .surface()
        .onAppear { shown = true }
    }
}

/// Held on a friend's card: go and look round their island, or remove them. Removing takes a second tap (it can't be
/// undone), and the second tap's ask lapses by itself.
private struct FriendMenu: View {
    let name: String
    let visit: () -> Void
    let remove: () -> Void
    @State private var armed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name).font(PixelFont.font(14)).foregroundStyle(Paper.soft)
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 2)
            row("去岛上逛逛", icon: "sailboat.fill", tint: Paper.ink, action: visit)
            Divider().overlay(Paper.soft.opacity(0.3)).padding(.horizontal, 12)
            row(armed ? "再点一下删除" : "删除好友", icon: "person.badge.minus", tint: Palette.bad) {
                if armed { remove() } else { withAnimation(Motion.fast) { armed = true } }
            }
            .contentTransition(.opacity)
        }
        .padding(.bottom, 6)
        .frame(minWidth: 200)
        .sensoryFeedback(.warning, trigger: armed) { _, on in on }
        .task(id: armed) {
            guard armed else { return }
            try? await Task.sleep(for: .seconds(3))
            withAnimation(Motion.fast) { armed = false }
        }
    }

    private func row(_ title: LocalizedStringKey, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 22)
                Text(title)
                Spacer(minLength: 0)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12).frame(height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(PressScale())
    }
}
