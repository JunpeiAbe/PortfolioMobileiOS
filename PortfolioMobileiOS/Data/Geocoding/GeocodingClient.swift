import CoreLocation

/// 画面から要求された時に、座標から住所情報を1回取得する。
@MainActor
protocol GeocodingClient: AnyObject, Sendable {
    /// 住所候補をCLPlacemarkの配列で返す。住所の文字列化・表示形式の決定は呼び出し側で行う。
    /// 同時に呼ばず、前回の完了後に次の要求を行う。
    /// 検索・結果受信のエラーはGeocodingError.fetchFailedに元のエラーを保持してthrowする。
    /// 結果を受け取れず待機が終了した場合も取得失敗とし、詳細にCLError.geocodeFoundNoResultを保持する。
    /// 自動再取得は行わない。
    /// 呼び出しTaskのキャンセルで待機と取得を中止する。
    func reverseGeocodeLocation(_ location: CLLocation) async throws -> [CLPlacemark]
}
