import SwiftUI
import UIKit

// The journal's look for the app's own controls and colours: inside the journal (`inJournal`) they turn to the
// kit's paper, leather and wax (Pixel Journal, private art, see JournalArt); everywhere else they stay as they were.

extension JournalArt {
    /// The kit's 2x parts: one point a file pixel, so two points a pixel of the art, like the page.
    static let button = image("button")
    static let buttonPressed = image("button-pressed")
    static let buttonOff = image("button-off")
    static let slot = image("slot")
    static let slotOn = image("slot-on")
    static let seal = image("seal")
    static let divider = image("divider")
}

/// A colour that turns to the paper's inks inside the journal.
struct Tone: ShapeStyle {
    let plain: Color
    let paper: Color

    func resolve(in environment: EnvironmentValues) -> Color {
        environment.inJournal ? paper : plain
    }

    /// The page behind everything: the paper itself shows through.
    static let bg = Tone(plain: Palette.bg, paper: .clear)
    static let card = Tone(plain: Palette.card, paper: Paper.card)
    static let chip = Tone(plain: Palette.chip, paper: Paper.well.opacity(0.35))
    static let ink = Tone(plain: Palette.ink, paper: Paper.ink)
    static let muted = Tone(plain: Palette.muted, paper: Paper.soft)
}

// MARK: Buttons

/// The kit's leather button, stretched by its middle (the rivets stay in the corners). It sinks when pressed.
struct LeatherButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .font(PixelFont.font(16))
            .foregroundStyle(enabled ? Color(red: 1, green: 0.94, blue: 0.80) : Color.white.opacity(0.75))
            .lineLimit(1)
            .padding(.horizontal, 18)
            .padding(.top, down ? 5 : 2)
            .padding(.bottom, down ? 3 : 6)
            .frame(minHeight: large ? 48 : 38)
            .frame(maxWidth: large ? .infinity : nil)
            .background {
                if let art = !enabled ? JournalArt.buttonOff : down ? JournalArt.buttonPressed : JournalArt.button {
                    Image(uiImage: art).interpolation(.none)
                        .resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 10, trailing: 8), resizingMode: .tile)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(red: 0.55, green: 0.30, blue: 0.20))
                }
            }
            .contentShape(.rect)
            .sensoryFeedback(.impact(weight: .light), trigger: down) { _, now in now }
            .onChange(of: down) { _, now in if now { JournalSound.press() } }
    }
}

/// A quieter button on the paper: the kit's paper slot, whose rim turns gold while pressed.
struct PaperButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .font(PixelFont.font(16))
            .foregroundStyle(Paper.ink)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 38)
            .background {
                if let art = down ? JournalArt.slotOn : JournalArt.slot {
                    Image(uiImage: art).interpolation(.none)
                        .resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8), resizingMode: .tile)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Paper.well.opacity(0.5))
                }
            }
            .scaleEffect(down ? 0.97 : 1)
            .animation(down ? Motion.press : Motion.pop, value: down)
            .contentShape(.rect)
            .onChange(of: down) { _, now in if now { JournalSound.paper() } }
    }
}

extension View {
    /// The plain small button outside the journal: glass on iOS 26, bordered before.
    @ViewBuilder
    func secondaryButtonSmall() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).controlSize(.regular)
        } else {
            buttonStyle(.bordered).controlSize(.regular)
        }
    }
}

private struct JournalButton: ViewModifier {
    let prominent: Bool
    let large: Bool
    @Environment(\.inJournal) private var inJournal

    func body(content: Content) -> some View {
        if inJournal {
            if prominent { content.buttonStyle(LeatherButtonStyle(large: large)) } else { content.buttonStyle(PaperButtonStyle()) }
        } else if prominent {
            if large { content.primaryButton() } else { content.primaryButtonSmall() }
        } else {
            content.secondaryButtonSmall()
        }
    }
}

extension View {
    /// The main action: glass everywhere, the leather button in the journal.
    func mainButton() -> some View { modifier(JournalButton(prominent: true, large: true)) }
    /// A smaller main action.
    func mainButtonSmall() -> some View { modifier(JournalButton(prominent: true, large: false)) }
    /// A second action beside a main one.
    func otherButtonSmall() -> some View { modifier(JournalButton(prominent: false, large: false)) }
}

