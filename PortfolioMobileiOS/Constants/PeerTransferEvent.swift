import Foundation

enum PeerTransferEvent: Sendable {
    /// データ受信
    case dataReceived(Data)
    /// ファイル受信
    case resourceReceived(fileURL: URL, name: String)
    /// 非同期処理で発生したエラー
    case failure(error: any Error)
}
