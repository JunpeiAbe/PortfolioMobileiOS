import AVFoundation

@MainActor
@Observable
final class DefaultQRCodeScannerClient: NSObject, QRCodeScannerClient {
    let previewLayer: AVCaptureVideoPreviewLayer
    // プレビューとの関連付け後、撮影関連の状態はqueue上だけで読み書きする。
    nonisolated(unsafe) private let session: AVCaptureSession
    private let queue = DispatchQueue(label: "PortfolioMobileiOS.qr-code-capture")
    /// 現在実行中のQRコード読み取り処理
    @ObservationIgnored
    nonisolated(unsafe) private var pendingScan: (
        id: UUID,
        continuation: CheckedContinuation<String, any Error>
    )?
    
    /// システムのカメラ権限を、クライアントで扱う状態に変換する。
    var authorizationStatus: CameraAuthorizationStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        case .authorized: .authorized
        @unknown default: .restricted
        }
    }
    
    /// 撮影セッションとプレビューを関連付ける。この時点では権限要求・撮影開始は行わない。
    override init() {
        let session = AVCaptureSession()
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        self.session = session
        super.init()
    }
    
    /// 権限が未選択の場合だけシステムの許可ダイアログを表示し、利用可否を返す。
    func requestAuthorization() async -> Bool {
        switch authorizationStatus {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        case .restricted, .denied: false
        }
    }
    
    /// 権限とキャンセル状態を確認し、撮影開始後に読み取り結果のストリームを返す。
    /// 権限不足・撮影開始失敗・キャンセルは呼び出し元へthrowする。
    func scanQRCode() async throws -> String {
        try Task.checkCancellation()
        // カメラの権限をチェックする
        switch authorizationStatus {
        case .authorized:
            break
        case .restricted:
            throw QRCodeScannerError.cameraAccessRestricted
        case .notDetermined, .denied:
            throw QRCodeScannerError.cameraAccessDenied
        }
        let id = UUID()
        let value: String = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                
                queue.async { [self] in
                    // 既存の読み取り処理を終了する
                    finishScan(.failure(CancellationError()))
                    // 新しい読み取り処理を保持する
                    pendingScan = (id, continuation)
                    
                    do {
                        try configure()
                        session.startRunning()
                        guard session.isRunning else {
                            throw QRCodeScannerError.captureFailed
                        }
                    } catch {
                        finishScan(.failure(error))
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in
                await self.stopScanning(id: id)
            }
        }
        try Task.checkCancellation()
        return value
    }
    
    /// カメラを停止する
    func stopScanning(id: UUID?) async {
        await withCheckedContinuation { done in
            queue.async { [self] in
                if id == nil || id == pendingScan?.id {
                    finishScan(.failure(CancellationError()))
                }
                
                done.resume()
            }
        }
    }
    
    /// 読み取り処理を終了し、結果を返す
    private nonisolated func finishScan(
        _ result: Result<String, any Error>
    ) {
        guard let scan = pendingScan else {
            return
        }
        pendingScan = nil
        // カメラを停止する
        if session.isRunning {
            session.stopRunning()
        }
        session.beginConfiguration()
        
        for output in session.outputs {
            (output as? AVCaptureMetadataOutput)?.setMetadataObjectsDelegate(nil, queue: nil)
            session.removeOutput(output)
        }
        
        for input in session.inputs {
            session.removeInput(input)
        }
        
        session.commitConfiguration()
        // 待機中の処理を再開する
        scan.continuation.resume(with: result)
    }
    
    /// 撮影キュー専用。背面カメラの入力とQR検出用の出力をセッションに追加する。
    /// 設定を一括反映し、検出結果のdelegateも同じ撮影キューで受け取る。
    private nonisolated func configure() throws {
        guard let device = AVCaptureDevice.default(
            .builtInWideAngleCamera, for: .video, position: .back
        ) else {
            throw QRCodeScannerError.cameraUnavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureMetadataOutput()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard session.canAddInput(input) else {
            throw QRCodeScannerError.configurationFailed
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            throw QRCodeScannerError.configurationFailed
        }
        session.addOutput(output)
        guard output.availableMetadataObjectTypes.contains(.qr) else {
            throw QRCodeScannerError.configurationFailed
        }
        output.metadataObjectTypes = [.qr]
        output.setMetadataObjectsDelegate(self, queue: queue)
    }
}

extension DefaultQRCodeScannerClient: AVCaptureMetadataOutputObjectsDelegate {
    /// 撮影キューで検出結果を受け取り、文字列を持つQRコードをストリームへ通知する。
    /// UUIDの検証・変換は呼び出し側で行う。同じQRの重複検出はここでは除外しない。
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        // 現在の撮影セッションからの通知か確認する
        guard session.outputs.contains(where: { $0 === output }) else {
            return
        }
        
        for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
            if code.type == .qr,
               let value = code.stringValue {
                // 読み取り成功
                finishScan(.success(value))
            }
        }
    }
}
