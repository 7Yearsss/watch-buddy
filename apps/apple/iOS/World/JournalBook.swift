import PulselingKit
import SwiftUI
import UIKit

/// The journal as a book (docs/design/16, "外壳定稿"). Its art is Pixel Journal by Antahonist (free demo and sampler);
/// the licence forbids redistributing the files, so they live in the private watch-buddy-art repo and come into the app
/// as the folder JournalArt (apps/apple/Art/JournalArt, see project.yml). Without them the journal still works, as
/// plain pages that fade in.
@MainActor
enum JournalArt {
    private nonisolated static let folder = Bundle.main.url(forResource: "JournalArt", withExtension: nil)

    /// One of the art's PNGs, with `points` points for each of its pixels.
    static func image(_ name: String, points: CGFloat = 1) -> UIImage? {
        guard let url = folder?.appendingPathComponent(name + ".png"), let cg = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        return UIImage(cgImage: cg, scale: 1 / points, orientation: .up)
    }

    /// The right-hand page of the open book: leather above, right and below, the spine on the left. Two points a pixel.
    static let page = image("page", points: 2)
    /// The page's frame at two points a pixel (the art's frame is 9, 6, 11 and 10 pixels).
    static let pageInsets = EdgeInsets(top: 18, leading: 12, bottom: 22, trailing: 20)
    static let leather = image("leather", points: 2)
    static let closed = image("closed")
    static let tabOn = image("tab-on")
    static let tabOff = image("tab-off")
    /// A paper panel for cards on the page (the kit's 2x part: one point a file pixel, frame 6).
    static let panel = image("panel")
    static let opening = Strip.load("open")
    static let closing = Strip.load("close")

    /// Everything the opening and closing need.
    static var ready: Bool { page != nil && leather != nil && closed != nil && opening != nil && closing != nil }

    /// An animation from the kit: its frames, how long each stays, and where the book is in a frame (pixels).
    struct Strip {
        let frames: [UIImage]
        let seconds: [Double]
        let size: CGSize
        let book: CGRect
        let spine: CGFloat

        var duration: Double { seconds.reduce(0, +) }

        static func load(_ name: String) -> Strip? {
            struct Spec: Decodable {
                struct Frame: Decodable { let x: Int; let y: Int; let ms: Int }
                let frameWidth: Int
                let frameHeight: Int
                let bookRect: [Int]
                let spineX: Int
                let frames: [Frame]
            }
            guard let folder,
                  let data = try? Data(contentsOf: folder.appendingPathComponent(name + ".json")),
                  let spec = try? JSONDecoder().decode(Spec.self, from: data), spec.bookRect.count == 4,
                  let sheet = UIImage(contentsOfFile: folder.appendingPathComponent(name + ".png").path)?.cgImage
            else { return nil }
            let frames = spec.frames.compactMap { f in
                sheet.cropping(to: CGRect(x: f.x, y: f.y, width: spec.frameWidth, height: spec.frameHeight)).map { UIImage(cgImage: $0) }
            }
            guard !frames.isEmpty, frames.count == spec.frames.count else { return nil }
            let r = spec.bookRect.map(CGFloat.init)
            return Strip(frames: frames, seconds: spec.frames.map { Double($0.ms) / 1000 },
                         size: CGSize(width: spec.frameWidth, height: spec.frameHeight),
                         book: CGRect(x: r[0], y: r[1], width: r[2], height: r[3]), spine: CGFloat(spec.spineX))
        }
    }
}

/// Closes the journal from inside one of its pages.
struct JournalCloser: @unchecked Sendable {
    let close: () -> Void
}

extension EnvironmentValues {
    @Entry var closeJournal: JournalCloser? = nil
}

