import Foundation

/// The journal's own sounds: Kenney's RPG Audio (CC0) book and leather clips, trimmed short (iOS/World/Sound,
/// world-book-*). A page turning, the book opening and shutting, the strap tugged, a leather button, the seal stamped.
/// Same switch and silent-mode rules as the world.
@MainActor
enum JournalSound {
    private static let sound = WorldSound()

    static func page() { sound.play("book-flip-\(Int.random(in: 0...2))", volume: 0.3) }
    static func open() { sound.play("book-open", volume: 0.35) }
    static func close() { sound.play("book-close", volume: 0.35) }
    static func strap() { sound.play("book-strap", volume: 0.3) }
    static func press() { sound.play("book-press", volume: 0.22) }
    /// The paper's quieter buttons: the world's soft click.
    static func paper() { sound.play("tap", volume: 0.16) }
    static func stamp() { sound.play("book-stamp", volume: 0.34) }
    /// One of the world's own clips, for what the panels do to the island (set out, take back, buy, send off, call home).
    static func world(_ name: String, volume: Float = 0.35, rate: Float = 1) { sound.play(name, volume: volume, rate: rate) }
    static func lift() { sound.play("book-press", volume: 0.16, rate: 1.2) }
}
