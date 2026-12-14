import HealthKit
import PulselingKit
import SwiftUI
import UserNotifications
import WatchKit

/// Walking drops on the wrist (docs/design/53): every thousand steps it picks something up on the way. A bag in the
/// world's corner holds what's waiting, with the count; a tap takes it all and the finds pop out one by one. With the
/// app closed, a step observer taps the wrist once when three or more are waiting.

/// One thing picked up: an item for the pocket, or beans (`item` "bean").
struct WalkFind: Identifiable, Hashable {
    let id: Int
    let item: String
    let n: Int

    /// The world sprite it shows as.
    var sprite: String { item == "bean" ? "world-i-moneybag" : "world-i-\(item)" }
}

/// What the background check needs to know without the server: how many were taken today, as last seen.
@MainActor
enum WalkDrops {
    private static let takenKey = "walk.taken", dateKey = "walk.date", notifiedKey = "walk.notified", everyKey = "walk.every", maxKey = "walk.max"
    /// Ask again only once this many more are waiting than last time.
    static let nudgeAt = 3

    static func remember(_ view: PetView) {
        guard let f = view.world?.forage else { return }
        let d = UserDefaults.standard
        d.set(view.today, forKey: dateKey)
        d.set(f.finds.count, forKey: takenKey)
        d.set(f.every, forKey: everyKey)
        d.set(f.max, forKey: maxKey)
    }

    /// Waiting with today's steps, as far as the watch knows (nil: no server has said it does drops yet).
    static func waiting(steps: Double, today: String) -> Int? {
        let d = UserDefaults.standard
        let every = d.integer(forKey: everyKey), most = d.integer(forKey: maxKey)
        guard every > 0 else { return nil }
        let taken = d.string(forKey: dateKey) == today ? d.integer(forKey: takenKey) : 0
        return max(0, min(most, Int(steps) / every) - taken)
    }

    /// Called when Health has new steps (in the background too): one quiet notification once three are waiting, and
    /// again only when three more are.
    static func check(steps: Double) async {
        let today = Self.today()
        guard let n = waiting(steps: steps, today: today), n >= nudgeAt else { return }
        let d = UserDefaults.standard
        let key = notifiedKey + "." + today
        guard n >= d.integer(forKey: key) + nudgeAt else { return }
        d.set(n, forKey: key)
        guard WKApplication.shared().applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "捡到 \(n) 样东西")
        content.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "walk-drops", content: content, trigger: nil))
    }

    static func today() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: .now)
    }
}

/// Wakes the app about once an hour when steps are added, to see whether enough is waiting to say so.
@MainActor
final class StepWatcher {
    static let shared = StepWatcher()
    private let store = HKHealthStore()
    private let reader = HealthReader()
    private var observing = false

    func startObserving() {
        guard HKHealthStore.isHealthDataAvailable(), !observing else { return }
        observing = true
        let steps = HKQuantityType(.stepCount)
        let query = HKObserverQuery(sampleType: steps, predicate: nil) { _, completion, error in
            completion()
            guard error == nil else { return }
            Task { @MainActor in
                if let n = try? await StepWatcher.shared.reader.stepsToday() { await WalkDrops.check(steps: n) }
            }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: steps, frequency: .hourly) { _, _ in }
    }
}

/// The bag in the world's corner: what's waiting, with the count; it bobs a little, and taps the wrist when one more
/// lands while you look.
struct WalkBag: View {
    let count: Int
    let busy: Bool
    let take: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: take) {
            ZStack(alignment: .bottomTrailing) {
                Sprite(name: "world-i-bag", size: 26)
                    .phaseAnimator(reduceMotion || busy ? [0.0] : [0.0, -3.0]) { v, y in v.offset(y: y) } animation: { _ in .easeInOut(duration: 0.7) }
                Text(verbatim: "\(count)")
                    .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: Double(count)))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(.orange))
                    .offset(x: 4, y: 2)
            }
            .frame(width: 40, height: 40)
            .opacity(busy ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .animation(.smooth(duration: 0.3), value: count)
        .sensoryFeedback(trigger: count) { old, new in new > old ? .impact(weight: .medium) : nil }
        .accessibilityLabel(Text("捡到的东西"))
        .accessibilityValue(Text(verbatim: "\(count)"))
    }
}

/// What came out of the bag: the finds pop in one after another (a tap on the wrist each), beans with their number;
/// a tap or two seconds after the last one puts it away.
struct WalkReveal: View {
    let finds: [WalkFind]
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 6), count: min(4, max(1, finds.count))), spacing: 6) {
                ForEach(Array(finds.enumerated()), id: \.element.id) { i, f in
                    VStack(spacing: 0) {
                        Sprite(name: f.sprite, size: 28)
                        if f.n > 1 {
                            Text(verbatim: "+\(f.n)")
                                .font(.system(size: 11, weight: .heavy, design: .rounded).monospacedDigit())
                                .foregroundStyle(.yellow)
                        }
                    }
                    .frame(width: 40, height: 44)
                    .scaleEffect(i < shown ? 1 : 0.3)
                    .opacity(i < shown ? 1 : 0)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: done)
        .sensoryFeedback(trigger: shown) { _, new in new == finds.count ? .success : .impact(weight: .light) }
        .task {
            if reduceMotion {
                shown = finds.count
            } else {
                for i in 1...max(1, finds.count) {
                    try? await Task.sleep(for: .milliseconds(i == 1 ? 120 : 220))
                    withAnimation(.spring(duration: 0.35, bounce: 0.45)) { shown = i }
                }
            }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { done() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("捡到 \(finds.count) 样东西"))
        .accessibilityAddTraits(.isModal)
    }
}

/// A world sprite, crisp.
private struct Sprite: View {
    let name: String
    let size: CGFloat

    var body: some View {
        if let img = WorldArt.sheet(name) {
            Image(decorative: img, scale: 1).interpolation(.none).resizable().scaledToFit().frame(width: size, height: size)
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }
}
