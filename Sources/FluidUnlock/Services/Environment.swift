import Foundation
import CoreLocation

// MARK: - Weather (Open-Meteo, no API key)

final class WeatherService: ObservableObject {
    static let shared = WeatherService()
    @Published var condition = "unknown"    // clear, cloudy, fog, rain, snow, storm, unknown
    @Published var temperature: Double?
    @Published var lastUpdate: Date?
    @Published var error: String?

    static let conditions = ["clear", "cloudy", "fog", "rain", "snow", "storm", "unknown"]

    static func icon(_ c: String) -> String {
        switch c {
        case "clear": return "sun.max.fill"
        case "cloudy": return "cloud.fill"
        case "fog": return "cloud.fog.fill"
        case "rain": return "cloud.rain.fill"
        case "snow": return "cloud.snow.fill"
        case "storm": return "cloud.bolt.rain.fill"
        default: return "questionmark.circle"
        }
    }

    static func category(_ code: Int) -> String {
        switch code {
        case 0, 1: return "clear"
        case 2, 3: return "cloudy"
        case 45, 48: return "fog"
        case 51...67, 80...82: return "rain"
        case 71...77, 85, 86: return "snow"
        case 95...99: return "storm"
        default: return "unknown"
        }
    }

    func refresh(force: Bool = false, done: (() -> Void)? = nil) {
        if !force, let l = lastUpdate, Date().timeIntervalSince(l) < 900 { done?(); return }
        let s = SettingsStore.shared.s
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(s.weatherLat)&longitude=\(s.weatherLon)&current=weather_code,temperature_2m")!
        URLSession.shared.dataTask(with: url) { data, _, err in
            var cond = "unknown"; var temp: Double?
            if let data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let cur = j["current"] as? [String: Any] {
                if let c = cur["weather_code"] as? Int { cond = WeatherService.category(c) }
                temp = cur["temperature_2m"] as? Double
            }
            onMain {
                self.condition = cond
                self.temperature = temp
                self.error = err?.localizedDescription
                self.lastUpdate = Date()
                done?()
            }
        }.resume()
    }

    static func lookup(_ city: String, done: @escaping ((String, Double, Double)?) -> Void) {
        let q = city.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? city
        guard let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(q)&count=1") else { done(nil); return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let r = (j["results"] as? [[String: Any]])?.first,
                  let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double else { onMain { done(nil) }; return }
            let name = [r["name"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            onMain { done((name, lat, lon)) }
        }.resume()
    }
}

// MARK: - Location / geofence

final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()
    private let manager = CLLocationManager()
    @Published var location: CLLocation?
    @Published var status: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        status = manager.authorizationStatus
    }

    func requestAccess() { manager.requestWhenInUseAuthorization() }

    func start() {
        guard SettingsStore.shared.s.geofenceEnabled else { return }
        manager.startUpdatingLocation()
    }

    func stop() { manager.stopUpdatingLocation() }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        location = locations.last
        UnlockEngine.shared.evaluateGeofence()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
        if status == .authorizedAlways { start() }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    /// nil = unknown, true = inside safe zone.
    var insideGeofence: Bool? {
        let s = SettingsStore.shared.s
        guard s.geofenceEnabled, let loc = location else { return nil }
        let center = CLLocation(latitude: s.geoLat, longitude: s.geoLon)
        return loc.distance(from: center) <= s.geoRadius
    }
}

// MARK: - Celestial & time helpers

enum Moon {
    static let names = ["New Moon", "Waxing Crescent", "First Quarter", "Waxing Gibbous", "Full Moon", "Waning Gibbous", "Last Quarter", "Waning Crescent"]
    static let emoji = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
    static func phaseIndex(_ date: Date = Date()) -> Int {
        let ref = Date(timeIntervalSince1970: 947182440) // 2000-01-06 18:14 UTC new moon
        let synodic = 29.530588853
        let days = date.timeIntervalSince(ref) / 86400
        let age = days.truncatingRemainder(dividingBy: synodic)
        let a = age < 0 ? age + synodic : age
        return Int((a / synodic * 8).rounded()) % 8
    }
}
