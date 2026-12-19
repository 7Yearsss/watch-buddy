import AuthenticationServices
import PulselingKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 设置: the four notification switches, Health access, taking your data with you, and — far from everything else —
/// deleting all data (held down, so it can't be hit by accident). At the very bottom, what version this is.
struct SettingsScreen: View {
    @Bindable var model: AppModel
    let check: CheckModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.closeJournal) private var closer
    @AppStorage("notify.morning") private var morning = true
    @AppStorage("notify.boss") private var boss = true
    @AppStorage("notify.letter") private var letter = true
    @AppStorage("notify.friends") private var friends = true
    @AppStorage("notify.trip") private var trip = true
    @AppStorage(BedtimeNudge.enabledKey) private var bedtime = true
    @AppStorage(RunNudge.enabledKey) private var run = true
    @AppStorage(Unlocks.newbieKey) private var newbie = false
    @AppStorage(Sound.enabledKey) private var sound = true
    @AppStorage(Babble.enabledKey) private var voice = true
    @AppStorage(SkyReader.enabledKey) private var sky = false
    @AppStorage(HealthReader.cycleKey) private var cycle = false
    @AppStorage(CompanionLive.key) private var island = false
    @State private var confirmDelete = false
    @State private var plusShown = false
    /// Held on the version line: a few things for looking at what is a long way off (the island at a later stage).
    @AppStorage("devMode") private var devMode = false
    @AppStorage("debug.stage") private var previewStage = -1
    /// Plus is on: the App Store's own sheet to change or cancel it.
    @State private var manageShown = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    accountGroup
                    notifyGroup
                    soundGroup
                    group("Ring", "图标") { IconPicker() }
                    group("Heal", "健康数据") {
                        VStack(spacing: 10) {
                            // Easy days (docs/design/39 §5.4): off until turned on here; only "easy day" leaves the phone.
                            switchRow("Moon", "经期", $cycle)
                                .onChange(of: cycle) { _, on in if on { Task { await model.enableCycle() } } }
                            Button {
                                if let url = URL(string: "x-apple-health://") { UIApplication.shared.open(url) }
                            } label: {
                                Text("在「健康」App 里管理权限").frame(maxWidth: .infinity)
                            }
                            .otherButtonSmall()
                        }
                    }
                    group("Talk", "宠物的话") {
                        switchRow("Talk", "AI 写", Binding(get: { model.view?.aiOk == true }, set: { on in Task { await model.setAi(on) } }))
                    }
                    if let export {
                        ShareLink(item: export, preview: SharePreview(Text(verbatim: export.name))) {
                            HStack(spacing: 8) {
                                PixelIcon(name: "Arrow", size: 20)
                                Text("导出我的数据")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .otherButtonSmall()
                    }
                    // The first week opens a thing a day (docs/design/54); someone who'd rather see it all can.
                    if newbie, (model.view?.dayNumber ?? 99) < Unlocks.allDay {
                        Button {
                            newbie = false
                            Analytics.event("unlock_all", ["day": model.view?.dayNumber ?? 0])
                        } label: {
                            HStack(spacing: 8) {
                                PixelIcon(name: "Upgrade", size: 20)
                                Text("现在全部打开")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .otherButtonSmall()
                    }
                    if devMode {
                        group("Hook", "开发") {
                            NavigationLink { UploadedRow(model: model) } label: {
                                Text("昨天上传的一行").foregroundStyle(Paper.ink).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Stepper(value: $previewStage, in: -1...7) {
                                HStack {
                                    Text(verbatim: "Island stage").foregroundStyle(Paper.ink)
                                    Spacer()
                                    Text(verbatim: previewStage < 0 ? "—" : "\(previewStage)").foregroundStyle(Paper.soft).monospacedDigit()
                                }
                            }
                        }
                    }
                    #if DEBUG
                    if !model.demo {
                        group("Hook", "开发") {
                            NavigationLink("S2 检查（HealthKit、唤醒、推送）") { CheckView(model: check) }
                        }
                    }
                    #endif
                    VStack(alignment: .leading, spacing: 8) {
                        HoldToDelete(look: look, busy: model.busy == "delete") { confirmDelete = true }
                            .paperCard()
                        Text("服务器上你的账号、存档和上传过的每一行都会删除，不能恢复。手机上的健康数据不受影响。")
                            .font(.footnote).foregroundStyle(Paper.soft)
                            .padding(.horizontal, 4)
                    }
                    AboutRow(look: look ?? .pet(starter: "water", stage: "baby", variant: nil, shiny: false))
                        .paperCard()
                    HStack(spacing: 10) {
                        Link(destination: Plus.privacy) { Text("隐私政策").frame(maxWidth: .infinity) }.otherButtonSmall()
                        Link(destination: Plus.terms) { Text("使用条款").frame(maxWidth: .infinity) }.otherButtonSmall()
                        Link(destination: Plus.support) { Text("帮助").frame(maxWidth: .infinity) }.otherButtonSmall()
                    }
                    // What its health talk is for (docs/design/44 §4; App Review 1.4.1).
                    Text("健康生活方式用途，不是医疗建议，不用于诊断或治疗。")
                        .font(.caption2).foregroundStyle(Paper.soft)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 4)
                    // The packs' credit (CC BY 4.0 asks for it; Shared/Sprites/LICENSE-creatures.txt has the rest).
                    Text(verbatim: "Creatures: scarloxy (CC BY 4.0) · Aaron Sprites · Art: Pixel-Boy, AAA (Ninja Adventure) · Sound: Kenney")
                        .font(.caption2).foregroundStyle(Paper.soft)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            // A page of the journal: on its paper.
            .containerBackground(closer == nil ? AnyShapeStyle(Palette.bg) : AnyShapeStyle(.clear), for: .navigation)
            .toolbar {
                if closer != nil {
                    // A page of the journal: the way out is the book's strap.
                    ToolbarItem(placement: .principal) {
                        Text("设置").font(PixelFont.font(24)).foregroundStyle(Paper.ink).accessibilityAddTraits(.isHeader)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                }
            }
            .task { await model.loadAccount() }
            .sheet(isPresented: $plusShown) { PlusSheet(model: model) }
            .confirmationDialog("删除全部数据？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("删除，不能恢复", role: .destructive) { Task { await model.deleteEverything() } }
            } message: {
                if model.account?.plus == true {
                    // Deleting the account doesn't stop the App Store billing (App Review 5.1.1(v)).
                    Text("宠物和图鉴会一起消失。订阅不会自动取消，要在 iPhone 的“设置 › Apple 账户 › 订阅”里取消。")
                } else {
                    Text("宠物和图鉴会一起消失。")
                }
            }
        }
    }

    // MARK: Groups

    /// A heading and, under it, a paper card.
    private func group<Content: View>(_ icon: String, _ title: LocalizedStringKey, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PixelHead(icon: icon, title: Text(title))
            content().paperCard()
        }
    }

    /// One switch: its pixel icon, its name, and the wax seal box.
    private func switchRow(_ icon: String, _ title: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                PixelIcon(name: icon, size: 26)
                Text(title).foregroundStyle(Paper.ink)
            }
        }
        .toggleStyle(SealToggleStyle())
    }

    private var notifyGroup: some View {
        group("Notify", "通知") {
            VStack(spacing: 10) {
                switchRow("Sun", "早上开奖", $morning)
                switchRow("Armor", "周 Boss 来了", $boss)
                switchRow("Mail", "来信", $letter)
                switchRow("Spar", "好友切磋", $friends)
                switchRow("Travel", "旅行到站", $trip)
                switchRow("Bedtime", "睡前", $bedtime)
                    .onChange(of: bedtime) { _, on in
                        if on, let v = model.view { Task { await BedtimeNudge.update(v) } } else { BedtimeNudge.cancel() }
                    }
                // Sunday at five, only when today alone decides whether the run of weeks goes on.
                switchRow("OrbFire", "连续周", $run)
                    .onChange(of: run) { _, _ in
                        if let v = model.view { let lit = model.todayLit; Task { await RunNudge.update(v, todayLit: lit) } }
                    }
                // The pet with today's steps in the Dynamic Island and on the Lock Screen.
                switchRow("Ring", "灵动岛", $island)
                    .onChange(of: island) { _, on in
                        if on { Task { await model.refreshToday() } } else { CompanionLive.stop() }
                    }
            }
        }
    }

    private var soundGroup: some View {
        group("Sing", "音效") {
            VStack(spacing: 10) {
                switchRow("Sing", "音效", $sound)
                switchRow("Speak", "它的声音", $voice).disabled(!sound).opacity(sound ? 1 : 0.5)
                switchRow("Rain", "真实天气", $sky)
                    .onChange(of: sky) { _, on in if on { SkyReader.shared.requestAccess() } }
            }
        }
    }

    /// Sign in with Apple until the save is linked (then just a tick), and Plus.
    private var accountGroup: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                if model.account?.apple == true {
                    HStack(spacing: 8) {
                        PixelGlyph(kind: .check, color: Paper.good, size: 16)
                        Text("已通过 Apple 登录").foregroundStyle(Paper.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    SignInWithAppleButton(.signIn) { $0.requestedScopes = [] } onCompletion: { result in
                        guard case .success(let auth) = result,
                              let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                              let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else { return }
                        Task { await model.signInWithApple(identityToken: token) }
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 48)
                    .opacity(model.busy == "apple" ? 0 : 1)
                    .overlay { if model.busy == "apple" { ProgressView() } }
                    .disabled(model.busy == "apple" || model.account == nil)
                    .transition(.opacity)
                }
            }
            .animation(Motion.base, value: model.account?.apple)
            .animation(Motion.fast, value: model.busy)
            .sensoryFeedback(.success, trigger: model.account?.apple) { old, new in old == false && new == true }

            DottedRule()

            Button { if model.account?.plus == true { manageShown = true } else { plusShown = true } } label: {
                HStack(spacing: 10) {
                    PixelIcon(name: "Plus", size: 26)
                    Text(verbatim: "Pulseling Plus").font(PixelFont.font(16))
                    Spacer()
                    if model.account?.plus == true {
                        PixelGlyph(kind: .check, color: Paper.good, size: 16).transition(.scale.combined(with: .opacity))
                    } else {
                        PixelGlyph(kind: .star, color: ItemLook.gold, size: 16)
                    }
                }
                .foregroundStyle(Paper.ink)
                .contentShape(.rect)
            }
            .buttonStyle(PressScale())
            .animation(Motion.pop, value: model.account?.plus)
            .manageSubscriptionsSheet(isPresented: $manageShown)
            .onChange(of: manageShown) { _, open in if !open { Task { await Plus.sync(model) } } }
        }
        .paperCard()
    }

    private var look: PetFigure.Look? { model.view.map { PetFigure.Look($0.display) } }

    /// The pet's whole state as the server last sent it, as a readable JSON file named for today.
    private var export: DataExport? {
        guard let view = model.view else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(view) else { return nil }
        return DataExport(data: data, name: "pulseling-\(AppModel.dayString(.now)).json")
    }
}

