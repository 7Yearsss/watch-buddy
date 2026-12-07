import SwiftUI

// MARK: Name tags

/// The first time a number or a button shows up, a small paper tag under it names it in a word; a tap, or a few
/// seconds, and it goes, for good (docs/design/07 §0.2.1: every number gets its name).
private struct NameTag: ViewModifier {
    let text: LocalizedStringKey
    @AppStorage private var seen: Bool
    @State private var shown = false

    init(_ text: LocalizedStringKey, id: String) {
        self.text = text
        _seen = AppStorage(wrappedValue: false, "tag.\(id)")
    }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if shown {
                    Text(text)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Paper.ink)
                        .padding(.horizontal, 8).frame(height: 24)
                        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 2)
                        .fixedSize()
                        .alignmentGuide(.bottom) { $0[.top] - 6 }
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .top)))
                        .onTapGesture { hide() }
                        .accessibilityHidden(true)
                }
            }
            .task {
                guard !seen else { return }
                try? await Task.sleep(for: .milliseconds(600))
                withAnimation(Motion.pop) { shown = true }
                try? await Task.sleep(for: .seconds(5))
                hide()
            }
    }

    private func hide() {
        withAnimation(Motion.base) { shown = false }
        seen = true
    }
}

extension View {
    /// Names this the first time it's seen (see NameTag).
    func nameTag(_ text: LocalizedStringKey, id: String) -> some View { modifier(NameTag(text, id: id)) }
}

// MARK: Walkthrough

/// One stop of a walkthrough: which marked part to light up, and what the pet says about it.
struct GuideStep {
    let id: String
    let line: LocalizedStringKey
}

private struct GuideAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a part of the page a walkthrough can light up.
    func guideAnchor(_ id: String) -> some View {
        anchorPreference(key: GuideAnchorKey.self, value: .bounds) { [id: $0] }
    }

    /// A walkthrough over this page: one part lit at a time, the rest dimmed, the pet saying a line about it, dots
    /// for how far along; a tap goes on. The first time it runs by itself (`key`); `replay` runs it again.
    func walkthrough(_ steps: [GuideStep], key: String, look: PetFigure.Look, replay: Binding<Bool>) -> some View {
        modifier(Walkthrough(steps: steps, look: look, replay: replay, key: key))
    }
}

private struct Walkthrough: ViewModifier {
    let steps: [GuideStep]
    let look: PetFigure.Look
    @Binding var replay: Bool
    @AppStorage private var seen: Bool
    @State private var step: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(steps: [GuideStep], look: PetFigure.Look, replay: Binding<Bool>, key: String) {
        self.steps = steps
        self.look = look
        _replay = replay
        _seen = AppStorage(wrappedValue: false, "guide.\(key)")
    }

    func body(content: Content) -> some View {
        content
            .overlayPreferenceValue(GuideAnchorKey.self) { anchors in
                if let i = step, i < steps.count {
                    GeometryReader { g in
                        let hole = anchors[steps[i].id].map { g[$0].insetBy(dx: -6, dy: -6) }
                        ZStack {
                            Path { p in
                                p.addRect(CGRect(origin: .zero, size: g.size))
                                if let hole { p.addRoundedRect(in: hole, cornerSize: CGSize(width: 10, height: 10)) }
                            }
                            .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                            if let hole {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Paper.card, lineWidth: 2)
                                    .frame(width: hole.width, height: hole.height)
                                    .position(x: hole.midX, y: hole.midY)
                            }
                            card(i)
                                .frame(width: max(0, g.size.width - 40))
                                .position(x: g.size.width / 2, y: Self.place(hole, in: g.size))
                        }
                        .contentShape(.rect)
                        .onTapGesture { next() }
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Motion.base, value: step)
            .task {
                guard !seen else { return }
                try? await Task.sleep(for: .milliseconds(450))
                step = 0
            }
            .onChange(of: replay) { _, on in
                guard on else { return }
                replay = false
                step = 0
            }
            .sensoryFeedback(.selection, trigger: step)
    }

    private func card(_ i: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            PetFigure(look: look, size: 48, action: .happy)
            VStack(alignment: .leading, spacing: 8) {
                Text(steps[i].line).font(.subheadline.weight(.semibold)).foregroundStyle(Paper.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(i)
                    .transition(.opacity)
                HStack(spacing: 5) {
                    ForEach(steps.indices, id: \.self) { k in
                        Rectangle().fill(k == i ? Paper.ink : Paper.soft.opacity(0.35)).frame(width: k == i ? 12 : 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("下一个"))
    }

    /// The line sits below the lit part when there's room, above it otherwise.
    private static func place(_ hole: CGRect?, in size: CGSize) -> CGFloat {
        guard let hole else { return size.height / 2 }
        return hole.maxY + 120 < size.height ? hole.maxY + 60 : max(60, hole.minY - 60)
    }

    private func next() {
        guard let i = step else { return }
        if i + 1 < steps.count {
            step = i + 1
        } else {
            step = nil
            seen = true
        }
    }
}
