import PulselingKit
import SwiftUI

/// The share image (docs/design/07, 分享图). Three looks, swiped between before sharing:
/// - poster: 9:16 like a story, the pet on its hill under the sky of the hour, one big line to show off;
/// - sticker: a square, tilted sticker on a transparent background, for a chat;
/// - week: 4:5, the last seven days' growth as bars (only for the pet, and only when there is some).
/// The app name in a corner. No health numbers. Always drawn light, so the preview and the image match.
struct ShareCard: View {
    enum Kind { case pet, boss(BattleReplay), dex(caught: Int, of: Int) }

    enum Style: Hashable, CaseIterable {
        case poster, sticker, week

        var size: CGSize {
            switch self {
            case .poster: CGSize(width: 1080, height: 1920)
            case .sticker: CGSize(width: 1080, height: 1080)
            case .week: CGSize(width: 1080, height: 1350)
            }
        }
    }

    let view: PetView
    let kind: Kind
    var style: Style = .poster

    private var hour: Int { Calendar.current.component(.hour, from: .now) }

    private var d: PetDisplay { view.display }
    private var tint: Color { Palette.type(d.types.last ?? d.starter.rawValue) }
    private var night: Bool { hour < 6 || hour >= 20 }

    var body: some View {
        Group {
            switch style {
            case .poster: poster
            case .sticker: sticker
            case .week: week
            }
        }
        .frame(width: style.size.width, height: style.size.height)
        .environment(\.colorScheme, .light)
    }

    /// The looks that make sense for this card: the week only for the pet, and only with growth to show.
    static func styles(view: PetView, kind: Kind) -> [Style] {
        var out: [Style] = [.poster, .sticker]
        if case .pet = kind, view.growth.suffix(7).contains(where: { $0.gain > 0 }) { out.append(.week) }
        return out
    }

    // MARK: Poster

    private var poster: some View {
        let sky: [Color] = night
            ? [Color(red: 0.07, green: 0.09, blue: 0.22), tint.mix(with: Color(red: 0.16, green: 0.18, blue: 0.40), by: 0.6)]
            : [Color(red: 0.55, green: 0.78, blue: 1.0), tint.mix(with: Color(red: 0.80, green: 0.91, blue: 1.0), by: 0.65)]
        let ink: Color = night ? .white : tint.mix(with: .black, by: 0.5)
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom)
            if night { PosterStars() }
            // The hill's crest sits 15% into its frame: the pet's feet go just below it.
            Hill()
                .fill(LinearGradient(colors: [tint.mix(with: .white, by: 0.55), tint.mix(with: .white, by: 0.25)], startPoint: .top, endPoint: .bottom))
                .frame(height: 760)
            VStack(spacing: 0) {
                VStack(spacing: 18) {
                    Text(verbatim: headline).font(.system(size: 92, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    if let sub = subline {
                        Text(verbatim: sub).font(.system(size: 44, weight: .bold, design: .rounded)).opacity(0.85)
                    }
                }
                .foregroundStyle(ink)
                .shadow(color: .black.opacity(night ? 0.25 : 0.08), radius: 8, y: 4)
                .padding(.horizontal, 80)
                .padding(.top, 200)
                Spacer(minLength: 0)
                PetFigure(look: .init(d), size: 680, action: .happy)
                    .topper(view.topper, size: 680)
                    .shadow(color: .black.opacity(0.16), radius: 24, y: 18)
                    .padding(.bottom, 600)
            }
            wordmark(tint.mix(with: .black, by: 0.4))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(64)
        }
    }

    // MARK: Sticker

