import CoreLocation
import Foundation

@MainActor
final class DefaultLocationClient: NSObject, LocationClient {
    private let manager: CLLocationManager
    /// Delegateから権限の結果（許可ならtrue、拒否・制限ならfalse）をStreamへ送るための入口。
    private var authorizationContinuation: AsyncThrowingStream<Bool, any Error>.Continuation?
    /// Delegateから単発取得した位置情報、または取得エラーをStreamへ送るための入口。
    private var locationContinuation: AsyncThrowingStream<CLLocation, any Error>.Continuation?

    var authorizationStatus: CLAuthorizationStatus { manager.authorizationStatus }

    /// DelegateをメインRunLoopで受け取るため、注入するmanagerもMainActor上で生成する。
    /// 初期化時には権限要求・位置取得を行わない。
    init(
        manager: CLLocationManager = CLLocationManager()
    ) {
        self.manager = manager
        super.init()
        manager.delegate = self
    }

    deinit {
        locationContinuation?.finish()
        authorizationContinuation?.finish()
    }

    func requestAuthorization() async throws -> Bool {
        // Taskのキャンセルは処理を自動停止しないため、開始前に確認する。
        // キャンセル済みならCancellationErrorをthrowし、権限ダイアログを要求しない。
        try Task.checkCancellation()
        switch authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            break
        @unknown default:
            return false
        }

        // 権限の結果を受け取るStream。結果そのものではなく、あとから届くBoolの受け取り先。
        // bufferingNewest(1)は、受け取り側の準備前に届いた結果を最新1件まで保持する。
        let response = AsyncThrowingStream<Bool, any Error>(bufferingPolicy: .bufferingNewest(1)) {
            // $0は、このStreamへ結果を送るcontinuation。Delegateから使えるように保存する。
            authorizationContinuation = $0
        }
        defer { authorizationContinuation = nil }
        manager.requestWhenInUseAuthorization()
        // Streamから値を取り出すためのiterator。next()でDelegateからの結果を1件だけ待つ。
        var iterator = response.makeAsyncIterator()
        // falseも有効な結果。値が届かず終了した場合のnilは、キャンセルとして扱う。
        guard let authorized = try await iterator.next() else {
            throw CancellationError()
        }
        // 結果の通知とキャンセルが重なった場合も、キャンセル済みなら結果を返さず終了する。
        try Task.checkCancellation()
        return authorized
    }

    func requestLocation() async throws -> CLLocation {
        try Task.checkCancellation()
        if let error = authorizationError {
            throw error
        }
        // 単発取得の結果を受け取るStream。受け取り前に届いた位置情報を最新1件まで保持する。
        let response = AsyncThrowingStream<CLLocation, any Error>(bufferingPolicy: .bufferingNewest(1)) {
            locationContinuation = $0
        }
        defer {
            locationContinuation = nil
            manager.stopUpdatingLocation()
        }
        manager.requestLocation()
        // next()で取得結果を1件だけ待つためのiterator。継続的な監視や繰り返し取得は行わない。
        var iterator = response.makeAsyncIterator()
        let location: CLLocation?
        do {
            location = try await iterator.next()
        } catch let error as LocationError {
            // 権限に関する固有エラーは、そのまま呼び出し側へ返す。
            throw error
        } catch {
            throw LocationError.fetchFailed(underlyingError: error)
        }
        guard let location else {
            // 結果を受け取れず終了した場合も、詳細を持つ取得失敗として返す。
            throw LocationError.fetchFailed(underlyingError: CLError(.locationUnknown))
        }
        try Task.checkCancellation()
        return location
    }

    private var authorizationError: LocationError? {
        switch authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: nil
        case .notDetermined: .locationAccessNotDetermined
        case .denied: .locationAccessDenied
        case .restricted: .locationAccessRestricted
        @unknown default: .locationAccessRestricted
        }
    }
}

// CLLocationManagerは生成したスレッドのRunLoopに通知する。managerをMainActor上で生成して使用する。
extension DefaultLocationClient: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard authorizationStatus != .notDetermined else {
            locationContinuation?.finish(throwing: LocationError.locationAccessNotDetermined)
            return
        }
        let error = authorizationError
        authorizationContinuation?.yield(error == nil)
        authorizationContinuation?.finish()
        if let error {
            locationContinuation?.finish(throwing: error)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // 単発取得の結果から最新の有効な位置を返す。無効な結果の場合も再取得せず終了する。
        guard let location = locations.last(where: {
            $0.horizontalAccuracy >= 0 && CLLocationCoordinate2DIsValid($0.coordinate)
        }) else {
            locationContinuation?.finish(throwing: CLError(.locationUnknown))
            return
        }
        locationContinuation?.yield(location)
        locationContinuation?.finish()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        if let locationError = error as? CLError, locationError.code == .denied {
            locationContinuation?.finish(throwing: authorizationError ?? LocationError.locationAccessDenied)
            return
        }
        // 単発取得のlocationUnknownもエラーとして返す。再取得は画面側の次の要求で行う。
        locationContinuation?.finish(throwing: error)
    }
}
