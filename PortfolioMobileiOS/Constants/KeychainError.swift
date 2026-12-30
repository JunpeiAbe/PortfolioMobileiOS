import Foundation

enum KeychainError: Error {
    case unableToSave(OSStatus)
    case unableToLoad(OSStatus)
    case multipleCertificatesFound
    case itemNotFound(OSStatus)
    case unableToUpdate(OSStatus)
    case unableToDelete(OSStatus)
    case unexpectedData
    case privateKeyAlreadyExists
    case unableToGeneratePrivateKey
    case multiplePrivateKeysFound
    case secureEnclaveUnavailable
    case unableToCreateAccessControl
    case incompatibleAccessibilityForSynchronization
    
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
        case .privateKeyAlreadyExists:
            return "指定されたタグの秘密鍵は既に存在します"
        case .unableToGeneratePrivateKey:
            return "秘密鍵の生成に失敗しました"
        case .multiplePrivateKeysFound:
            return "同一タグの秘密鍵が複数存在します"
        case .secureEnclaveUnavailable:
            return "Secure Enclaveを利用できません"
        case .unableToCreateAccessControl:
            return "アクセス制御の作成に失敗しました"
        case .incompatibleAccessibilityForSynchronization:
            return "指定されたアクセス制御レベルはiCloud同期に対応していません"
        }
    }
}
