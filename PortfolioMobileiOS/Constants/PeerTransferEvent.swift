import Foundation

enum PeerTransferEvent: Sendable {
    case peerFound(TransferPeer)
    case peerLost(TransferPeer)
    case connectionStateChanged(peer: TransferPeer, state: PeerConnectionState)
    /// 応答時に使用する招待IDと、招待元の接続相手。
    case invitationReceived(id: UUID, peer: TransferPeer)
    case dataReceived(Data, from: TransferPeer)
    /// fileURLはdelegate終了前にアプリ管理下へ退避したファイル。
    /// 受信側は使用後に削除する。送信元のnameを保存先パスとして使用しない。
    case resourceReceived(fileURL: URL, name: String, from: TransferPeer)
    /// 開始後の探索・接続・受信エラーを通知する。peerがnilの場合は相手を特定できない。
    case failure(peer: TransferPeer?, error: any Error)
}
