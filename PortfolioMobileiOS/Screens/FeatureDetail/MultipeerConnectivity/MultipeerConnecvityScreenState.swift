import Foundation
import UIKit
import AVFoundation

@MainActor
@Observable
final class MultipeerConnectivityScreenState {
    enum SelectableTab: Hashable {
        case qr
        case camera
    }
    
    private let store: any MultipeerConnectivityStore
    
    var loadingState: LoadingState = .idle
    /// 選択中のタブ
    private(set) var selectedTab: SelectableTab = .qr
    /// 表示するQRコード画像
    private(set) var qrCodeImage: UIImage?
    /// エラーメッセージ
    private(set) var errorMessage: String?
    /// カメラのプレビューレイヤー
    var previewLayer: AVCaptureVideoPreviewLayer {
        store.previewLayer
    }
    /// 接続状態
    var connectionState: PeerConnectionState {
        store.connectionState
    }
    /// 応答待ちの接続招待ID
    var pendingInvitationID: UUID? {
        store.pendingInvitationID
    }
    /// 受信データ
    var receivedData: Data? {
        store.receivedData
    }
    /// 現在実行中のTask
    @ObservationIgnored
    private var task: Task<Void, Never>?
    
    init(store: any MultipeerConnectivityStore) {
        self.store = store
    }
    
    func onAppear() {
        startAdvertisingOrScanning()
    }
    
    func onDisappear() {
        qrCodeImage = nil
        errorMessage = nil
        task?.cancel()
        task = Task { [store] in
            await store.stopDiscovery()
            store.disconnect()
        }
    }
    
    func onTabSelected(selection: SelectableTab) {
        guard selectedTab != selection, loadingState == .idle, connectionState == .notConnected else { return }
        selectedTab = selection
        task?.cancel()
        startAdvertisingOrScanning()
    }
    
    /// 接続招待に応答する
    func respondToInvitation(id: UUID, accept: Bool) async {
        guard selectedTab == .qr, !Task.isCancelled else {
            return
        }

        do {
            try await store.respondToInvitation(id: id, accept: accept)

            errorMessage = nil

            // 接続を許可した場合はQRコードを破棄する
            if accept {
                qrCodeImage = nil
            }
        } catch PeerInvitationError.invalidInvitation {
            return
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "接続招待に応答できませんでした。"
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
        task = Task { [weak self, store, tab = selectedTab] in
            guard !Task.isCancelled else { return }
            do {
                switch tab {
                case .qr:
                    let image = try await store.startAdvertising()
                    try Task.checkCancellation()
                    self?.qrCodeImage = image
                case .camera:
                    try await store.scanAndConnect()
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                print(error)
            }
        }
    }
}
