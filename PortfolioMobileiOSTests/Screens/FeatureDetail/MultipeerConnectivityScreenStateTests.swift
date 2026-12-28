import Foundation
import MultipeerConnectivity
import Testing
@testable import PortfolioMobileiOS

@MainActor
@Suite("MultipeerConnectivityScreenState")
struct MultipeerConnectivityScreenStateTests {
    // QR表示側から、接続先のUUIDを指定して固定テキストを送信する。
    @Test func sendsTestMessageToConnectedPeer() async throws {
        let client = PeerTransferClientSpy()
        let state = MultipeerConnectivityScreenState(store: makeStore(client))
        let peerID = UUID()
        client.connectedPeerID = peerID
        client.connectionState = .connected

        #expect(state.canSend)
        state.sendButtonPressed()
        try await waitForTasks()

        #expect(client.sent.count == 1)
        let message = try #require(client.sent.first)
        #expect(message.peerID == peerID)
        #expect(message.mode == .reliable)
        #expect(message.data == Data("こんにちは、接続テストです。".utf8))

        client.connectionState = .notConnected
        #expect(!state.canSend)
    }

    // 未接続・接続中と、接続済みのカメラ側では送信操作を受け付けない。
    @Test func blocksSendingOutsideConnectedQRTab() async throws {
        let client = PeerTransferClientSpy()
        let state = MultipeerConnectivityScreenState(store: makeStore(client))
        #expect(!state.canSend)
        state.sendButtonPressed()
        client.connectionState = .connecting
        #expect(!state.canSend)
        state.sendButtonPressed()

        client.connectionState = .notConnected
        state.onTabSelected(selection: .camera)
        state.tasks.cancel(id: .discovery)
        client.connectedPeerID = UUID()
        client.connectionState = .connected
        #expect(!state.canSend)
        state.sendButtonPressed()
        try await waitForTasks()
        #expect(client.sent.isEmpty)
    }

    // 送信直前に相手が切断された場合はClientへデータを渡さない。
    @Test func rejectsMissingDestination() async {
        let client = PeerTransferClientSpy()
        let store = makeStore(client)
        await #expect(throws: PeerTransferError.notConnected) {
            try await store.sendData(Data([1]))
        }
        #expect(client.sent.isEmpty)
    }

    private func makeStore(_ client: PeerTransferClientSpy) -> DefaultMultipeerConnectivityStore {
        DefaultMultipeerConnectivityStore(
            qrCodeGenerator: QRCodeGenerator(),
            qrCodeScannerClient: DefaultQRCodeScannerClient(),
            peerTransferClient: client
        )
    }
}

@MainActor
private final class PeerTransferClientSpy: PeerTransferClient {
    var connectionState: PeerConnectionState = .notConnected
    var connectedPeerID: UUID?
    var discoveredPeers: [UUID: MCPeerID] = [:]
    var pendingInvitation: PendingInvitation?
    var onEvent: ((PeerTransferEvent) -> Void)?
    var sent: [(data: Data, peerID: UUID, mode: MCSessionSendDataMode)] = []

    func sendData(_ data: Data, to peerID: UUID, mode: MCSessionSendDataMode) async throws {
        sent.append((data, peerID, mode))
    }

    func startAdvertising(id: UUID) async throws {}
    func stopAdvertising() {}
    func startBrowsing(id: UUID) async throws {}
    func stopBrowsing() {}
    func connect(id: UUID) async throws {}
    func disconnect() {}
    func respondToInvitation(id: UUID, accept: Bool) async throws {}
    func sendResource(at fileURL: URL, withName name: String, to peerID: UUID) async throws {}
}
