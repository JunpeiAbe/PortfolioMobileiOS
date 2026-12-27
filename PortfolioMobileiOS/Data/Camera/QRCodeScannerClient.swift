import AVFoundation

/// カメラによるQR読み取りを提供する。撮影処理は実装側でMainActorの外で実行する。
@MainActor
protocol QRCodeScannerClient: AnyObject, Sendable {
    /// カメラの権限状態
    var authorizationStatus: CameraAuthorizationStatus { get }
    /// カメラのプレビューレイヤー。
    var previewLayer: AVCaptureVideoPreviewLayer { get }
    /// 未選択の場合に権限を要求し、利用可能かを返す。
    func requestAuthorization() async -> Bool
    /// QRコードを1件読み取り文字列を返す
    func scanQRCode() async throws -> String
    /// カメラを停止する
    func stopScanning(id: UUID?) async
}
