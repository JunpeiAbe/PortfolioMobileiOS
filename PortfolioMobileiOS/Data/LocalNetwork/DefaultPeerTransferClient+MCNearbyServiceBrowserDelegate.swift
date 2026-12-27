import Foundation
import MultipeerConnectivity

extension DefaultPeerTransferClient: MCNearbyServiceBrowserDelegate {
    /// 周辺端末の発見と、その端末が広告している識別情報を受け取る。
    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        // 広告情報から相手のUUIDを取得する
        guard let value = info?["peerID"],
              let id = UUID(uuidString: value) else {
            return
        }
        
        let sourceID = ObjectIdentifier(browser)
        let peer = DiscoveredPeer(peerID: peerID)
        
        Task { @MainActor [weak self] in
            // 現在の探索による通知であることを確認する
            guard let self,
                  let current = self.browser,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            // 同じ相手の重複通知を防ぐ
            guard self.discoveredPeers[id] != peer.peerID else {
                return
            }
            
            self.discoveredPeers[id] = peer.peerID
            // 接続対象の端末であれば接続要求する
            self.inviteIfReady()
        }
    }

    /// 発見済みの端末が探索対象から外れたことを受け取る。
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        // 探索相手の一覧更新と消失イベント通知
        let sourceID = ObjectIdentifier(browser)
        let peer = DiscoveredPeer(peerID: peerID)
        Task { @MainActor [weak self] in
            guard let self,
                  let current = self.browser,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            // 探索対象から外れた端末IDを削除
            self.discoveredPeers = self.discoveredPeers.filter {
                $0.value != peer.peerID
            }
        }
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
            if !self.failPendingConnection(error) {
                self.onEvent?(.failure(error: error))
            }
        }
    }
}
