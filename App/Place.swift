import CoreLocation

/// The iPhone's location, only while a person is sharing it for a job.
@MainActor
final class Place: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var once: [CheckedContinuation<[String: Any], Never>] = []
    private var watching = false
    var moved: (([String: Any]) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func now() async -> [String: Any] {
        await withCheckedContinuation { c in
            once.append(c)
            start()
        }
    }

    func watch() { watching = true; start() }
    func stop() { watching = false; manager.stopUpdatingLocation() }

    private func start() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: give(["error": 1, "message": "Location is off for Great Auk."])
        default: manager.startUpdatingLocation()
        }
    }

    private func give(_ p: [String: Any]) {
        let list = once
        once = []
        list.forEach { $0.resume(returning: p) }
        if watching { moved?(p) } else { manager.stopUpdatingLocation() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in if self.manager.authorizationStatus != .notDetermined, self.watching || !self.once.isEmpty { self.start() } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        let (lat, lng, acc, at) = (l.coordinate.latitude, l.coordinate.longitude, l.horizontalAccuracy, l.timestamp.timeIntervalSince1970 * 1000)
        Task { @MainActor in self.give(["lat": lat, "lng": lng, "acc": acc, "at": at]) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let off = (error as? CLError)?.code == .denied
        if (error as? CLError)?.code == .locationUnknown { return }
        Task { @MainActor in self.give(["error": off ? 1 : 2, "message": "Your location was not found."]) }
    }
}
