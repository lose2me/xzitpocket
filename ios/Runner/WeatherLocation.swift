import CoreLocation
import Flutter

/// One foreground request. No subscriptions, precise coordinates or
/// geocoding requests are needed for a city-scale weather forecast.
final class WeatherLocation: NSObject, CLLocationManagerDelegate {
  private var manager: CLLocationManager?
  private var reply: FlutterResult?
  private var timeout: DispatchWorkItem?

  static func approximate(_ fix: CLLocation, now: Date = Date()) -> [Double]? {
    let point = fix.coordinate
    guard CLLocationCoordinate2DIsValid(point), fix.horizontalAccuracy >= 0,
      abs(fix.timestamp.timeIntervalSince(now)) <= 900
    else { return nil }
    return [(point.latitude * 10).rounded() / 10, (point.longitude * 10).rounded() / 10]
  }

  func request(_ result: @escaping FlutterResult) {
    guard manager == nil else {
      result(FlutterError(code: "BUSY", message: nil, details: nil))
      return
    }
    let service = CLLocationManager()
    reply = result
    manager = service
    service.desiredAccuracy = kCLLocationAccuracyReduced
    service.delegate = self
    if service.authorizationStatus == .notDetermined {
      service.requestWhenInUseAuthorization()
    } else {
      locationManagerDidChangeAuthorization(service)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard self.manager === manager else { return }
    switch manager.authorizationStatus {
    case .notDetermined: return
    case .authorizedWhenInUse, .authorizedAlways:
      guard timeout == nil else { return }
      if let fix = manager.location, let pair = Self.approximate(fix) {
        finish(pair)
        return
      }
      let action = DispatchWorkItem { [weak self] in self?.finish() }
      timeout = action
      DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: action)
      manager.requestLocation()
    default: finish(error: "DENIED")
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard self.manager === manager else { return }
    finish(locations.reversed().lazy.compactMap { Self.approximate($0) }.first)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard self.manager === manager else { return }
    finish(error: (error as? CLError)?.code == .denied ? "DENIED" : "UNAVAILABLE")
  }

  private func finish(_ pair: [Double]? = nil, error: String = "UNAVAILABLE") {
    let result = reply
    reply = nil
    manager?.delegate = nil
    manager?.stopUpdatingLocation()
    manager = nil
    timeout?.cancel()
    timeout = nil
    if let pair {
      result?(pair)
    } else {
      result?(FlutterError(code: error, message: nil, details: nil))
    }
  }
}
