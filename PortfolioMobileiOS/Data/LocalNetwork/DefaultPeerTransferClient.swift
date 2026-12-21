import Foundation
import MultipeerConnectivity

@MainActor
final class DefaultPeerTransferClient: NSObject, PeerTransferClient {
    /// アプリの通信サービスを識別する名前
    private let serviceType = "portfolio-file"
    /// 接続状態とデータ・ファイルの送受信を管理する
    var session: MCSession?
    /// 自端末を周囲へ知らせ、接続招待を受け付ける
    var advertiser: MCNearbyServiceAdvertiser?
    /// 周囲で広告している端末を探す
    var browser: MCNearbyServiceBrowser?
    /// イベントを受信するためのストリーム
    var events: AsyncStream<PeerTransferEvent>
    /// イベントをストリームへ通知するための継続。
    var eventContinuation: AsyncStream<PeerTransferEvent>.Continuation
    
    var discoveredPeers: [UUID: MCPeerID] = [:]
    
    var pendingInvitation: PendingInvitation?
    
    override init() {
        let stream = AsyncStream<PeerTransferEvent>.makeStream()
        self.events = stream.stream
        self.eventContinuation = stream.continuation
        super.init()
    }
    
    deinit {
        eventContinuation.finish()
    }
    
    func startAdvertising(id: UUID) async throws {
        stopAdvertising()
        // 自端末のMultipeer上の識別子を作る。
        let peerID = MCPeerID(displayName: id.uuidString)
        // 自端末のUUIDを表示名を探索相手へ知らせる。
        let advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: [
                "peerID": id.uuidString,
            ],
            serviceType: serviceType
        )
        advertiser.delegate = self
        self.advertiser = advertiser
        advertiser.startAdvertisingPeer()
    }

    func stopAdvertising() {
        advertiser?.stopAdvertisingPeer()
        advertiser?.delegate = nil
        advertiser = nil
        // 応答待ちの招待を拒否する
        let invitation = pendingInvitation
        pendingInvitation = nil
        invitation?.handler(false, nil)
    }
    
    func startBrowsing(id: UUID) async throws {
        stopBrowsing()
        let peerID = MCPeerID(displayName: id.uuidString)
        // IDを広告している端末を探す。
        let browser = MCNearbyServiceBrowser(
            peer: peerID,
            serviceType: serviceType
        )
        browser.delegate = self
        self.browser = browser
        browser.startBrowsingForPeers()
    }
    
    func stopBrowsing() {
        browser?.stopBrowsingForPeers()
        browser?.delegate = nil
        browser = nil
    }
    
    /// UUIDに対応する探索済みの相手へ接続する。
    func connect(id: UUID) async throws {
        guard session == nil else {
            throw PeerTransferError.sessionInUse
        }
        // 探索済みの接続相手を取得する
        guard let browser,
              let peerID = discoveredPeers[id] else {
            throw PeerTransferError.peerNotFound
        }
        // 自端末の識別子でセッションを生成する
        let session = MCSession(
            peer: browser.myPeerID,
            securityIdentity: nil,
            encryptionPreference: .required
        )
        session.delegate = self
        self.session = session
        browser.invitePeer(
            peerID,
            to: session,
            withContext: nil,
            timeout: 30
        )
    }
    
    /// 受信した接続招待を許可・拒否する。
    func respondToInvitation(id: UUID) async throws {
        // 対応する招待を取得する
        guard let invitation = pendingInvitation,
              invitation.id == id else {
            throw PeerInvitationError.invalidInvitation
        }
        pendingInvitation = nil
        
        guard let advertiser,
              session == nil else {
            invitation.handler(false, nil)
            throw PeerInvitationError.cannotAccept
        }
        
        // 接続と送受信を管理するセッションをつくる
        let session = MCSession(
            peer: advertiser.myPeerID,
            securityIdentity: nil,
            encryptionPreference: .required
        )
        session.delegate = self
        self.session = session
        // 接続招待を許可する
        invitation.handler(true, session)
    }
    
    func disconnect() {
        guard let session else {
            return
        }
        session.disconnect()
        session.delegate = nil
        self.session = nil
        // 切断を通知する
        self.eventContinuation.yield(
            .connectionStateChanged(state: .notConnected)
        )
    }

    /// 接続済みの相手へデータを送信する。
    func sendData(
        _ data: Data,
        to peerID: UUID,
        mode: MCSessionSendDataMode
    ) async throws {
        // 接続済みの相手を取得する
        guard let session,
              let destination = session.connectedPeers.first(where: {
                  UUID(uuidString: $0.displayName) == peerID
              }) else {
            throw PeerTransferError.notConnected
        }
        try session.send(
            data,
            toPeers: [destination],
            with: mode
        )
    }

    /// 接続済みの相手へファイルを送信し、転送完了を待つ。
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws {
        // TODO: リソース送信処理を実装する。
    }
}
