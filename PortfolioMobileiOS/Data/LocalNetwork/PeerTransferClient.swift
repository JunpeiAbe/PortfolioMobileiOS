import Foundation
import MultipeerConnectivity

/// UUIDを探索情報と対応付け、Multipeerによる接続・データ送受信を提供する。
@MainActor
protocol PeerTransferClient: AnyObject, Sendable {
    /// イベントを受信するためのストリーム
    var events: AsyncStream<PeerTransferEvent> { get }
    /// イベントをストリームへ通知するための継続。
    var eventContinuation: AsyncStream<PeerTransferEvent>.Continuation { get }
    /// 広告の開始
    func startAdvertising(id: UUID) async throws
    /// 広告の停止
    func stopAdvertising()
    /// 探索の開始
    func startBrowsing(id: UUID) async throws
    /// 探索の停止
    func stopBrowsing()
    /// 探索済みのUUIDに対応する相手を招待し、接続成立まで待つ。
    func connect(id: UUID) async throws
    /// 全接続を切断し、進行中の転送を中止する。広告と探索は継続する。
    func disconnect()
    /// invitationReceivedで通知された招待を許可
    func respondToInvitation(id: UUID) async throws
    /// 接続済みの相手へデータを送信する。
    func sendData(_ data: Data, to peerID: UUID, mode: MCSessionSendDataMode) async throws
    /// 接続済みの相手へローカルファイルを送信し、転送完了まで待つ。
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws
}
