import AVFoundation

/// カメラによるQR読み取りを提供する。撮影処理は実装側でMainActorの外で実行する。
@MainActor
protocol QRCodeScannerClient: AnyObject, Sendable {
    var authorizationStatus: CameraAuthorizationStatus { get }

    /// 画面に表示するプレビューレイヤー。セッションの設定・操作は実装側で管理する。
    var previewLayer: AVCaptureVideoPreviewLayer { get }

    /// 未選択の場合に権限を要求し、利用可能かを返す。
    func requestAuthorization() async -> Bool

    /// 許可済みのカメラで撮影を開始し、QR内の文字列を順次返す。
    /// 権限・設定・撮影開始の失敗はthrowする。撮影中のセッションエラーは監視しない。
    /// 同時利用は1つのストリームのみ。開始済みの場合は既存の読み取りを終了して再開する。
    func startScanning() async throws -> AsyncThrowingStream<String, any Error>

    /// 撮影と結果通知を終了し、カメラを解放する。未開始の場合は何もしない。
    /// 呼び出し側は画面退出時・QR表示への切り替え時に呼ぶ。
    func stopScanning() async
}
