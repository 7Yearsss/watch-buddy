import PulselingKit
import SwiftUI
import UserNotifications

/// The pet in a notification: a little square picture of it (on its own colour by day, the night sky when it's
/// asleep), shown as the banner's thumbnail and large when the notification is opened up.
@MainActor
enum NotificationPicture {
    static func attach(to content: UNMutableNotificationContent, look: PetFigure.Look, starter: String, action: PetFigure.Action = .happy) {
        let night = action == .sleep
        let tint = Palette.type(starter)
        let picture = ZStack(alignment: .bottom) {
            LinearGradient(
                colors: night ? [Color(red: 0.1, green: 0.12, blue: 0.26), Color(red: 0.04, green: 0.05, blue: 0.12)] : [tint.mix(with: .white, by: 0.35), tint.mix(with: .white, by: 0.8)],
                startPoint: .top, endPoint: .bottom
            )
            Ellipse().fill(.white.opacity(night ? 0.08 : 0.35)).frame(width: 260, height: 70).offset(y: 34)
            PetFigure(look: look, size: 230, action: action).offset(y: 10)
        }
        .frame(width: 300, height: 300)

        let renderer = ImageRenderer(content: picture)
        renderer.scale = 2
        guard let data = renderer.uiImage?.pngData() else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pet-\(UUID().uuidString).png")
        guard (try? data.write(to: url)) != nil,
              let attachment = try? UNNotificationAttachment(identifier: "pet", url: url) else { return }
        content.attachments = [attachment]
    }
}