/// The page's paper, with its leather edge and the spine on the left, stretched to any size (nine-slice, so the corners
/// and edges keep their pixels). Plain background when the art is missing.
struct PaperPage: View {
    var body: some View {
        if let page = JournalArt.page {
            Image(uiImage: page).interpolation(.none).resizable(capInsets: JournalArt.pageInsets, resizingMode: .tile)
                .overlay {
                    Paper.sheet.opacity(0.7)
                        .padding(JournalArt.pageInsets)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        } else {
            Palette.bg
        }
    }
}

/// The back cover: leather, tiled.
struct JournalLeather: View {
    var body: some View {
        if let leather = JournalArt.leather {
            Image(uiImage: leather).interpolation(.none).resizable(resizingMode: .tile)
        } else {
            Palette.ink
        }
    }
}

/// The open journal: one page on its paper, the leather behind, and a gold bookmark for each page down the right edge.
/// A bookmark turns to its page; so does dragging the page's edge. The page curl is the system's (follows the finger,
/// and lets go back if released early); with reduce motion the pages cross-fade.
struct JournalBook: View {
    @Bindable var model: AppModel
    let view: PetView
    let check: CheckModel
    @Binding var page: JournalPage
    /// The pages that are open (docs/design/54: a new player's book fills up over the first week), in book order.
    var pages: [JournalPage] = JournalPage.allCases
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Pages are hosted by UIKit (the page curl), which doesn't pass SwiftUI's environment on: what they read goes by hand.
    @Environment(\.festiveTopper) private var festive

    /// Turns made with a finger (or the corner) so far; the folded corner that says "this turns" goes once it's been learned.
    @AppStorage("journal.handTurns") private var handTurns = 0
    private static let handTurnsToLearn = 3
    private var nextPage: JournalPage? {
        guard let i = pages.firstIndex(of: page), pages.indices.contains(i + 1) else { return nil }
        return pages[i + 1]
    }

    /// How much of the chosen bookmark shows past the page (the rest is tucked under the page's edge).
    static let tabReach: CGFloat = 32
    /// How far a bookmark tucks under the page.
    private static let tabTuck: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            let pageWidth = geo.size.width - Self.tabReach
            ZStack(alignment: .topLeading) {
                JournalLeather()
                tabs(front: false, x: pageWidth)
                PageCurl(pages: pages, current: $page, instant: reduceMotion, onHandTurn: { handTurns += 1 }, onPastStart: close) { p in
                    sheet(p)
                }
                .frame(width: pageWidth, height: geo.size.height)
                if let next = nextPage, handTurns < Self.handTurnsToLearn {
                    DogEar(reduceMotion: reduceMotion) {
                        handTurns += 1
                        page = next
                    }
                    // The paper's inner corner: the page's frame is 20 points at the right and 22 at the bottom.
                    .offset(x: pageWidth - JournalArt.pageInsets.trailing - DogEar.size, y: geo.size.height - JournalArt.pageInsets.bottom - DogEar.size - 4)
                }
                tabs(front: true, x: pageWidth)
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.selection, trigger: page)
        .onChange(of: page) { JournalSound.page(); Unlocks.visit(page) }
        .onAppear { Unlocks.visit(page) }
    }

    /// One page: the paper, and the page's screen inside its frame.
    private func sheet(_ p: JournalPage) -> some View {
        JournalPageView(model: model, view: view, check: check, page: p, close: close)
            .clipped()
            .padding(JournalArt.page == nil ? EdgeInsets() : JournalArt.pageInsets)
            .background { PaperPage().ignoresSafeArea() }
            // The way out, the same on every page: the strap hanging from the paper's top edge.
            .overlay(alignment: .topLeading) { JournalCloseButton().padding(.leading, 14) }
            .environment(\.inJournal, true)
            .toggleStyle(SealToggleStyle())
            // It's paper in dark mode too: the pages read in their light inks.
            .environment(\.colorScheme, .light)
            .environment(\.closeJournal, JournalCloser(close: close))
            .environment(\.festiveTopper, festive)
    }

