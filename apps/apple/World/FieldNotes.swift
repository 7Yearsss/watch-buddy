import SwiftUI

enum FieldTab: CaseIterable {
    case home, growth, practice, rivals, pond

    var item: String {
        switch self {
        case .home: "world-i-blanket"
        case .growth: "world-i-book"
        case .practice: "world-i-scroll"
        case .rivals: "world-i-star"
        case .pond: "world-boat"
        }
    }

    var label: String {
        switch self {
        case .home: String(localized: "陪伴")
        case .growth: String(localized: "成长")
        case .practice: String(localized: "练招")
        case .rivals: String(localized: "擂台")
        case .pond: String(localized: "池塘")
        }
    }
}

enum FieldInk {
    #if os(iOS)
    static let text = Paper.ink
    static let quiet = Paper.soft
    static let red = Color(red: 0.58, green: 0.19, blue: 0.10)
    static let leaf = Color(red: 0.18, green: 0.34, blue: 0.18)
    #else
    static let text = Color.white
    static let quiet = Color(white: 0.8)
    static let red = Color.orange
    static let leaf = Color.mint
    #endif

    @MainActor static func type(_ size: CGFloat) -> Font {
        #if os(iOS)
        PixelFont.font(size)
        #else
        .system(size: size, weight: .semibold, design: .rounded)
        #endif
    }
}

// Pixel corners also work on the watch, where the private book textures are unavailable.
struct FieldCut: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        let u = min(3, min(r.width, r.height) / 5)
        let x = r.minX, y = r.minY, w = r.width, h = r.height
        let corners: [(CGFloat, CGFloat)] = [
            (2*u, 0), (w-2*u, 0), (w-2*u,u), (w-u,u), (w-u,2*u), (w,2*u),
            (w,h-2*u), (w-u,h-2*u), (w-u,h-u), (w-2*u,h-u), (w-2*u,h),
            (2*u,h), (2*u,h-u), (u,h-u), (u,h-2*u), (0,h-2*u),
            (0,2*u), (u,2*u), (u,u), (2*u,u)
        ]
        path.addLines(corners.map { CGPoint(x: x + $0.0, y: y + $0.1) })
        path.closeSubpath()
        return path
    }
}

struct BookSlot: ButtonStyle {
    var marked = false
    var leather = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        return configuration.label
            .font(FieldInk.type(16))
            .foregroundStyle(leather ? Color(red: 1, green: 0.93, blue: 0.78) : FieldInk.text)
            .padding(.horizontal, 5)
            #if os(watchOS)
            .frame(minHeight: 38)
            #else
            .frame(minHeight: 44)
            #endif
            .background { plate(down) }
            .opacity(enabled ? 1 : 0.55)
            .offset(y: down && !reduced ? 2 : 0)
            .animation(reduced ? nil : .easeOut(duration: down ? 0.07 : 0.15), value: down)
            .contentShape(Rectangle())
            #if os(iOS)
            .onChange(of: down) { _, value in if value { JournalSound.press() } }
            #endif
    }

    @ViewBuilder private func plate(_ down: Bool) -> some View {
        #if os(iOS)
        let art = leather ? (down ? JournalArt.buttonPressed : JournalArt.button) : (down || marked ? JournalArt.slotOn : JournalArt.slot)
        if let art {
            Image(uiImage: art).interpolation(.none)
                .resizable(capInsets: EdgeInsets(top: 8, leading: 8, bottom: 10, trailing: 8), resizingMode: .tile)
        } else {
            fallback(down)
        }
        #else
        fallback(down)
        #endif
    }

    private func fallback(_ down: Bool) -> some View {
        #if os(iOS)
        let fill = leather ? Color(red: 0.49, green: 0.23, blue: 0.12) : marked ? Paper.sheet : Paper.card
        let edge = marked ? FieldInk.red : Paper.well
        #else
        let fill = leather ? Color(red: 0.48, green: 0.22, blue: 0.13) : Color(white: 0.14)
        let edge = marked ? Color(red: 0.91, green: 0.67, blue: 0.29) : Color(white: 0.30)
        #endif
        return FieldCut().fill(edge)
            .overlay { FieldCut().fill(fill).padding(2).padding(.bottom, down ? 0 : 2) }
            .overlay { if down { FieldCut().fill(Color.black.opacity(0.14)) } }
    }
}

struct FieldRule: View {
    var body: some View {
        #if os(iOS)
        if let rule = JournalArt.divider {
            Image(uiImage: rule).interpolation(.none).resizable(resizingMode: .tile).frame(height: rule.size.height)
        } else {
            Rectangle().fill(Paper.soft.opacity(0.45)).frame(height: 1)
        }
        #else
        Divider()
        #endif
    }
}

#if os(iOS)
struct FieldPaper: View {
    var body: some View {
        if JournalArt.page != nil {
            PaperPage()
        } else {
            Color(red: 0.97, green: 0.95, blue: 0.91)
                .overlay(alignment: .leading) {
                    HStack(spacing: 3) {
                        Rectangle().fill(Paper.ink).frame(width: 5)
                        Rectangle().fill(Paper.soft.opacity(0.4)).frame(width: 2)
                    }
                }
                .overlay(alignment: .trailing) { Paper.well.frame(width: 3) }
        }
    }
}

struct FieldIndex: View {
    @Binding var tab: FieldTab
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var marker

    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            ForEach(FieldTab.allCases, id: \.self) { entry in
                Button {
                    guard entry != tab else { return }
                    JournalSound.page()
                    withAnimation(reduced ? nil : .spring(duration: 0.28, bounce: 0.12)) { tab = entry }
                } label: {
                    VStack(spacing: 3) {
                        PondArt(name: entry.item).frame(width: 31, height: 31)
                            .offset(y: !reduced && entry == tab ? -3 : 0)
                        Text(entry.label).font(FieldInk.type(14))
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .foregroundStyle(entry == tab ? FieldInk.red : Paper.ink)
                    .background(alignment: .bottom) {
                        if entry == tab {
                            Rectangle().fill(FieldInk.red).frame(height: 3)
                                .matchedGeometryEffect(id: "bookmark", in: marker)
                        }
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityIdentifier("journal." + String(describing: entry))
                .accessibilityAddTraits(entry == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 4)
    }
}
#endif

struct PetPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.979 : 1)
            .brightness(configuration.isPressed ? -0.07 : 0)
            .animation(reduced ? nil : .spring(duration: 0.21, bounce: 0.16), value: configuration.isPressed)
    }
}

struct HabitItem: View {
    let key: String
    var size: CGFloat = 25
    var body: some View {
        PondArt(name: key == "play" ? "world-i-star" : key == "nest" ? "world-i-blanket" : "world-i-flute")
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}
