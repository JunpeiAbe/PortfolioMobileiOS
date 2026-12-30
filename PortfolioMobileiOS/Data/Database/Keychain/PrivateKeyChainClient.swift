import Foundation
import Security

protocol PrivateKeychainClient: Sendable {
    func generateAndSavePrivateKey(tag: String) throws -> SecKey
    func loadPrivateKey(tag: String) throws -> SecKey
    func deletePrivateKey(tag: String) throws
}

extension PrivateKeychainClient {
    func generateAndSavePrivateKey(tag: String) throws -> SecKey {
        let applicationTag = Data(tag.utf8)
        // 既存の秘密鍵を確認
        let query: [String: Any] = makePrivateKeyQuery(tag: tag)
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        
        if status == errSecSuccess {
            throw KeychainError.privateKeyAlreadyExists
        }
        
        guard status == errSecItemNotFound else {
            throw KeychainError.unableToLoad(status)
        }
        // 秘密鍵の保存属性
        let privateKeyAttributes: [String: Any] = [
            kSecAttrIsPermanent as String: true, // 鍵の生成と保存を行う
            kSecAttrApplicationTag as String: applicationTag,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        // 鍵の生成属性
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, // 楕円曲線暗号の鍵を指定
            kSecAttrKeySizeInBits as String: 256, // 鍵サイズを指定
            kSecPrivateKeyAttrs as String: privateKeyAttributes // 秘密鍵固有の属性を指定
        ]
        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
            if let error {
                throw error.takeRetainedValue() as Error
            }
            throw KeychainError.unableToGeneratePrivateKey
        }
        return privateKey
    }
    
    func loadPrivateKey(tag: String) throws -> SecKey {
        var query: [String: Any] = makePrivateKeyQuery(tag: tag)
        query[kSecReturnRef as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecItemNotFound {
            throw KeychainError.itemNotFound(status)
        }
        
        guard status == errSecSuccess else {
            throw KeychainError.unableToLoad(status)
        }
        
        guard let privateKeys = result as? [SecKey],
              let privateKey = privateKeys.first else {
            throw KeychainError.unexpectedData
        }
        
        guard privateKeys.count == 1 else {
            throw KeychainError.multiplePrivateKeysFound
        }
        
        return privateKey
    }
    
    func deletePrivateKey(tag: String) throws {
        let privateKey: SecKey
        
        // 削除対象の秘密鍵を取得
        do {
            privateKey = try loadPrivateKey(tag: tag)
        } catch KeychainError.itemNotFound(_) {
            // 既に削除されている場合は正常終了
            return
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecMatchItemList as String: [privateKey]
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        
        guard status == errSecSuccess ||
                status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
    
    private func makePrivateKeyQuery(tag: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate, // 秘密鍵固有の属性を指定
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom, // 楕円曲線暗号の鍵を指定
            kSecAttrApplicationTag as String: Data(tag.utf8)
        ]
    }
}