/// What ShareLink hands over: a real .json file (so Files, Mail and AirDrop keep the name), written when it's shared.
private struct DataExport: Transferable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { export in
            let url = URL.temporaryDirectory.appending(path: export.name)
            try export.data.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

/// Deleting everything has to be held: the ring fills over 1.5 s while the phone taps harder and harder and the pet
/// waves goodbye; let go early and it drains back. Only a full hold opens the confirmation.
private struct HoldToDelete: View {
    let look: PetFigure.Look?
    let busy: Bool
    let done: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var tick = 0
    @State private var ticker: Task<Void, Never>?
    @State private var waves = 0
    @State private var fired = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let hold = 1.5
    private static let steps = 10

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    if busy {
                        ProgressView().controlSize(.small)
                    } else {
                        PixelIcon(name: "Explosion", size: 28).scaleEffect(holding ? 0.82 : 1)
                    }
                }
                .frame(width: 30, height: 30)
                Text("删除全部数据").font(PixelFont.font(16)).foregroundStyle(Paper.fire)
                Spacer(minLength: 0)
                if let look {
                    PetFigure(look: look, size: 36, action: holding ? .bored : .idle)
                        .phaseAnimator([0.0, -14, 12, -10, 8, 0], trigger: waves) { content, angle in
                            content.rotationEffect(.degrees(angle), anchor: .bottom)
                        } animation: { _ in .spring(duration: 0.2, bounce: 0.3) }
                }
            }
            // The hold fills the blocks over 1.5 s; let go early and they drain back.
            PixelBar(value: Double(progress), color: Paper.fire, segments: 15, height: 8)
                .accessibilityHidden(true)
        }
        .opacity(busy ? 0.5 : 1)
        .animation(Motion.fast, value: holding)
        .animation(Motion.fast, value: busy)
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: Self.hold, maximumDistance: 40) {
            finish()
        } onPressingChanged: { pressing in
            if pressing { begin() } else { release() }
        }
        .sensoryFeedback(trigger: tick) { _, n in
            n > 0 ? .impact(weight: .light, intensity: 0.25 + Double(n) * 0.07) : nil
        }
        .sensoryFeedback(.warning, trigger: fired)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("删除全部数据"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !busy { done() } }
    }

    private func begin() {
        guard !busy else { return }
        holding = true
        withAnimation(.linear(duration: Self.hold)) { progress = 1 }
        if !reduceMotion { waves += 1 }
        ticker?.cancel()
        ticker = Task {
            for n in 1..<Self.steps {
                try? await Task.sleep(for: .seconds(Self.hold / Double(Self.steps)))
                guard !Task.isCancelled, holding else { return }
                tick = n
            }
        }
    }

    private func finish() {
        guard !busy else { return }
        fired += 1
        if !reduceMotion { waves += 1 }
        done()
    }

    private func release() {
        holding = false
        ticker?.cancel()
        ticker = nil
        tick = 0
        withAnimation(.spring(duration: 0.35, bounce: 0)) { progress = 0 }
    }
}

