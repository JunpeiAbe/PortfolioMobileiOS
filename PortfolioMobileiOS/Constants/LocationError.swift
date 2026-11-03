enum LocationError: Error, Sendable {
    case locationAccessNotDetermined
    case locationAccessDenied
    case locationAccessRestricted
    /// 位置情報の取得失敗。測位・結果受信で発生した元のエラーを保持する。
    case fetchFailed(underlyingError: any Error)
}
