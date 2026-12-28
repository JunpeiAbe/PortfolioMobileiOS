import Foundation
import MultipeerConnectivity

@MainActor
@Observable
final class DefaultPeerTransferClient: NSObject, PeerTransferClient {
    private enum TaskID: Hashable, Sendable {
        case connectionTimeout(UUID)
        case invitationTimeout
    }

    private let tasks = TaskContainer<TaskID>()
    /// アプリの通信サービスを識別する名前
    private let serviceType = "portfolio-file"
    // 接続状態
    var connectionState: PeerConnectionState = .notConnected
    /// 1対1の接続が成立している場合に送信先のUUIDを返す。
    var connectedPeerID: UUID? {
        guard connectionState == .connected,
              let peers = session?.connectedPeers,
              peers.count == 1,
              let peer = peers.first else {
            return nil
        }
        return UUID(uuidString: peer.displayName)
    }
    // 探索済みの端末UUID
    var discoveredPeers: [UUID: MCPeerID] = [:]
    /// 応答待ちの接続招待
    var pendingInvitation: PendingInvitation? {
        didSet {
            updateInvitationTimeout()
        }
    }
    // 転送イベント
    @ObservationIgnored
    var onEvent: ((PeerTransferEvent) -> Void)?
    /// 接続状態とデータ・ファイルの送受信を管理する
    @ObservationIgnored
    private(set) var session: MCSession?
    /// 自端末を周囲へ知らせ、接続招待を受け付ける
    @ObservationIgnored
    private(set) var advertiser: MCNearbyServiceAdvertiser?
    /// 周囲で広告している端末を探す
    @ObservationIgnored
    private(set) var browser: MCNearbyServiceBrowser?
    /// 接続待機中の処理
    @ObservationIgnored
    private var pendingConnection: (
        token: UUID,
        targetID: UUID,
        continuation: CheckedContinuation<Void, any Error>
    )?
    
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

        rejectPendingInvitation()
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
        failPendingConnection(CancellationError())
        browser?.stopBrowsingForPeers()
        browser?.delegate = nil
        browser = nil
        discoveredPeers.removeAll()
    }
    
    /// UUIDに対応する探索済みの相手へ接続する。
    func connect(id: UUID) async throws {
        try Task.checkCancellation()
        
        guard session == nil,
              pendingConnection == nil else {
            throw PeerTransferError.sessionInUse
        }
        // 探索済みの接続相手を取得する
        guard browser != nil else {
            throw PeerTransferError.peerNotFound
        }
        let token = UUID()
        // 前の接続の終了処理が次の接続の監視を止めないよう、接続ごとにIDを分ける。
        tasks.scheduleTimeout(id: .connectionTimeout(token), after: .seconds(30)) { [weak self] in
            guard let self, self.pendingConnection?.token == token else {
                return
            }
            let error: PeerTransferError = self.session == nil ? .peerNotFound : .notConnected
            self.failPendingConnection(error)
        }
        
        defer {
            tasks.cancel(id: .connectionTimeout(token))
        }
        
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pendingConnection = (token, id, continuation)
                if Task.isCancelled {
                    disconnect()
                    return
                }
                
                // 既に対象端末を発見していれば接続要求する
                inviteIfReady()
            }
        } onCancel: {
            Task { @MainActor in
                guard self.pendingConnection?.token == token else {
                    return
                }
                
                self.disconnect()
            }
        }
    }
    
    /// 待機中の接続処理を失敗として終了する
    @discardableResult
    func failPendingConnection(_ error: any Error) -> Bool {
        guard pendingConnection != nil else {
            return false
        }

        session?.disconnect()
        clearSession(error: error)

        return true
    }
    
    /// 受信した接続招待を許可・拒否する。
    func respondToInvitation(id: UUID, accept: Bool) async throws {
        // 対応する招待を取得する
        guard let invitation = pendingInvitation,
              invitation.id == id else {
            throw PeerInvitationError.invalidInvitation
        }
        
        pendingInvitation = nil
        
        // 招待を拒否する
        guard accept else {
            invitation.handler(false, nil)
            return
        }
        
        guard let advertiser,
              session == nil,
              pendingConnection == nil else {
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
        self.connectionState = .connecting
        // 接続招待を許可する
        invitation.handler(true, session)
    }
    
    func disconnect() {
        session?.disconnect()
        clearSession(error: CancellationError())
    }
    
    /// セッションを解放する
    func clearSession(error: any Error = PeerTransferError.notConnected) {
        session?.delegate = nil
        session = nil
        connectionState = .notConnected
        finishConnection(.failure(error))
    }
    
    /// 対象端末を発見済みの場合に接続を要求する
    func inviteIfReady() {
        guard let pendingConnection,
              session == nil,
              let browser,
              let peer = discoveredPeers[pendingConnection.targetID] else {
            return
        }

        let session = MCSession(
            peer: browser.myPeerID,
            securityIdentity: nil,
            encryptionPreference: .required
        )

        session.delegate = self

        self.session = session
        connectionState = .connecting

        browser.invitePeer(
            peer,
            to: session,
            withContext: nil,
            timeout: 30
        )
    }
    
    /// 接続待機処理を終了する
    func finishConnection(
        _ result: Result<Void, any Error>
    ) {
        guard let pending = pendingConnection else {
            return
        }

        pendingConnection = nil

        pending.continuation.resume(with: result)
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
    
    /// 接続招待のタイムアウト処理を更新する
    private func updateInvitationTimeout() {
        guard let id = pendingInvitation?.id else {
            tasks.cancel(id: .invitationTimeout)
            return
        }

        tasks.scheduleTimeout(id: .invitationTimeout, after: .seconds(30)) { [weak self] in
            // 現在も同じ招待の応答待ちであることを確認する
            guard let self,
                  self.pendingInvitation?.id == id else {
                return
            }

            self.rejectPendingInvitation()
        }
    }
    
    /// 応答待ちの接続招待を拒否する
    private func rejectPendingInvitation() {
        guard let invitation = pendingInvitation else {
            return
        }

        pendingInvitation = nil
        invitation.handler(false, nil)
    }
}
