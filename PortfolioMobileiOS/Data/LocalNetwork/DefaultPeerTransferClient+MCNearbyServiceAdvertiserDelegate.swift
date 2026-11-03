import Foundation
import MultipeerConnectivity

extension DefaultPeerTransferClient: MCNearbyServiceAdvertiserDelegate {
    /// 相手からの接続招待を受け取る。
    /// invitationHandlerは保持し、許可・拒否が決まった時点で一度だけ呼び出す。
    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        // 招待の保持と招待受信イベントの通知
        
    }

    /// 自端末の広告開始に失敗したことを受け取る。
    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didNotStartAdvertisingPeer error: any Error
    ) {
        // 広告エラーの通知
        let sourceID = ObjectIdentifier(advertiser)
        
        Task { @MainActor [weak self] in
            guard let self,
                  let current = self.advertiser,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            
            self.eventContinuation?.yield(
                .failure(peer: nil, error: error)
            )
        }
    }
}
