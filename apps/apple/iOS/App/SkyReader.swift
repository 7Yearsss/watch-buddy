import CoreLocation
import Foundation

/// 真实天气 (docs/design/12): what the sky is doing where you are, as one word for the server (clear, cloudy, rain,
/// snow, storm). The location is approximate, rounded to about 10 km before it goes to Open-Meteo (free, no key), and
/// never leaves the phone otherwise. Off until switched on in Settings.
@MainActor
final class SkyReader: NSObject, CLLocationManagerDelegate {
    static let shared = SkyReader()
    static let enabledKey = "sky.on"

    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocation?, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    var enabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }
    private var authorized: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    func requestAccess() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    /// The sky now, or nil (switched off, no permission, no network).
    func kind() async -> String? {
        guard enabled, let location = await location() else { return nil }
        let lat = (location.coordinate.latitude * 10).rounded() / 10
        let lon = (location.coordinate.longitude * 10).rounded() / 10
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=weather_code"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let reply = try? JSONDecoder().decode(Reply.self, from: data)
        else { return nil }
        return Self.kind(wmo: reply.current.weather_code)
    }

    /// WMO weather codes (Open-Meteo's `weather_code`) to the five kinds.
    static func kind(wmo code: Int) -> String {
        switch code {
        case 0, 1: "clear"
        case 71...77, 85, 86: "snow"
        case 95...99: "storm"
        case 51...67, 80...82: "rain"
        default: "cloudy"
        }
    }

    private struct Reply: Decodable {
        struct Current: Decodable { let weather_code: Int }
        let current: Current
    }

    private func location() async -> CLLocation? {
        if let last = manager.location, last.timestamp > .now.addingTimeInterval(-6 * 3600) { return last }
        guard authorized, waiting == nil else { return nil }
        return await withCheckedContinuation { c in
            waiting = c
            manager.requestLocation()
        }
    }

    private func finish(_ location: CLLocation?) {
        waiting?.resume(returning: location)
        waiting = nil
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
