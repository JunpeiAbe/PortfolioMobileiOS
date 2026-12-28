import Foundation
import AVFoundation
import UIKit

@MainActor
protocol MultipeerConnectivityStore: Sendable {
    /// カメラのプレビューレイヤー
    var previewLayer: AVCaptureVideoPreviewLayer { get }
    /// 接続状態
    var connectionState: PeerConnectionState { get }
    /// 応答待ちの接続招待ID
    var pendingInvitationID: UUID? { get }
    /// 受信したデータ
    var receivedData: Data? { get }
    /// アドバタイズを開始し、QRコードを生成する
    func startAdvertising() async throws -> UIImage
    /// QRコードを読み取り、対象端末へ接続する
    func scanAndConnect() async throws
    /// 接続招待に応答する
    func respondToInvitation(id: UUID, accept: Bool) async throws
    /// 接続済みの相手へデータを送信する
    func sendData(_ data: Data) async throws
    /// アドバタイズ・探索・カメラを停止する
    func stopDiscovery() async
    /// 接続を切断する
    func disconnect()
}
