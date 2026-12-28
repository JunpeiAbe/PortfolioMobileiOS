import Foundation
import UIKit
import AVFoundation

@MainActor
@Observable
final class MultipeerConnectivityScreenState: ScreenTaskOwner {
    enum TaskID: Hashable, Sendable {
        case discovery
        case sendData
    }

    enum SelectableTab: Hashable {
        case qr
        case camera
    }
    
    let tasks = TaskContainer<TaskID>()
    private let store: any MultipeerConnectivityStore
    
    var loadingState: LoadingState = .idle
    /// 選択中のタブ
    private(set) var selectedTab: SelectableTab = .qr
    /// 表示するQRコード画像
    private(set) var qrCodeImage: UIImage?
    /// エラーメッセージ
    private(set) var errorMessage: String?
    /// 接続招待アラートの表示状態
    var isInvitationPresented = false
    /// カメラのプレビューレイヤー
    var previewLayer: AVCaptureVideoPreviewLayer {
        store.previewLayer
    }
    /// 接続状態
    var connectionState: PeerConnectionState {
        store.connectionState
    }
    /// QRコードを表示する端末から接続後に送信できる。
    var canSend: Bool {
        selectedTab == .qr && connectionState == .connected
    }
    /// 応答待ちの接続招待ID
    var pendingInvitationID: UUID? {
        store.pendingInvitationID
    }
    /// 受信データ
    var receivedData: Data? {
        store.receivedData
    }
    
    init(store: any MultipeerConnectivityStore) {
        self.store = store
    }
    
    func onAppear() {
        startAdvertisingOrScanning()
    }
    
    func onDisappear() {
        qrCodeImage = nil
        errorMessage = nil
        tasks.cancelAll()
        // 画面が破棄されても停止と切断は最後まで実行する。
        Task { [store] in
            await store.stopDiscovery()
            store.disconnect()
        }
    }
    
    func onTabSelected(selection: SelectableTab) {
        guard selectedTab != selection, loadingState == .idle, connectionState == .notConnected else { return }
        selectedTab = selection
        startAdvertisingOrScanning()
    }
    
    /// 接続招待に応答する
    func respondToInvitation(id: UUID, accept: Bool) async {
        guard selectedTab == .qr, !Task.isCancelled else { return }

        do {
            try await store.respondToInvitation(id: id, accept: accept)

            errorMessage = nil
        } catch PeerInvitationError.invalidInvitation {
            return
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "接続招待に応答できませんでした。"
        }
    }
    
    func sendButtonPressed() {
        guard canSend else { return }

        tasks.run(id: .sendData) { [store] in
            let data = Data("こんにちは、接続テストです。".utf8)
            try await store.sendData(data)
        } onError: { error in
            print("送信失敗: \(error)")
        }
    }

    /// 接続を切断する
    func disconnect() {
        guard connectionState == .connected else {
            return
        }

        store.disconnect()

        qrCodeImage = nil
        errorMessage = nil
    }
    
    private func startAdvertisingOrScanning() {
        qrCodeImage = nil
        errorMessage = nil
        tasks.run(id: .discovery) { [weak self, store, tab = selectedTab] in
            switch tab {
            case .qr:
                let image = try await Task.withCancellationCheck {
                    try await store.startAdvertising()
                }
                self?.qrCodeImage = image
            case .camera:
                while !Task.isCancelled {
                    do {
                        try await store.scanAndConnect()
                        return
                    } catch QRCodeScannerError.invalidValue {
                        continue
                    }
                }
                
            }
        } onError: { error in
            print(error)
        }
    }
}
