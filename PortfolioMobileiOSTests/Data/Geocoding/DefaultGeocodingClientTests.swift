import Contacts
import CoreLocation
import Foundation
import MapKit
import Testing
@testable import PortfolioMobileiOS

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct DefaultGeocodingClientTests {
    @Test func returnsAddressCandidatesForRequestedLocation() async throws {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        let location = CLLocation(latitude: 35.68, longitude: 139.75)
        let first = placemark(city: "千代田区")
        let second = placemark(city: "中央区")
        geocoder.onRequest = { [unowned geocoder] in
            geocoder.complete(at: 0, placemarks: [first, second])
        }

        let results = try await client.reverseGeocodeLocation(location)

        #expect(results.count == 2)
        #expect(results.first?.postalAddress?.city == "千代田区")
        #expect(results.last?.postalAddress?.city == "中央区")
        #expect(geocoder.locations.first?.coordinate.latitude == location.coordinate.latitude)
        #expect(geocoder.locations.first?.coordinate.longitude == location.coordinate.longitude)
        #expect(geocoder.locales[0]?.identifier == "ja_JP")
    }

    @Test(arguments: [true, false])
    func emptyResponseReturnsNoCandidates(isNil: Bool) async throws {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        geocoder.onRequest = { [unowned geocoder] in
            geocoder.complete(at: 0, placemarks: isNil ? nil : [])
        }

        let results = try await client.reverseGeocodeLocation(.init(latitude: 35, longitude: 139))

        #expect(results.isEmpty)
        #expect(geocoder.locations.count == 1)
    }

    @Test func usesSpecifiedLocaleOrDeviceLocale() async throws {
        let geocoder = GeocoderSpy()
        geocoder.onRequest = { [unowned geocoder] in
            geocoder.complete(at: geocoder.locations.count - 1, placemarks: [])
        }
        let location = CLLocation(latitude: 35, longitude: 139)
        let englishClient = DefaultGeocodingClient(geocoder: geocoder, preferredLocale: .init(identifier: "en_US"))
        let deviceClient = DefaultGeocodingClient(geocoder: geocoder, preferredLocale: nil)

        _ = try await englishClient.reverseGeocodeLocation(location)
        _ = try await deviceClient.reverseGeocodeLocation(location)

        #expect(geocoder.locales[0]?.identifier == "en_US")
        #expect(geocoder.locales[1] == nil)
    }

    @Test(arguments: [CLError.Code.network, .geocodeFoundNoResult, .geocodeCanceled])
    func wrapsSearchAndIteratorErrorWithoutRetry(code: CLError.Code) async {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        geocoder.onRequest = { [unowned geocoder] in
            geocoder.complete(at: 0, placemarks: nil, error: CLError(code))
        }

        do {
            _ = try await client.reverseGeocodeLocation(.init(latitude: 35, longitude: 139))
            Issue.record("取得失敗がthrowされませんでした。")
        } catch GeocodingError.fetchFailed(let underlyingError) {
            #expect((underlyingError as? CLError)?.code == code)
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
        #expect(geocoder.locations.count == 1)
    }

    @Test func fetchFailurePreservesOriginalErrorDetails() async {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        let originalError = NSError(
            domain: "GeocodingTests",
            code: 42,
            userInfo: [NSLocalizedDescriptionKey: "住所の取得に失敗しました。", "detail": "server response"]
        )
        geocoder.onRequest = { [unowned geocoder] in
            geocoder.complete(at: 0, placemarks: nil, error: originalError)
        }

        do {
            _ = try await client.reverseGeocodeLocation(.init(latitude: 35, longitude: 139))
            Issue.record("取得失敗がthrowされませんでした。")
        } catch GeocodingError.fetchFailed(let underlyingError) {
            let details = underlyingError as NSError
            #expect(details.domain == originalError.domain)
            #expect(details.code == originalError.code)
            #expect(details.localizedDescription == originalError.localizedDescription)
            #expect(details.userInfo["detail"] as? String == "server response")
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
    }

    @Test func cancelledWaitReturnsFetchFailureAndLateCompletionDoesNotAffectNextRequest() async throws {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        let (started, signal) = AsyncStream<Void>.makeStream()
        geocoder.onRequest = { signal.yield(()) }
        let location = CLLocation(latitude: 35, longitude: 139)
        let first = Task { try await client.reverseGeocodeLocation(location) }
        var events = started.makeAsyncIterator()
        await events.next()

        first.cancel()
        do {
            _ = try await first.value
            Issue.record("結果なしの取得失敗がthrowされませんでした。")
        } catch GeocodingError.fetchFailed(let underlyingError) {
            #expect((underlyingError as? CLError)?.code == .geocodeFoundNoResult)
        } catch {
            Issue.record("想定外のエラー: \(error)")
        }
        #expect(geocoder.cancelCount == 1)

        let second = Task { try await client.reverseGeocodeLocation(location) }
        await events.next()
        // キャンセルした要求の遅延通知を、新しい要求の開始後に届ける。
        geocoder.complete(at: 0, placemarks: [placemark(city: "古い住所")])
        geocoder.complete(at: 1, placemarks: [placemark(city: "新しい住所")])

        #expect(try await second.value.first?.postalAddress?.city == "新しい住所")
        #expect(geocoder.locations.count == 2)
    }

    @Test func alreadyCancelledTaskDoesNotStartGeocoding() async {
        let geocoder = GeocoderSpy()
        let client = DefaultGeocodingClient(geocoder: geocoder)
        let request = Task {
            try await client.reverseGeocodeLocation(.init(latitude: 35, longitude: 139))
        }
        request.cancel()

        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(geocoder.locations.isEmpty)
        #expect(geocoder.cancelCount == 0)
    }

    private func placemark(city: String) -> CLPlacemark {
        let address = CNMutablePostalAddress()
        address.state = "東京都"
        address.city = city
        return MKPlacemark(coordinate: .init(latitude: 35, longitude: 139), postalAddress: address)
    }
}

/// テストからMainActor上でのみ操作する。実際の通信は行わない。
private final class GeocoderSpy: CLGeocoder {
    var locations: [CLLocation] = []
    var locales: [Locale?] = []
    var cancelCount = 0
    var onRequest: (() -> Void)?
    private var completions: [CLGeocodeCompletionHandler] = []

    override func reverseGeocodeLocation(
        _ location: CLLocation,
        preferredLocale locale: Locale?,
        completionHandler: @escaping CLGeocodeCompletionHandler
    ) {
        locations.append(location)
        locales.append(locale)
        completions.append(completionHandler)
        onRequest?()
    }

    override func cancelGeocode() { cancelCount += 1 }

    func complete(at index: Int, placemarks: [CLPlacemark]?, error: (any Error)? = nil) {
        completions[index](placemarks, error)
    }
}