    /// The bookmarks. The chosen one sits in front of the page (drawn in the front layer) and reaches further; the
    /// rest tuck behind it. The back layer holds the buttons for all of them, so VoiceOver reads one list.
    private func tabs(front: Bool, x: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(JournalPage.marked.filter(pages.contains)) { p in
                let on = p == page
                if front {
                    tab(p, on: true).opacity(on ? 1 : 0)
                } else {
                    Button { page = p } label: {
                        tab(p, on: false).opacity(on ? 0 : 1)
                    }
                    .buttonStyle(PressScale())
                    .accessibilityLabel(Text(p.title))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .offset(x: x - Self.tabTuck, y: 120)
        .allowsHitTesting(!front)
        .accessibilityHidden(front)
        .animation(reduceMotion ? nil : Motion.fast, value: page)
    }

    /// A bookmark: the kit's gold tab, upright, at the page's two points a pixel (its file is the kit's 2x part, so
    /// one point a file pixel); the chosen one is the longer tab. Its icon sits on the part that shows.
    private func tab(_ p: JournalPage, on: Bool) -> some View {
        let width: CGFloat = on ? 36 : 28
        let shows = width - Self.tabTuck
        return ZStack(alignment: .leading) {
            if let art = on ? JournalArt.tabOn : JournalArt.tabOff {
                Image(uiImage: art).interpolation(.none).resizable().frame(width: width, height: 48)
            } else {
                UnevenRoundedRectangle(cornerRadii: .init(bottomTrailing: 6, topTrailing: 6))
                    .fill(on ? Palette.accent : Palette.muted)
                    .frame(width: width, height: 48)
            }
            Group {
                // Ninja Adventure's icons (CC0, JournalIcons/), the same pixels as the world.
                if let icon = UIImage(named: "journal-tab-\(p)") {
                    Image(uiImage: icon).interpolation(.none).resizable().frame(width: 16, height: 16)
                        .opacity(on ? 1 : 0.8)
                } else {
                    Image(systemName: p.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(red: 0.36, green: 0.22, blue: 0.12))
                }
            }
            .frame(width: shows, height: 48)
            .offset(x: Self.tabTuck - 1)
        }
        // A bookmark that appeared this first week and hasn't been opened yet: a small gold dot (docs/design/54).
        .overlay(alignment: .topLeading) {
            if !on, Unlocks.isNew(p) {
                Circle().fill(ItemLook.gold).frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(Color(red: 0.36, green: 0.22, blue: 0.12).opacity(0.6), lineWidth: 1))
                    .offset(x: width - 6, y: 3)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityHidden(true)
            }
        }
        // The whole strip past the page answers a tap, even beside the shorter tabs.
        .frame(width: Self.tabReach + Self.tabTuck, height: 48, alignment: .leading)
        .contentShape(.rect)
    }
}

/// The system's page curl (UIPageViewController) over SwiftUI pages. `current` follows a finished turn, and setting it
/// turns to that page (forward or back by its place in `pages`).
struct PageCurl<Page: Hashable, Content: View>: UIViewControllerRepresentable {
    let pages: [Page]
    @Binding var current: Page
    /// Reduce motion: swap pages with a short cross-fade instead of the curl.
    let instant: Bool
    /// A turn finished by a finger on the page.
    var onHandTurn: () -> Void = {}
    /// On the first page, a turn back (a drag to the right) has no page to go to: it closes the book instead.
    var onPastStart: () -> Void = {}
    @ViewBuilder let content: (Page) -> Content

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pvc = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                       options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)])
        pvc.isDoubleSided = false
        pvc.dataSource = context.coordinator
        pvc.delegate = context.coordinator
        pvc.view.backgroundColor = .clear
        pvc.setViewControllers([context.coordinator.host(current)], direction: .forward, animated: false)
        // A tap near an edge would turn the page under a finger that meant a button: only a drag turns.
        for g in pvc.gestureRecognizers where g is UITapGestureRecognizer { g.isEnabled = false }
        let back = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pastStart(_:)))
        back.delegate = context.coordinator
        pvc.view.addGestureRecognizer(back)
        return pvc
    }

    func updateUIViewController(_ pvc: UIPageViewController, context: Context) {
        let c = context.coordinator
        c.parent = self
        for (page, host) in c.hosts { host.rootView = AnyView(content(page)) }
        guard !c.turning, let shown = c.page(of: pvc.viewControllers?.first), shown != current else { return }
        let next = c.host(current)
        if instant || pvc.view.window == nil {
            pvc.setViewControllers([next], direction: .forward, animated: false)
            UIView.transition(with: pvc.view, duration: 0.2, options: .transitionCrossDissolve, animations: nil)
            return
        }
        let forward = (pages.firstIndex(of: current) ?? 0) > (pages.firstIndex(of: shown) ?? 0)
        c.turning = true
        pvc.setViewControllers([next], direction: forward ? .forward : .reverse, animated: true) { _ in
            MainActor.assumeIsolated {
                c.turning = false
                // Another bookmark may have been tapped while this page was turning: go straight there.
                let wanted = c.parent.current
                if c.page(of: pvc.viewControllers?.first) != wanted {
                    pvc.setViewControllers([c.host(wanted)], direction: .forward, animated: false)
                }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
        var parent: PageCurl
        var hosts: [Page: UIHostingController<AnyView>] = [:]
        var turning = false

        init(_ parent: PageCurl) { self.parent = parent }

        /// Only on the first page, only a mostly sideways drag to the right.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer, parent.current == parent.pages.first, !turning else { return false }
            let v = pan.velocity(in: pan.view)
            guard v.x > 0 && v.x > abs(v.y) * 1.5 else { return false }
            // Not on something that scrolls sideways itself (a row of cards): that drag is its own.
            var hit = pan.view?.hitTest(pan.location(in: pan.view), with: nil)
            while let h = hit {
                if let sv = h as? UIScrollView, sv.contentSize.width > sv.bounds.width + 1 { return false }
                hit = h.superview
            }
            return true
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc func pastStart(_ pan: UIPanGestureRecognizer) {
            guard pan.state == .ended else { return }
            let t = pan.translation(in: pan.view), v = pan.velocity(in: pan.view)
            if t.x > 70 || v.x > 600 { parent.onPastStart() }
        }

        func host(_ page: Page) -> UIHostingController<AnyView> {
            if let h = hosts[page] { return h }
            let h = UIHostingController(rootView: AnyView(parent.content(page)))
            h.view.backgroundColor = .clear
            hosts[page] = h
            return h
        }

        func page(of vc: UIViewController?) -> Page? {
            guard let vc else { return nil }
            return hosts.first { $0.value === vc }?.key
        }

        private func neighbour(of vc: UIViewController, by step: Int) -> UIViewController? {
            guard let p = page(of: vc), let i = parent.pages.firstIndex(of: p), parent.pages.indices.contains(i + step) else { return nil }
            return host(parent.pages[i + step])
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerBefore vc: UIViewController) -> UIViewController? {
            neighbour(of: vc, by: -1)
        }

        func pageViewController(_ pvc: UIPageViewController, viewControllerAfter vc: UIViewController) -> UIViewController? {
            neighbour(of: vc, by: 1)
        }

        func pageViewController(_ pvc: UIPageViewController, willTransitionTo pending: [UIViewController]) {
            turning = true
        }

        func pageViewController(_ pvc: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            turning = false
            if completed, let p = page(of: pvc.viewControllers?.first), p != parent.current {
                parent.current = p
                parent.onHandTurn()
            }
        }
    }
}

/// Opening and closing the book over the world. One size for the whole book: the open spread is the screen's width
/// less 20 points. Opening: the little book rises from its corner to the middle; the kit's 16 frames open it while it
/// slides left half a book so the spread ends centred; then the right-hand page grows into the full page. Closing runs
/// it back with the kit's closing frames. The caller swaps in the real book once `stage` is `.open`.
struct JournalStage: View {
    enum Stage: Equatable { case shut, lifting, turning, spreading, open }

    let stage: Stage
    /// The little book in the world's corner, in global coordinates.
    let corner: CGRect
    /// 0: in the corner, 1: in the middle.
    let lift: CGFloat
    /// The frame of the strip being played and how far the book has slid (0: closed book centred, 1: spread centred).
    let strip: JournalArt.Strip?
    let frame: Int
    let slide: CGFloat
    /// 0: the right-hand page of the spread, 1: the full page.
    let spread: CGFloat
    /// The world's shade.
    let dim: CGFloat

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let scale = (size.width - 20) / 420
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.55 * dim)
                JournalLeather().opacity(stage == .spreading ? spread : stage == .open ? 1 : 0)
                switch stage {
                case .lifting:
                    if let closed = JournalArt.closed {
                        let to = CGRect(x: size.width / 2 - 105 * scale, y: size.height / 2 - 132 * scale, width: 210 * scale, height: 264 * scale)
                        let r = Self.mix(corner, to, lift)
                        Image(uiImage: closed).interpolation(.none).resizable()
                            .frame(width: r.width, height: r.height)
                            .shadow(color: .black.opacity(0.35 * lift), radius: 0, y: 8 * lift)
                            .offset(x: r.minX, y: r.minY)
                    }
                case .turning:
                    if let strip, strip.frames.indices.contains(frame) {
                        // The spread's middle (the spine) on the screen's middle, less the slide.
                        let shift = ((strip.spine + strip.book.maxX) / 2 - strip.spine) * scale * (1 - slide)
                        Image(uiImage: strip.frames[frame]).interpolation(.none).resizable()
                            .frame(width: strip.size.width * scale, height: strip.size.height * scale)
                            .offset(x: size.width / 2 - strip.spine * scale - shift,
                                    y: size.height / 2 - (strip.book.midY) * scale)
                    }
                case .spreading:
                    Spreading(t: spread, scale: scale, size: size, reach: JournalBook.tabReach)
                case .open:
                    // Stays under the real book, so its fade-in never shows the world through.
                    Spreading(t: 1, scale: scale, size: size, reach: JournalBook.tabReach)
                case .shut:
                    EmptyView()
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(stage != .shut)
        .accessibilityHidden(true)
    }

    static func mix(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: a.width + (b.width - a.width) * t, height: a.height + (b.height - a.height) * t)
    }
}