/// The last row: the pet and which version this is. Tap the pet seven times quickly and it spins for joy.
private struct AboutRow: View {
    let look: PetFigure.Look
    @State private var taps: [Date] = []
    @State private var poke = 0
    @State private var spins = 0
    @State private var spin: Double = 0
    @State private var squish = false
    @State private var happy = false
    @State private var devTick = 0
    @AppStorage("devMode") private var devMode = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    var body: some View {
        HStack(spacing: 12) {
            PetFigure(look: look, size: 44, action: happy ? .happy : .idle)
                .scaleEffect(squish ? 0.88 : 1, anchor: .bottom)
                .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0))
                .overlay {
                    Particles(style: .sparkles([.yellow, .white]), trigger: spins)
                        .frame(width: 80, height: 80)
                        .allowsHitTesting(false)
                }
                .contentShape(.rect)
                .onTapGesture { tap() }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Pulseling").font(PixelFont.font(16)).foregroundStyle(Paper.ink)
                Text(verbatim: version).font(PixelFont.font(12)).monospacedDigit().foregroundStyle(Paper.soft)
            }
            .contentShape(.rect)
            .onLongPressGesture(minimumDuration: 1.2) { devMode.toggle(); devTick += 1 }
            Spacer(minLength: 0)
        }
        .sensoryFeedback(trigger: poke) { _, n in
            n > 0 ? .impact(flexibility: .soft, intensity: min(1, 0.3 + Double(n) * 0.1)) : nil
        }
        .sensoryFeedback(.success, trigger: spins)
        .sensoryFeedback(.impact(weight: .medium), trigger: devTick)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Pulseling \(version)"))
    }

    private func tap() {
        let now = Date.now
        taps = taps.filter { now.timeIntervalSince($0) < 3 } + [now]
        poke = taps.count
        withAnimation(Motion.press) { squish = true }
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(Motion.pop) { squish = false }
        }
        guard taps.count >= 7 else { return }
        taps = []
        poke = 0
        spins += 1
        withAnimation(Motion.pop) { happy = true }
        if !reduceMotion { withAnimation(.spring(duration: 1.1, bounce: 0.25)) { spin += 720 } }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation(Motion.fast) { happy = false }
        }
    }
}

