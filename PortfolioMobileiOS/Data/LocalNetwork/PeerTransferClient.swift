import Foundation

/// UUIDを探索情報と対応付け、Multipeerによる接続・データ送受信を提供する。
/// UI向けの操作受付はMainActor、通信処理とdelegateは実装側で実行領域を管理する。
@MainActor
protocol PeerTransferClient: AnyObject, Sendable {
    var discoveredPeers: [TransferPeer] { get }
    var connectedPeers: [TransferPeer] { get }

    /// 自端末の広告と周辺端末の探索を開始し、単一の受信者向けイベントストリームを返す。
    /// localPeer.idにはQRに表示するUUIDを指定する。UUIDは接続先の識別に使用し、認証は保証しない。
    /// 開始済みの場合は既存の接続・転送・ストリームを終了して開始し直す。
    /// 開始失敗はthrowし、開始後のエラーはfailureイベントで通知する。
    /// ストリームの受信キャンセルでも停止する。breakによる受信終了時は明示的にstop()を呼ぶ。
    func start(localPeer: TransferPeer) async throws -> AsyncStream<PeerTransferEvent>

    /// 広告・探索・転送を停止し、全接続の切断とイベントストリームの終了を待つ。
    /// 未開始・停止済みの場合は何もしない。
    func stop() async

    /// 探索済みのUUIDに対応する相手を招待し、接続成立まで待つ。
    /// 未発見・拒否・タイムアウト・キャンセルなどはthrowする。
    /// 呼び出し元でQRから取得したUUIDとdiscoveredPeersのidを照合して使用する。
    func connect(to peerID: UUID) async throws

    /// invitationReceivedで通知された招待を許可・拒否する。
    /// 無効・期限切れの招待IDはthrowする。許可後の接続状態はイベントで通知する。
    func respondToInvitation(id: UUID, accept: Bool) async throws

    /// 全接続を切断し、進行中の転送を中止する。広告と探索は継続する。
    func disconnect() async

    /// 接続済みの相手へメモリ上のデータを送信する。
    /// 正常終了は送信処理への受け付けを表し、受信アプリでの処理完了を保証しない。
    func sendData(
        _ data: Data,
        to peerID: UUID,
        mode: PeerDataDeliveryMode
    ) async throws

    /// 接続済みの相手へローカルファイルを送信し、転送完了まで待つ。
    /// fileURLは読み取り可能なファイルURLとし、完了まで元ファイルを保持する。
    /// nameは受信側へ通知するリソース名。失敗はthrowし、Taskのキャンセルでは転送を中止する。
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws
}
