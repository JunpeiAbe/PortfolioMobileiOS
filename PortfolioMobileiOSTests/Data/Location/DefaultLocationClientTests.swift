import CoreLocation
import Foundation
import Testing
@testable import PortfolioMobileiOS

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DefaultLocationClientTests {
    @Test(arguments: [CLAuthorizationStatus.authorizedWhenInUse, .authorizedAlways, .denied, .restricted])
    func determinedAuthorizationDoesNotPrompt(status: CLAuthorizationStatus) async throws {
        let manager = LocationManagerSpy(status: status)
        let client = DefaultLocationClient(manager: manager)

        let authorized = try await client.requestAuthorization()

        #expect(authorized == (status == .authorizedWhenInUse || status == .authorizedAlways))
        #expect(manager.requestCount == 0)
        #expect(manager.locationRequestCount == 0)
        #expect(manager.continuousStartCount == 0)
    }

    @Test(arguments: [CLAuthorizationStatus.authorizedWhenInUse, .denied, .restricted])
    func waitsForAuthorizationChange(status: CLAuthorizationStatus) async throws {
        let manager = LocationManagerSpy(status: .notDetermined)
        let client = DefaultLocationClient(manager: manager)
        manager.onRequestAuthorization = { [unowned manager] in
            // 初期化時のnotDetermined通知では待機を終了しない。
            manager.notifyAuthorizationChange()
            manager.status = status
            manager.notifyAuthorizationChange()
        }

        let authorized = try await client.requestAuthorization()

        #expect(authorized == (status == .authorizedWhenInUse))
        #expect(manager.requestCount == 1)
        #expect(manager.locationRequestCount == 0)
    }

    @Test(arguments: [CLAuthorizationStatus.authorizedWhenInUse, .denied, .restricted])
    func cancelledAuthorizationCanBeRequestedAfterPermissionChange(status: CLAuthorizationStatus) async throws {
        let manager = LocationManagerSpy(status: .notDetermined)
        let client = DefaultLocationClient(manager: manager)
        let (requests, signal) = AsyncStream<Void>.makeStream()
        manager.onRequestAuthorization = { signal.yield(()) }
        let request = Task { try await client.requestAuthorization() }
        var events = requests.makeAsyncIterator()
        await events.next()

        request.cancel()
        await #expect(throws: CancellationError.self) { try await request.value }

        // 画面側はダイアログ・設定での権限変更後に、改めて現在の状態を確認する。
        manager.status = status
        manager.notifyAuthorizationChange()
        let authorized = try await client.requestAuthorization()
        #expect(authorized == (status == .authorizedWhenInUse))
        #expect(manager.requestCount == 1)
    }

    @Test(arguments: [CLAuthorizationStatus.notDetermined, .denied, .restricted])
    func cannotRequestLocationWithoutAuthorization(status: CLAuthorizationStatus) async {
        let manager = LocationManagerSpy(status: status)
        let client = DefaultLocationClient(manager: manager)
        do {
            _ = try await client.requestLocation()
            Issue.record("権限エラーがthrowされませんでした。")
        } catch LocationError.locationAccessNotDetermined {
            #expect(status == .notDetermined)
        } catch LocationError.locationAccessDenied {
            #expect(status == .denied)
        } catch LocationError.locationAccessRestricted {
            #expect(status == .restricted)
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
        #expect(manager.locationRequestCount == 0)
        #expect(manager.continuousStartCount == 0)
        #expect(manager.requestCount == 0)
    }

    @Test func getsOneLocationOnlyWhenRequested() async throws {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        manager.notifyAuthorizationChange()
        #expect(manager.locationRequestCount == 0)

        let first = location(latitude: 35, accuracy: 10)
        let second = location(latitude: 36, accuracy: 10)
        manager.onRequestLocation = { [unowned manager] in
            manager.send([manager.locationRequestCount == 1 ? first : second])
        }

        #expect(try await client.requestLocation().coordinate.latitude == 35)
        // 結果受信後の追加通知でも自動再取得しない。
        manager.send([second])
        #expect(manager.locationRequestCount == 1)
        #expect(try await client.requestLocation().coordinate.latitude == 36)
        #expect(manager.locationRequestCount == 2)
        #expect(manager.continuousStartCount == 0)
        #expect(manager.stopCount == 2)
    }

    @Test func returnsLatestValidLocationAndPreservesAccuracy() async throws {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let first = location(latitude: 35, accuracy: 10)
        let latest = location(latitude: 36, accuracy: 5_000)
        let invalid = location(latitude: 37, accuracy: -1)
        let invalidCoordinate = location(latitude: 100, accuracy: 10)
        manager.onRequestLocation = { [unowned manager] in
            manager.send([first, latest, invalid, invalidCoordinate])
        }

        let received = try await client.requestLocation()
        #expect(received.coordinate.latitude == 36)
        #expect(received.horizontalAccuracy == 5_000)
        #expect(received.timestamp == latest.timestamp)
        #expect(manager.locationRequestCount == 1)
        #expect(manager.stopCount == 1)
    }

    @Test(arguments: [0, 1, 2])
    func invalidResultFailsWithoutRetry(kind: Int) async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let invalid: [CLLocation] = switch kind {
        case 0: []
        case 1: [location(latitude: 35, accuracy: -1)]
        default: [location(latitude: 100, accuracy: 10)]
        }
        manager.onRequestLocation = { [unowned manager] in manager.send(invalid) }

        await expectFetchFailure(code: .locationUnknown) { try await client.requestLocation() }
        #expect(manager.locationRequestCount == 1)
        #expect(manager.stopCount == 1)
    }

    @Test(arguments: [CLAuthorizationStatus.denied, .restricted, .notDetermined])
    func revokedAuthorizationEndsRequest(status: CLAuthorizationStatus) async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let (started, signal) = AsyncStream<Void>.makeStream()
        manager.onRequestLocation = { signal.yield(()) }
        let request = Task { try await client.requestLocation() }
        var events = started.makeAsyncIterator()
        await events.next()

        manager.status = status
        manager.notifyAuthorizationChange()

        await #expect(throws: LocationError.self) { try await request.value }
        #expect(manager.stopCount == 1)
    }

    @Test(arguments: [CLError.Code.locationUnknown, .network])
    func failurePreservesOriginalErrorWithoutRetry(code: CLError.Code) async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        manager.onRequestLocation = { [unowned manager] in manager.fail(CLError(code)) }

        await expectFetchFailure(code: code) { try await client.requestLocation() }
        #expect(manager.locationRequestCount == 1)
        #expect(manager.stopCount == 1)
    }

    @Test func deniedErrorEndsRequestBeforeAuthorizationNotification() async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        manager.onRequestLocation = { [unowned manager] in manager.fail(CLError(.denied)) }

        do {
            _ = try await client.requestLocation()
            Issue.record("権限エラーがthrowされませんでした。")
        } catch LocationError.locationAccessDenied {
            // 取得中の権限エラーも固有のケースで返す。
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
        #expect(manager.stopCount == 1)
    }

    @Test func cancelledWaitReturnsFetchFailureAndAllowsNextRequest() async throws {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let (started, signal) = AsyncStream<Void>.makeStream()
        manager.onRequestLocation = { signal.yield(()) }
        let request = Task { try await client.requestLocation() }
        var events = started.makeAsyncIterator()
        await events.next()

        request.cancel()
        await expectFetchFailure(code: .locationUnknown) { try await request.value }
        #expect(manager.stopCount == 1)

        let nextLocation = location(latitude: 36, accuracy: 10)
        manager.onRequestLocation = { [unowned manager] in manager.send([nextLocation]) }
        #expect(try await client.requestLocation().coordinate.latitude == 36)
        #expect(manager.locationRequestCount == 2)
    }

    @Test func fetchFailurePreservesOriginalErrorDetails() async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let originalError = NSError(
            domain: "LocationTests",
            code: 42,
            userInfo: [NSLocalizedDescriptionKey: "位置情報の取得に失敗しました。", "detail": "location response"]
        )
        manager.onRequestLocation = { [unowned manager] in manager.fail(originalError) }

        do {
            _ = try await client.requestLocation()
            Issue.record("取得失敗がthrowされませんでした。")
        } catch LocationError.fetchFailed(let underlyingError) {
            let details = underlyingError as NSError
            #expect(details.domain == originalError.domain)
            #expect(details.code == originalError.code)
            #expect(details.localizedDescription == originalError.localizedDescription)
            #expect(details.userInfo["detail"] as? String == "location response")
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
        #expect(manager.stopCount == 1)
    }

    @Test func alreadyCancelledTaskDoesNotRequestLocation() async {
        let manager = LocationManagerSpy(status: .authorizedWhenInUse)
        let client = DefaultLocationClient(manager: manager)
        let request = Task { try await client.requestLocation() }
        request.cancel()

        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(manager.locationRequestCount == 0)
    }

    private func expectFetchFailure(
        code: CLError.Code,
        operation: @MainActor () async throws -> CLLocation
    ) async {
        do {
            _ = try await operation()
            Issue.record("取得失敗がthrowされませんでした。")
        } catch LocationError.fetchFailed(let underlyingError) {
            #expect((underlyingError as? CLError)?.code == code)
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
    }

    private func location(latitude: Double, accuracy: Double) -> CLLocation {
        CLLocation(
            coordinate: .init(latitude: latitude, longitude: 139),
            altitude: 0,
            horizontalAccuracy: accuracy,
            verticalAccuracy: -1,
            timestamp: Date()
        )
    }
}

/// テストからMainActor上でのみ操作する。実際の権限要求・GPS取得は実行しない。
private final class LocationManagerSpy: CLLocationManager {
    var status: CLAuthorizationStatus
    var requestCount = 0
    var locationRequestCount = 0
    var continuousStartCount = 0
    var stopCount = 0
    var onRequestAuthorization: (() -> Void)?
    var onRequestLocation: (() -> Void)?

    override var authorizationStatus: CLAuthorizationStatus { status }

    init(status: CLAuthorizationStatus) {
        self.status = status
        super.init()
    }

    override func requestWhenInUseAuthorization() {
        requestCount += 1
        onRequestAuthorization?()
    }

    override func requestLocation() {
        locationRequestCount += 1
        onRequestLocation?()
    }

    override func startUpdatingLocation() { continuousStartCount += 1 }

    override func stopUpdatingLocation() { stopCount += 1 }

    func notifyAuthorizationChange() {
        delegate?.locationManagerDidChangeAuthorization?(self)
    }

    func send(_ locations: [CLLocation]) {
        delegate?.locationManager?(self, didUpdateLocations: locations)
    }

    func fail(_ error: any Error) {
        delegate?.locationManager?(self, didFailWithError: error)
    }
}