// MARK: Switches

/// A switch in the journal: a pixel slide switch, named 开 or 关.
struct SealToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        SealToggle(configuration: configuration)
    }
}

private struct SealToggle: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                box
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.5)
        .sensoryFeedback(trigger: configuration.isOn) { _, on in on ? .impact(weight: .medium) : .impact(weight: .light) }
        .onChange(of: configuration.isOn) { _, on in if on { JournalSound.stamp() } else { JournalSound.lift() } }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    /// A pixel slide switch: green with the knob at the right and 开 when on, pale with the knob at the left and 关 when off.
    private var box: some View {
        let on = configuration.isOn
        return ZStack(alignment: on ? .trailing : .leading) {
            Color.clear
            (on ? Text("开") : Text("关"))
                .font(PixelFont.font(11))
                .foregroundStyle(on ? Color.white : Paper.soft)
                .frame(maxWidth: .infinity, alignment: on ? .leading : .trailing)
                .padding(.horizontal, 8)
                .contentTransition(.opacity)
            Color.clear
                .frame(width: 20, height: 20)
                .pixelBox(fill: Paper.card, border: Paper.ink, notch: 4)
                .padding(4)
        }
        .frame(width: 58, height: 28)
        .pixelBox(fill: on ? Paper.good : Paper.well.opacity(0.55), border: Paper.ink, notch: 4)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.28, bounce: 0.2), value: on)
    }
}

// MARK: Lists

/// A grouped list's rows on the journal's lighter paper, with ink rules between them.
private struct PaperRows: ViewModifier {
    @Environment(\.inJournal) private var inJournal

    func body(content: Content) -> some View {
        content
            .listRowBackground(inJournal ? Paper.card : nil)
            .listRowSeparatorTint(inJournal ? Paper.soft.opacity(0.3) : nil)
    }
}

extension View {
    func paperRows() -> some View { modifier(PaperRows()) }
}

/// A dotted rule, the journal's line under a heading.
struct DottedRule: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: 1))
                p.addLine(to: CGPoint(x: geo.size.width, y: 1))
            }
            .stroke(Paper.soft.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [2, 2]))
        }
        .frame(height: 2)
        .accessibilityHidden(true)
    }
}

/// One line of figures: its name, then its value. In the journal it's a ledger line, the name and the value joined
/// by a dotted leader; elsewhere the system's labelled row.
struct LedgerRow: View {
    let label: String
    let icon: String
    let value: String
    @Environment(\.inJournal) private var inJournal

    var body: some View {
        if inJournal {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Label(label, systemImage: icon).foregroundStyle(Paper.soft)
                DottedRule().alignmentGuide(.lastTextBaseline) { $0[.bottom] + 3 }
                Text(value).monospacedDigit().foregroundStyle(Paper.ink).fontWeight(.semibold)
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent {
                Text(value).monospacedDigit()
            } label: {
                Label(label, systemImage: icon)
            }
            .font(.subheadline)
        }
    }
}

/// Asking for a name on the paper, in place of the system's alert: a field in a well, and the two buttons.
struct PaperNameSheet: View {
    @Binding var name: String
    let placeholder: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            Text("名字").font(PixelFont.font(20)).foregroundStyle(Paper.ink)
            TextField("", text: $name, prompt: Text(placeholder))
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(done)
                .foregroundStyle(Paper.ink)
                .padding(.horizontal, 14).frame(height: 44)
                .background(Paper.well.opacity(0.35), in: .rect(cornerRadius: 10, style: .continuous))
                .onChange(of: name) { _, new in if new.count > 20 { name = String(new.prefix(20)) } }
            HStack(spacing: 12) {
                Button("取消") { dismiss() }.otherButtonSmall()
                Button("好", action: done).mainButtonSmall()
            }
        }
        .padding(24)
        .presentationDetents([.height(220)])
        .presentationBackground(Paper.card)
        .environment(\.colorScheme, .light)
        .environment(\.inJournal, true)
        .task { focused = true }
    }

    private func done() {
        save(name.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
    }
}