    private var sticker: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 220, style: .continuous)
                .fill(RadialGradient(colors: [tint.mix(with: .white, by: 0.75), tint.mix(with: .white, by: 0.35)], center: .center, startRadius: 0, endRadius: 620))
                .overlay {
                    RoundedRectangle(cornerRadius: 220, style: .continuous).strokeBorder(.white, lineWidth: 36)
                }
                .shadow(color: .black.opacity(0.18), radius: 22, y: 12)
            PetFigure(look: .init(d), size: 620, action: .happy)
                .topper(view.topper, size: 620)
                .offset(y: -30)
            Text(verbatim: headline)
                .font(.system(size: 64, weight: .black, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(.white)
                .padding(.horizontal, 44)
                .padding(.vertical, 18)
                .background(tint, in: .capsule)
                .overlay { Capsule().strokeBorder(.white, lineWidth: 10) }
                .padding(.horizontal, 120)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 70)
        }
        .padding(64)
        .rotationEffect(.degrees(-3))
    }

    // MARK: Week

    private var days: [(date: String, gain: Int, worn: Bool)] {
        view.growth.suffix(7).map { (date: $0.date, gain: $0.gain, worn: $0.worn) }
    }

    private var week: some View {
        let days = self.days
        let top = max(1, days.map(\.gain).max() ?? 1)
        let best = days.indices.max { days[$0].gain < days[$1].gain }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 32) {
                PetFigure(look: .init(d), size: 300, action: .happy)
                    .topper(view.topper, size: 300)
                    .shadow(color: .black.opacity(0.16), radius: 16, y: 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).font(.system(size: 64, weight: .heavy, design: .rounded)).opacity(0.9)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(verbatim: "+\(days.reduce(0) { $0 + $1.gain })")
                        .font(.system(size: 150, weight: .black, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
                .padding(.bottom, 20)
            }
            Spacer(minLength: 40)
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                    VStack(spacing: 22) {
                        if i == best, day.gain > 0 {
                            Image(systemName: "star.fill").font(.system(size: 44)).foregroundStyle(.yellow)
                        } else if !day.worn {
                            Image(systemName: "applewatch.slash").font(.system(size: 38, weight: .bold)).opacity(0.5)
                        }
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(.white.opacity(!day.worn ? 0.2 : i == days.count - 1 ? 1 : 0.6))
                            .frame(height: max(30, 560 * CGFloat(day.gain) / CGFloat(top)))
                        Text(verbatim: Self.weekday(day.date)).font(.system(size: 42, weight: .heavy, design: .rounded)).opacity(0.85)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
        .padding(90)
        .padding(.top, 40)
        .background(LinearGradient(colors: [tint.mix(with: .white, by: 0.2), tint, tint.mix(with: .black, by: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(alignment: .topTrailing) { wordmark(.white.opacity(0.85)).padding(64) }
    }

    private static func weekday(_ date: String) -> String {
        guard let day = QualityCalendar.parse(date) else { return "" }
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let i = Calendar.current.component(.weekday, from: day) - 1
        return symbols.indices.contains(i) ? symbols[i] : ""
    }

    // MARK: Words

    private func wordmark(_ color: Color) -> some View {
        Text(verbatim: "Pulseling").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(color)
    }

    private var name: String { view.petName ?? d.stageName.localizedCapitalized }

    private var headline: String {
        switch kind {
        case .pet: name
        case .boss(let b): b.won ? String(localized: "打赢了 \(b.opponentName)！") : String(localized: "差一点！")
        case .dex(let caught, let of): "\(caught) / \(of)"
        }
    }

    private var subline: String? {
        switch kind {
        case .pet:
            [d.stageName.localizedCapitalized, d.variantName, String(localized: "第 \(view.dayNumber) 天")].compactMap { $0 }.joined(separator: " · ")
        case .boss(let b):
            // Plus: the pet's own line about this fight, when it has already written one
            UserDefaults.standard.string(forKey: "line.battle.\(b.date)") ??
            b.log.filter { $0.side.rawValue == "pet" }.max { $0.damage < $1.damage }.map { "\($0.skillName) −\(Int($0.damage.rounded()))" }
        case .dex: name
        }
    }

    /// Renders the card to an image for the share sheet. The sticker keeps its transparent corners (PNG).
    @MainActor
    static func image(view: PetView, kind: Kind, style: Style = .poster, festive: String? = nil) -> Image? {
        // The renderer has its own environment: the event's festive topper goes in by hand.
        let renderer = ImageRenderer(content: ShareCard(view: view, kind: kind, style: style).environment(\.festiveTopper, festive))
        renderer.scale = 1
        renderer.isOpaque = false
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

/// A still night sky for the poster (the app's twinkling one is animated; an image can't twinkle).
private struct PosterStars: View {
    var body: some View {
        Canvas { ctx, size in
            for i in 0..<40 {
                let x = abs((sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1))
                let y = abs((sin(Double(i) * 78.233) * 12345.678).truncatingRemainder(dividingBy: 1))
                let r = 3 + 4 * abs((sin(Double(i) * 3.7) * 999.1).truncatingRemainder(dividingBy: 1))
                let rect = CGRect(x: x * size.width, y: y * size.height * 0.5, width: r, height: r)
                ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.4 + 0.5 * x)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// A share button: opens the looks to swipe between, then shares the one in front.
struct ShareCardButton: View {
    let view: PetView
    let kind: ShareCard.Kind
    @State private var open = false
    @Environment(\.festiveTopper) private var festive

    var body: some View {
        Button { open = true } label: {
            Image(systemName: "square.and.arrow.up").font(.body.weight(.bold)).frame(width: 40, height: 40)
        }
        .accessibilityLabel(Text("分享"))
        .sheet(isPresented: $open) {
            ShareCardPicker(view: view, kind: kind, festive: festive)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

/// The looks side by side: swipe and each card tilts away like a card in the hand; the dots say where you are and
/// take a tap; the button shares the one in front (rendered as soon as it's in front, so the button is ready).
private struct ShareCardPicker: View {
    let view: PetView
    let kind: ShareCard.Kind
    let festive: String?
    @State private var style: ShareCard.Style? = .poster
    @State private var images: [ShareCard.Style: Image] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let styles = ShareCard.styles(view: view, kind: kind)
        let tilt: Double = reduceMotion ? 0 : -16
        VStack(spacing: 18) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(styles, id: \.self) { s in
                        ShareCardPreview(view: view, kind: kind, style: s, festive: festive)
                            .padding(.horizontal, 36)
                            .padding(.vertical, 8)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .rotation3DEffect(.degrees(phase.value * tilt), axis: (x: 0, y: 1, z: 0))
                                    .scaleEffect(phase.isIdentity ? 1 : 0.88)
                                    .opacity(phase.isIdentity ? 1 : 0.6)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $style)
            .frame(maxHeight: .infinity)

            HStack(spacing: 8) {
                ForEach(styles, id: \.self) { s in
                    Capsule()
                        .fill(s == style ? Palette.ink : Palette.faint)
                        .frame(width: s == style ? 22 : 8, height: 8)
                        .padding(6)
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(Motion.base) { style = s } }
                }
            }
            .animation(Motion.fast, value: style)
            .accessibilityHidden(true)

            Group {
                if let s = style, let image = images[s] {
                    ShareLink(item: image, preview: SharePreview(Text(verbatim: "Pulseling"), image: image)) {
                        Label("分享", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                } else {
                    Button {} label: {
                        Label("分享", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .disabled(true)
                }
            }
            .primaryButton()
            .padding(.horizontal, 24)
        }
        .padding(.top, 28)
        .padding(.bottom, 16)
        .background(Palette.bg)
        .sensoryFeedback(.selection, trigger: style)
        .task(id: style) {
            // The one in front first, then the others, a frame apart so the swipe stays smooth.
            let order = (style.map { [$0] } ?? []) + styles.filter { $0 != style }
            for s in order where images[s] == nil {
                images[s] = ShareCard.image(view: view, kind: kind, style: s, festive: festive)
                await Task.yield()
                if Task.isCancelled { return }
            }
        }
    }
}

/// One look, live, shrunk to fit its page; the full-bleed looks get soft corners and a shadow to sit like a card.
private struct ShareCardPreview: View {
    let view: PetView
    let kind: ShareCard.Kind
    let style: ShareCard.Style
    let festive: String?

    var body: some View {
        GeometryReader { geo in
            let size = style.size
            let k = min(geo.size.width / size.width, geo.size.height / size.height)
            card
                .scaleEffect(k)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var card: some View {
        let live = ShareCard(view: view, kind: kind, style: style).environment(\.festiveTopper, festive)
        if style == .sticker {
            live
        } else {
            live
                .clipShape(.rect(cornerRadius: 72, style: .continuous))
                .shadow(color: .black.opacity(0.22), radius: 40, y: 24)
        }
    }
}
