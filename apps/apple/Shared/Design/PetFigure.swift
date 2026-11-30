import Foundation
import ImageIO
import PulselingKit
import SwiftUI

/// The pet and the wild monsters in the prototype's own pixel art (apps/web/src/sprites.ts), exported as sprite
/// sheets into Shared/Sprites: one PNG per look and action, 48×48 frames side by side. Played frame by frame like the
/// watch's pixel screen (docs/design/07 §0.2); a still frame when Reduce Motion is on.
struct PetFigure: View {
    enum Look: Equatable {
        case egg(String)
        case pet(starter: String, stage: String, variant: String?, shiny: Bool)
        case wild(id: String, caught: Bool)
    }

    enum Action: String { case idle, happy, sleep }

    let look: Look
    var size: CGFloat = 120
    var action: Action = .idle
    /// A form not reached yet: drawn as its shadow.
    var dim = false

    var body: some View {
        SpriteAnimation(sheet: sheet, frames: frames, fps: action == .sleep ? 1.5 : 4, size: size)
            .modifier(Silhouette(on: dim || look == .wild(id: wildID, caught: false)))
            .overlay(alignment: .topTrailing) {
                if case .pet(_, _, _, true) = look {
                    Image(systemName: "sparkles").font(.system(size: size * 0.16)).foregroundStyle(.yellow)
                }
            }
            .accessibilityHidden(true)
    }

    private var wildID: String {
        if case .wild(let id, _) = look { return id }
        return ""
    }

    private var sheet: String {
        switch look {
        case .egg(let type): "egg-\(type)"
        case .pet(let starter, let stage, let variant, _):
            stage == "adult" ? "pet-\(starter)-adult-\(variant ?? "pure")-\(action.rawValue)" : "pet-\(starter)-\(stage)-\(action.rawValue)"
        case .wild(let id, _): "wild-\(id)"
        }
    }

    private var frames: Int {
        if case .pet = look, action == .sleep { return 2 }
        return 4
    }
}

extension PetFigure.Look {
    init(_ d: PetDisplay) {
        self = .pet(starter: d.starter.rawValue, stage: d.stage.rawValue, variant: d.adultVariant, shiny: d.shiny)
    }
}

/// Seen-but-not-caught: a flat shadow of the monster.
private struct Silhouette: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.colorMultiply(.black).opacity(0.28)
        } else {
            content
        }
    }
}

/// Steps through a horizontal sprite sheet at a fixed rate, crisp pixels (no smoothing).
struct SpriteAnimation: View {
    let sheet: String
    let frames: Int
    var fps: Double = 4
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1 / fps)) { context in
            let frame = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate * fps) % max(1, frames)
            if let image = SpriteSheets.frame(sheet, index: frame, of: frames) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: size, height: size)
            } else {
                Color.clear.frame(width: size, height: size)
            }
        }
    }
}

/// Loads each sheet once and cuts frames out of it.
@MainActor
enum SpriteSheets {
    private static var sheets: [String: CGImage] = [:]
    private static var frames: [String: CGImage] = [:]

    static func frame(_ name: String, index: Int, of count: Int) -> CGImage? {
        let key = "\(name)#\(index)"
        if let cached = frames[key] { return cached }
        guard let sheet = load(name) else { return nil }
        let w = sheet.width / max(1, count)
        let cut = sheet.cropping(to: CGRect(x: w * index, y: 0, width: w, height: sheet.height))
        frames[key] = cut
        return cut
    }

    private static func load(_ name: String) -> CGImage? {
        if let cached = sheets[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        sheets[name] = image
        return image
    }
}

/// The pet as something you can touch: a soft shadow under its feet, and a tap makes it happy for two seconds.
struct LivePet: View {
    let look: PetFigure.Look
    var size: CGFloat = 150
    @State private var happy = false

    var body: some View {
        PetFigure(look: look, size: size, action: happy ? .happy : .idle)
            .background(alignment: .bottom) {
                Ellipse()
                    .fill(.black.opacity(0.14))
                    .frame(width: size * 0.5, height: size * 0.07)
                    .blur(radius: 2)
                    .offset(y: -size * 0.06)
            }
            .contentShape(.rect)
            .onTapGesture {
                happy = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    happy = false
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: happy) { _, new in new }
            .accessibilityElement()
            .accessibilityLabel(Text("摸摸它"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { happy = true }
    }
}
