import CoreLocation
import Foundation

@MainActor
final class DefaultGeocodingClient: GeocodingClient {
    private let geocoder: CLGeocoder
    private let preferredLocale: Locale?
    /// 取得中の要求の通知先。nilの場合は住所取得を待機していない。
    private var continuation: AsyncThrowingStream<[CLPlacemark], any Error>.Continuation?

    /// 初期化時には通信しない。既定では住所の表記に日本語を優先する。
    /// preferredLocaleにnilを指定すると、端末の設定に従う。
    init(
        geocoder: CLGeocoder = CLGeocoder(),
        preferredLocale: Locale? = Locale(identifier: "ja_JP")
    ) {
        self.geocoder = geocoder
        self.preferredLocale = preferredLocale
    }

    deinit {
        continuation?.finish()
    }

    func reverseGeocodeLocation(_ location: CLLocation) async throws -> [CLPlacemark] {
        // キャンセル済みのTaskでは、住所取得の通信を開始しない。
        try Task.checkCancellation()

        // 住所候補の配列を1回受け取るStream。受け取り前に届いた結果も1件保持する。
        let response = AsyncThrowingStream<[CLPlacemark], any Error>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            self.continuation = continuation
            geocoder.reverseGeocodeLocation(location, preferredLocale: preferredLocale) { placemarks, error in
                // この要求の通知先へ送る。キャンセル後に届いた古い完了通知が次の要求へ混ざるのを防ぐ。
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                continuation.yield(placemarks ?? [])
                continuation.finish()
            }
        }
        defer {
            continuation = nil
            // キャンセルで待機を終了した場合も、CLGeocoder側の通信を中止する。
            geocoder.cancelGeocode()
        }

        // next()で住所候補の配列を1回だけ待つ。
        var iterator = response.makeAsyncIterator()
        let placemarks: [CLPlacemark]?
        do {
            placemarks = try await iterator.next()
        } catch {
            // 検索エラーもStream経由でnext()からthrowされるため、ここで取得失敗にまとめる。
            throw GeocodingError.fetchFailed(underlyingError: error)
        }
        guard let placemarks else {
            // 値を受け取れず終了した場合は、「結果なし」を詳細に持つ取得失敗として返す。
            throw GeocodingError.fetchFailed(underlyingError: CLError(.geocodeFoundNoResult))
        }
        // 結果の通知とキャンセルが重なった場合も、キャンセル済みなら結果を返さず終了する。
        try Task.checkCancellation()
        return placemarks
    }
}
