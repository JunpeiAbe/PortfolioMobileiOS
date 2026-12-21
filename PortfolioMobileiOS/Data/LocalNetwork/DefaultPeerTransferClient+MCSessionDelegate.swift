import Foundation
import MultipeerConnectivity

extension DefaultPeerTransferClient: MCSessionDelegate {
    /// 相手の接続状態の変化を受け取る。
    nonisolated func session(
        _ session: MCSession,
        peer peerID: MCPeerID,
        didChange state: MCSessionState
    ) {
        let sourceID = ObjectIdentifier(session)
        Task { @MainActor [weak self] in
            guard let current = self?.session,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            let connectionState: PeerConnectionState
            switch state {
            case .notConnected:
                connectionState = .notConnected
            case .connecting:
                connectionState = .connecting
            case .connected:
                connectionState = .connected
            @unknown default:
                return
            }
            self?.eventContinuation.yield(
                .connectionStateChanged(state: connectionState)
            )
        }
    }

    /// 相手から送信されたデータを受け取る。
    nonisolated func session(
        _ session: MCSession,
        didReceive data: Data,
        fromPeer peerID: MCPeerID
    ) {
        let sourceID = ObjectIdentifier(session)
        Task { @MainActor [weak self] in
            // 現在のセッションからの通知であることを確認する
            guard let self,
                  let current = self.session,
                  ObjectIdentifier(current) == sourceID else {
                return
            }
            // データ受信イベントを通知する
            self.eventContinuation.yield(
                .dataReceived(data)
            )
        }
    }

    /// バイトストリームの受信を受け取る。データ・リソース送信とは別の必須delegate。
    nonisolated func session(
        _ session: MCSession,
        didReceive stream: InputStream,
        withName streamName: String,
        fromPeer peerID: MCPeerID
    ) {
        // TODO: バイトストリームの受け入れ方針を実装する。
    }

    /// リソースの受信開始と進捗オブジェクトを受け取る。
    nonisolated func session(
        _ session: MCSession,
        didStartReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        with progress: Progress
    ) {
        // TODO: リソース受信の開始処理を実装する。
    }

    /// リソースの受信完了または失敗を受け取る。
    /// 成功時は、このメソッドを抜ける前に一時ファイルをアプリ管理下へ退避する。
    nonisolated func session(
        _ session: MCSession,
        didFinishReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        at localURL: URL?,
        withError error: (any Error)?
    ) {
        // TODO: 受信ファイルの退避と、受信結果・エラーの通知を実装する。
    }
}
