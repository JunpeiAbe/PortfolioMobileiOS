import Foundation

/// 端末間で送受信するメッセージ
enum PeerMessage: Codable, Sendable {
    /// 接続要求
    case connectRequest(senderID: UUID, targetID: UUID)
    /// 接続許可
    case connectionAccepted
    /// 接続拒否
    case connectionRejected
    /// データ受信
    case data(payload: Data)
}
