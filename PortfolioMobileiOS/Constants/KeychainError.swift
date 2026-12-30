import Foundation

enum KeychainError: Error {
    case unableToSave(OSStatus)
    case unableToLoad(OSStatus)
    case multipleCertificatesFound
    case itemNotFound(OSStatus)
    case unableToUpdate(OSStatus)
    case unableToDelete(OSStatus)
    case unexpectedData

    var localizedDescription: String {
        switch self {
        case .unableToSave(let status):
            return "Keychainへの保存に失敗しました (Status: \(status))"
        case .unableToLoad(let status):
            return "Keychainからの取得に失敗しました (Status: \(status))"
        case .multipleCertificatesFound:
            return "同一ラベルの証明書が複数存在します"
        case .itemNotFound(let status):
            return "アイテムが見つかりません (Status: \(status))"
        case .unableToUpdate(let status):
            return "更新に失敗しました (Status: \(status))"
        case .unableToDelete(let status):
            return "削除に失敗しました (Status: \(status))"
        case .unexpectedData:
            return "予期しないデータ形式です"
        }
    }
}
