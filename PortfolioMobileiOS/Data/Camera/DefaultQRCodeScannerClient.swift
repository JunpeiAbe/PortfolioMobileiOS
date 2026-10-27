import AVFoundation

@MainActor
final class DefaultQRCodeScannerClient: NSObject, QRCodeScannerClient {
    let previewLayer: AVCaptureVideoPreviewLayer
    // プレビューとの関連付け後、撮影関連の状態はqueue上だけで読み書きする。
    nonisolated(unsafe) private let session: AVCaptureSession
    private let queue = DispatchQueue(label: "PortfolioMobileiOS.qr-code-capture")
    nonisolated(unsafe) private var continuation: AsyncThrowingStream<String, any Error>.Continuation?
    nonisolated(unsafe) private var scanID: UUID?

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
    
    /// インスタンス解放時に結果通知を終了する。撮影停止は事前にstopScanning()で行う。
    deinit {
        continuation?.finish()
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
    func startScanning() async throws -> AsyncThrowingStream<String, any Error> {
        switch authorizationStatus {
        case .authorized:
            break
        case .restricted:
            throw QRCodeScannerError.cameraAccessRestricted
        case .notDetermined, .denied:
            throw QRCodeScannerError.cameraAccessDenied
        }
        try Task.checkCancellation()
        let stream = try await startCapture()
        // 撮影開始を待つ間にキャンセルされた場合、開始済みの撮影を停止する。
        if Task.isCancelled {
            await stopScanning()
            throw CancellationError()
        }
        return stream
    }

    /// 撮影キュー上で既存の撮影を終了し、セッションの再設定・撮影開始を行う。
    /// キュー上の処理完了をawaitできる形に変換する。QR検出そのものはここでは待たない。
    private func startCapture() async throws -> AsyncThrowingStream<String, any Error> {
        try await withCheckedThrowingContinuation { result in
            queue.async { [self] in
                stopCapture()
                do {
                    try configure()
                    // 受信が追いつかない場合は、未消費の最新1件だけを保持する。
                    let (stream, continuation) = AsyncThrowingStream<String, any Error>.makeStream(bufferingPolicy: .bufferingNewest(1))
                    self.continuation = continuation
                    let id = UUID()
                    scanID = id
                    // ストリームが終了・キャンセルされた時の後処理
                    continuation.onTermination = { [weak self] _ in
                        guard let self else { return }
                        self.queue.async { [self] in
                            // 古いストリームの終了で、新しく開始した撮影を停止しない。
                            guard scanID == id else { return }
                            stopCapture()
                        }
                    }
                    session.startRunning()
                    guard session.isRunning else {
                        throw QRCodeScannerError.captureFailed
                    }
                    result.resume(returning: stream)
                } catch {
                    stopCapture(error: error)
                    result.resume(throwing: error)
                }
            }
        }
    }

    /// 撮影キューで停止・入力解放・ストリーム終了を行い、その完了を待つ。
    func stopScanning() async {
        await withCheckedContinuation { result in
            queue.async { [weak self] in
                guard let self else { return }
                self.stopCapture()
                result.resume()
            }
        }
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

    /// 撮影キュー専用。撮影IDを無効化し、撮影停止・delegate解除・入出力の取り外しを行う。
    /// 通知先をクリアしてからストリームを終了し、エラー指定時はそのエラーで終了する。
    private nonisolated func stopCapture(error: (any Error)? = nil) {
        scanID = nil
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
        let previous = continuation
        continuation = nil
        previous?.finish(throwing: error)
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
        for case let code as AVMetadataMachineReadableCodeObject in metadataObjects {
            if code.type == .qr, let value = code.stringValue {
                continuation?.yield(value)
            }
        }
    }
}
