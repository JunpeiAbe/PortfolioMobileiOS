import Foundation
import MultipeerConnectivity

@MainActor
final class DefaultPeerTransferClient: NSObject, PeerTransferClient {
    private(set) var discoveredPeers: [TransferPeer] = []
    private(set) var connectedPeers: [TransferPeer] = []
    /// アプリの通信サービスを識別する名前
    private let serviceType = "portfolio-file"
    /// 接続状態とデータ・ファイルの送受信を管理する
    private var session: MCSession?
    /// 自端末を周囲へ知らせ、接続招待を受け付ける
    var advertiser: MCNearbyServiceAdvertiser?
    /// 周囲で広告している端末を探す
    var browser: MCNearbyServiceBrowser?
    /// イベントをストリームへ通知するための継続。
    var eventContinuation: AsyncStream<PeerTransferEvent>.Continuation?
    /// 古いストリームの終了処理と、現在の動作を区別するID。
    private var operationID: UUID?

    /// 自端末の広告と周辺端末の探索を開始する。
    func start(localPeer: TransferPeer) async throws -> AsyncStream<PeerTransferEvent> {
        try Task.checkCancellation()
        // 再開始の場合は以前の動作を終了する
        await stop()
        // QRコードと同じUUIDを使って、自端末のMultipeer上の識別子を作る。
        let peerID = MCPeerID(displayName: localPeer.id.uuidString)
        // 同じpeerIDを使って、接続と送受信を管理するセッションを作る。
        let session = MCSession(
            peer: peerID,
            securityIdentity: nil,
            encryptionPreference: .required
        )
        session.delegate = self
        // 次端末のUUIDを表示名を探索相手へ知らせる。
        let advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: [
                "id": localPeer.id.uuidString,
                "displayName": localPeer.displayName
            ],
            serviceType: serviceType
        )
        advertiser.delegate = self
        // 同じサービスを広告している端末を探す。
        let browser = MCNearbyServiceBrowser(
            peer: peerID,
            serviceType: serviceType
        )
        browser.delegate = self
        // start終了後も利用するため、プロパティに保持する。
        self.session = session
        self.advertiser = advertiser
        self.browser = browser
        let id = UUID()
        operationID = id
        // 接続状態や受信イベントを途中で落とさないよう、標準のバッファを使用する
        let (stream, continuation) = AsyncStream<PeerTransferEvent>.makeStream()
        eventContinuation = continuation
        continuation.onTermination = { [weak self] _ in
            // このクロージャの実行Actorは保証されないため、MainActorへ移動する。
            Task { @MainActor [weak self] in
                guard let self, self.operationID == id else { return }
                await self.stop()
            }
        }
        // 自端末を周囲へ知らせ、接続招待の受付を開始する
        advertiser.startAdvertisingPeer()
        // 同じサービスタイプを広告している周辺端末の探索を開始する
        browser.startBrowsingForPeers()
        return stream
    }

    /// 広告・探索・転送・接続・イベント通知を終了する。
    func stop() async {
        // finishによる終了通知が、新しい動作へ影響しないよう先に無効化する。
        operationID = nil
        
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        
        advertiser?.delegate = nil
        browser?.delegate = nil
        session?.delegate = nil
        
        session?.disconnect()
        
        advertiser = nil
        browser = nil
        session = nil
        
        discoveredPeers.removeAll()
        connectedPeers.removeAll()
        
        let previous = eventContinuation
        eventContinuation = nil
        previous?.finish()
    }

    /// UUIDに対応する探索済みの相手へ接続する。
    func connect(to peerID: UUID) async throws {
        // TODO: 接続処理を実装する。
    }

    /// 受信した接続招待を許可・拒否する。
    func respondToInvitation(id: UUID, accept: Bool) async throws {
        // TODO: 招待への応答処理を実装する。
    }

    /// 広告と探索を継続したまま、接続と進行中の転送を終了する。
    func disconnect() async {
        // TODO: 切断処理を実装する。
    }

    /// 接続済みの相手へデータを送信する。
    func sendData(
        _ data: Data,
        to peerID: UUID,
        mode: PeerDataDeliveryMode
    ) async throws {
        // TODO: データ送信処理を実装する。
    }

    /// 接続済みの相手へファイルを送信し、転送完了を待つ。
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws {
        // TODO: リソース送信処理を実装する。
    }
}
