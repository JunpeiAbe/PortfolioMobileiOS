import CoreLocation

/// 画面から要求された時に、アプリ使用中の位置情報を1回取得する。
@MainActor
protocol LocationClient: AnyObject, Sendable {
    var authorizationStatus: CLAuthorizationStatus { get }

    /// 未選択の場合だけ使用中の権限を要求し、取得可能かを返す。
    /// OSのダイアログ・設定アプリでの権限変更後の再確認は呼び出し側で行う。
    /// 許可・拒否はBool、待機中のTaskキャンセルはCancellationErrorで返す。
    /// 同じ処理を同時に呼ばず、前回の完了後に次の要求を行う。
    func requestAuthorization() async throws -> Bool

    /// 許可済みの場合に位置情報を1回取得する。取得後の自動更新・自動再取得は行わない。
    /// 同じ処理を同時に呼ばず、前回の完了後に次の要求を行う。
    /// 測位・結果受信のエラーはLocationError.fetchFailedに元のエラーを保持してthrowする。
    /// 結果を受け取れず待機が終了した場合も取得失敗とし、詳細にCLError.locationUnknownを保持する。
    /// CLLocationの精度・時刻はそのまま返すため、表示や範囲判定の可否は呼び出し側で判断する。
    /// 呼び出しTaskのキャンセルで待機と取得を中止する。
    func requestLocation() async throws -> CLLocation
}
