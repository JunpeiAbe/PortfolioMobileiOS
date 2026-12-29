import Foundation

/// 端末の探索・接続・データ受信を提供する
@MainActor
protocol NetworkPeerTransferClient: AnyObject, Sendable {
    /// 接続状態
    var connectionState: PeerConnectionState { get }
    /// 接続先の端末UUID
    var connectedPeerID: UUID? { get }
    /// 応答待ちの接続招待ID
    var pendingInvitationID: UUID? { get }
    /// 転送イベント
    var onEvent: ((PeerTransferEvent) -> Void)? { get set }
    
    /// 自端末のUUIDを広告し、接続要求を待ち受ける。
    func startAdvertising(id: UUID) async throws
    /// 広告を停止する。
    func stopAdvertising()
    
    /// 自端末のUUIDを指定して探索を開始する。
    func startBrowsing(id: UUID) async throws
    /// 探索を停止する。成立済みの接続は維持する。
    func stopBrowsing()
    
    /// 指定した端末へ接続を要求し、接続成立まで待つ。
    func connect(id: UUID) async throws
    /// 接続招待に応答する。
    func respondToInvitation(id: UUID, accept: Bool) async throws
    /// 接続を切断する。
    func disconnect()
    
    /// 接続済みの相手へデータを送信する。
    func sendData(_ data: Data, to peerID: UUID) async throws
    /// 接続済みの相手へファイルを送信する。
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws
}