/// The right-hand page growing into the full page. The paper's frame grows from the book's pixel size to the page's
/// (drawn at the final two points a pixel and scaled), so nothing jumps at either end.
private struct Spreading: View {
    let t: CGFloat
    let scale: CGFloat
    let size: CGSize
    let reach: CGFloat

    var body: some View {
        let from = CGRect(x: size.width / 2, y: size.height / 2 - 132 * scale, width: 211 * scale, height: 264 * scale)
        let to = CGRect(x: 0, y: 0, width: size.width - reach, height: size.height)
        let r = JournalStage.mix(from, to, t)
        let k = scale + (2 - scale) * t  // points per pixel of the art
        PaperPage()
            .frame(width: r.width * 2 / k, height: r.height * 2 / k)
            .scaleEffect(k / 2, anchor: .topLeading)
            .offset(x: r.minX, y: r.minY)
    }
}

/// A folded corner at the foot of the page: it lifts a little now and then, saying "this turns". A tap on it turns the
/// page; it goes away once a few pages have been turned by hand. Drawn as paper over the leather the fold uncovers.
private struct DogEar: View {
    static let size: CGFloat = 30
    let reduceMotion: Bool
    let turn: () -> Void
    @State private var lifted = false

    var body: some View {
        Button(action: turn) {
            let s = Self.size * (lifted ? 1.18 : 1)
            ZStack(alignment: .bottomTrailing) {
                // what the fold uncovers
                Corner(inset: s).fill(Color(red: 0.34, green: 0.21, blue: 0.12))
                // the flap: the paper folded over, with its own small shadow
                Flap(inset: s).fill(Paper.card)
                    .shadow(color: .black.opacity(0.28), radius: 1.5, x: -1, y: -1)
                Flap(inset: s).stroke(Paper.soft.opacity(0.55), lineWidth: 0.8)
            }
            .frame(width: Self.size, height: Self.size, alignment: .bottomTrailing)
            .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("翻页"))
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.2))
                withAnimation(.spring(duration: 0.5, bounce: 0.35)) { lifted = true }
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(.spring(duration: 0.6, bounce: 0.2)) { lifted = false }
            }
        }
    }

    /// The cut-off corner: the right triangle at the bottom right.
    private struct Corner: Shape {
        let inset: CGFloat
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.maxX - inset, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - inset))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }

    /// The folded flap: the mirror of the cut corner across the fold line.
    private struct Flap: Shape {
        let inset: CGFloat
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.maxX - inset, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - inset))
            p.addLine(to: CGPoint(x: r.maxX - inset, y: r.maxY - inset))
            p.closeSubpath()
            return p
        }
    }
}