/// The home-screen icon: the water, fire or grass pet on its hill (iOS/Assets.xcassets), as little tiles drawn the
/// same way; the one in use has a ring.
private struct IconPicker: View {
    @State private var current = UIApplication.shared.alternateIconName

    private static let options: [(icon: String?, starter: String, top: Color, bottom: Color)] = [
        (nil, "water", Color(red: 0.47, green: 0.75, blue: 1), Color(red: 0.77, green: 0.91, blue: 1)),
        ("AppIcon-fire", "fire", Color(red: 1, green: 0.63, blue: 0.43), Color(red: 1, green: 0.86, blue: 0.67)),
        ("AppIcon-grass", "grass", Color(red: 0.51, green: 0.82, blue: 0.59), Color(red: 0.84, green: 0.96, blue: 0.78)),
    ]

    var body: some View {
        HStack(spacing: 18) {
            ForEach(Self.options, id: \.starter) { o in
                let on = current == o.icon
                Button {
                    guard !on else { return }
                    withAnimation(Motion.pop) { current = o.icon }
                    UIApplication.shared.setAlternateIconName(o.icon) { error in
                        if error != nil { Task { @MainActor in withAnimation(Motion.pop) { current = UIApplication.shared.alternateIconName } } }
                    }
                } label: {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [o.top, o.bottom], startPoint: .top, endPoint: .bottom))
                        .frame(width: 64, height: 64)
                        .overlay(alignment: .bottom) { PetFigure(look: .pet(starter: o.starter, stage: "baby", variant: nil, shiny: false), size: 120, action: .happy).offset(y: 12) }
                        .clipShape(.rect(cornerRadius: 16, style: .continuous))
                        .padding(4)
                        .overlay { NotchRect(notch: 6).stroke(on ? ItemLook.gold : .clear, lineWidth: 3) }
                        .scaleEffect(on ? 1 : 0.92)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(o.starter))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: current)
    }
}
