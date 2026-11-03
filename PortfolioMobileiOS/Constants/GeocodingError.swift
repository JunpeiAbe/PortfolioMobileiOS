enum GeocodingError: Error, Sendable {
    /// 住所情報の取得失敗。検索・結果受信で発生した元のエラーを保持する。
    case fetchFailed(underlyingError: any Error)
}
