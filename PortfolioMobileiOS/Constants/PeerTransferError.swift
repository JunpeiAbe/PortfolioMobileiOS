import Foundation

enum PeerTransferError: Error {
    /// 接続対象が見つからない
    case peerNotFound
    /// セッションが使用中
    case sessionInUse
    /// 指定した相手と接続されていない
    case notConnected
}
