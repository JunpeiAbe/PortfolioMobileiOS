import Foundation
import UIKit
import AVFoundation
import MultipeerConnectivity

@MainActor
@Observable
final class DefaultMultipeerConnectivityStore: MultipeerConnectivityStore {
    private let qrCodeGenerator: QRCodeGenerator
    private let qrCodeScannerClient: QRCodeScannerClient
    private let peerTransferClient: PeerTransferClient
    private var localPeerID: UUID = .init()
    /// 接続状態
    var connectionState: PeerConnectionState {
        peerTransferClient.connectionState
    }
    /// 応答待ちの接続招待ID
    var pendingInvitationID: UUID? {
        peerTransferClient.pendingInvitation?.id
    }
    /// カメラのプレビューレイヤー
    var previewLayer: AVCaptureVideoPreviewLayer {
        qrCodeScannerClient.previewLayer
    }
    /// 受信したデータ
    private(set) var receivedData: Data?
    
    init(
        qrCodeGenerator: QRCodeGenerator,
        qrCodeScannerClient: QRCodeScannerClient,
        peerTransferClient: PeerTransferClient
    ) {
        self.qrCodeGenerator = qrCodeGenerator
        self.qrCodeScannerClient = qrCodeScannerClient
        self.peerTransferClient = peerTransferClient
        self.peerTransferClient.onEvent = { [weak self] event in
            self?.onEvent(event)
        }
    }
    /// アドバタイズを開始し、QRコードを生成する
    func startAdvertising() async throws -> UIImage {
        try Task.checkCancellation()
        // 接続中・接続済みの場合は開始しない
        guard connectionState == .notConnected else {
            throw PeerTransferError.sessionInUse
        }
        // 探索・カメラを停止する
        await stopDiscovery()
        try Task.checkCancellation()
        // 前回の受信データを破棄する
        receivedData = nil
        localPeerID = UUID()
        // QRコードを生成する
        let image = try qrCodeGenerator.generate(uuid: localPeerID)
        do {
            try await peerTransferClient.startAdvertising(id: localPeerID)
            try Task.checkCancellation()
            return image
        } catch {
            peerTransferClient.stopAdvertising()
            throw error
        }
    }
    
    func scanAndConnect() async throws {
        try Task.checkCancellation()
        // 接続中・接続済みの場合は開始しない
        guard connectionState == .notConnected else {
            throw PeerTransferError.sessionInUse
        }
        // 広告・探索・カメラを停止する
        await stopDiscovery()
        try Task.checkCancellation()
        // 前回の受信データを破棄する
        receivedData = nil
        // QRコードから接続先UUIDを取得する
        let targetID = try await scanPeerID()
        // 自端末への接続を防止する
        guard targetID != localPeerID else {
            throw QRCodeScannerError.invalidValue
        }
        // 処理終了時に探索を停止する
        defer {
            peerTransferClient.stopBrowsing()
        }
        // 端末探索を開始する
        try await peerTransferClient.startBrowsing(id: localPeerID)
        // 対象端末の発見・接続成立を待機する
        try await peerTransferClient.connect(id: targetID)
    }
    /// 接続招待に応答する
    func respondToInvitation(id: UUID, accept: Bool) async throws {
        try await peerTransferClient.respondToInvitation(
            id: id,
            accept: accept
        )
    }

    func sendData(_ data: Data) async throws {
        guard let peerID = peerTransferClient.connectedPeerID else {
            throw PeerTransferError.notConnected
        }
        try await peerTransferClient.sendData(data, to: peerID, mode: .reliable)
    }

    /// アドバタイズ・探索・カメラを停止する
    func stopDiscovery() async {
        peerTransferClient.stopAdvertising()
        peerTransferClient.stopBrowsing()
        await qrCodeScannerClient.stopScanning(id: nil)
    }
    
    func disconnect() {
        peerTransferClient.disconnect()
    }
    
    private func scanPeerID() async throws -> UUID {
        try Task.checkCancellation()
        
        // カメラの権限チェック
        let authorized = await qrCodeScannerClient.requestAuthorization()
        try Task.checkCancellation()
        
        guard authorized else {
            if qrCodeScannerClient.authorizationStatus == .restricted {
                throw QRCodeScannerError.cameraAccessRestricted
            }
            throw QRCodeScannerError.cameraAccessDenied
        }
        // QRコードを読み取る
        let value = try await qrCodeScannerClient.scanQRCode()
        try Task.checkCancellation()
        
        // UUIDに変換する
        guard let peerID = UUID(uuidString: value) else {
            throw QRCodeScannerError.invalidValue
        }
        
        return peerID
    }
    
    private func onEvent(_ event: PeerTransferEvent) {
        switch event {
        case .dataReceived(let data):
            receivedData = data
            #if DEBUG
            print("受信: \(String(decoding: data, as: UTF8.self))")
            #endif
        case .resourceReceived(let fileURL, let name):
            print(fileURL, name)
        case .failure(let error):
            print(error)
        }
    }
}
