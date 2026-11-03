import Foundation
import MultipeerConnectivity

extension DefaultPeerTransferClient: MCNearbyServiceBrowserDelegate {
    /// 周辺端末の発見と、その端末が広告している識別情報を受け取る。
    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        // TODO: UUIDとの対応付け、探索相手の一覧更新、発見イベントの通知を実装する。
    }

    /// 発見済みの端末が探索対象から外れたことを受け取る。
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        // TODO: 探索相手の一覧更新と消失イベントの通知を実装する。
    }

    /// 周辺端末の探索開始に失敗したことを受け取る。
    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        didNotStartBrowsingForPeers error: any Error
    ) {
        // 探索エラーの通知
        let sourceID = ObjectIdentifier(browser)
        
        Task { @MainActor [weak self] in
            guard let self,
                  let current = self.browser,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            self.eventContinuation?.yield(
                .failure(peer: nil, error: error)
            )
        }
    }
}
