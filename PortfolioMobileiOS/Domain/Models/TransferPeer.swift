import Foundation

/// Multipeerの接続相手。idはQRコードと探索情報に共通して使用するUUID。
struct TransferPeer: Identifiable, Equatable, Sendable {
    let id: UUID
    let displayName: String
}
