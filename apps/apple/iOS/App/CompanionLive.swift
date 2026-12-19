import ActivityKit
import Foundation
import PulselingKit

/// The pet in the Dynamic Island (Settings › Dynamic Island, off until switched on): today's steps towards the walking
/// wish, or the day's step target (as on Today). Started when the app is open on a day the goal isn't met yet (iOS only lets the app start one in
/// the foreground), moved along by every steps read, foreground or the hourly Health wake-up, and ended with a cheer
/// once the goal is reached, or when the day is over. Live Activities last at most 8 hours; the next opening
/// starts a fresh one.
@MainActor
enum CompanionLive {
    static let key = "island.companion"
    /// The day the goal was met: no new activity that day.
    nonisolated private static let doneKey = "island.companion.done"

    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    static func goal(_ view: PetView) -> Int {
        // the same number Today's steps ring shows: the walking wish, else your own goal, else the guideline's day
        Int(view.wish.flatMap { $0.kind == "walk" ? $0.target : nil } ?? Double(StepGoal.goal(guideline: view.fitness?.targets.stepsAt)))
    }

    /// From the app: start today's if there's none, then move it to `steps`.
    static func sync(_ view: PetView, steps: Double?, today: String) {
        guard on, ActivityAuthorizationInfo().areActivitiesEnabled, let steps else { return }
        let goal = goal(view)
        let running = Activity<CompanionAttributes>.activities
        if running.contains(where: { $0.attributes.day != today }) { Task { await endAll(except: today) } }
        if !running.contains(where: { $0.attributes.day == today }) {
            guard Int(steps) < goal, UserDefaults.standard.string(forKey: doneKey) != today else { return }
            let d = view.display
            let attributes = CompanionAttributes(petStarter: d.starter.rawValue, petStage: d.stage.rawValue, petVariant: d.adultForm ?? d.adultVariant, day: today)
            _ = try? Activity.request(attributes: attributes, content: .init(state: .init(steps: Int(steps), goal: goal), staleDate: .now.addingTimeInterval(8 * 3600)))
            return
        }
        Task { await move(steps: Int(steps), goal: goal, today: today) }
    }

    /// From anywhere (the background wake-up too): today's activity to `steps`; at the goal it cheers and leaves.
    nonisolated static func move(steps: Int, goal: Int? = nil, today: String) async {
        for a in Activity<CompanionAttributes>.activities where a.attributes.day == today {
            let state = CompanionAttributes.ContentState(steps: steps, goal: goal ?? a.content.state.goal)
            guard state != a.content.state else { continue }
            if steps >= state.goal {
                UserDefaults.standard.set(today, forKey: doneKey)
                await a.end(.init(state: state, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(20 * 60)))
            } else {
                await a.update(.init(state: state, staleDate: .now.addingTimeInterval(8 * 3600)))
            }
        }
    }

    /// The switch turned off: gone at once.
    static func stop() {
        Task { await endAll(except: nil) }
    }

    /// Ends every companion activity but today's (all of them with nil). Looks them up itself, so nothing
    /// non-Sendable crosses into a task.
    nonisolated static func endAll(except today: String?) async {
        for a in Activity<CompanionAttributes>.activities where a.attributes.day != today {
            await a.end(nil, dismissalPolicy: .immediate)
        }
    }
}
