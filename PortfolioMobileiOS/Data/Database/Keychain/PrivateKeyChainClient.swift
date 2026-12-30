import Foundation
import Security
import CryptoKit

protocol PrivateKeychainClient: Sendable {
    func generateAndSavePrivateKey(tag: String, protection: PrivateKeyProtection) throws -> SecKey
    func loadPrivateKey(tag: String) throws -> SecKey
    func deletePrivateKey(tag: String) throws
}

extension PrivateKeychainClient {
    func generateAndSavePrivateKey(tag: String, protection: PrivateKeyProtection) throws -> SecKey {
        // Secure Enclaveの利用可否を確認
        guard SecureEnclave.isAvailable else {
            throw KeychainError.secureEnclaveUnavailable
        }
        // 既存の秘密鍵を確認
        let query: [String: Any] = makePrivateKeyQuery(tag: tag)
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        
        if status == errSecSuccess {
            throw KeychainError.privateKeyAlreadyExists
        }
        
        guard status == errSecItemNotFound else {
            throw KeychainError.unableToLoad(status)
        }
        
        // 保護方式に応じた鍵生成属性を作成
        let attributes = try makePrivateKeyAttributes(
            tag: tag,
            protection: protection
        )
        
        // 秘密鍵の生成・保存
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
    
    /// 鍵生成属性の作成
    private func makePrivateKeyAttributes(
        tag: String,
        protection: PrivateKeyProtection
    ) throws -> [String: Any] {
        // 秘密鍵の共通保存属性
        var privateKeyAttributes: [String: Any] = [
            kSecAttrIsPermanent as String: true,
            kSecAttrApplicationTag as String: Data(tag.utf8)
        ]
        
        // 鍵の共通生成属性
        var attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256
        ]
        
        switch protection {
        case .keychain:
            privateKeyAttributes[kSecAttrAccessible as String] =
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            
        case .secureEnclave, .secureEnclaveWithBiometric:
            guard SecureEnclave.isAvailable else {
                throw KeychainError.secureEnclaveUnavailable
            }
            
            let accessControl = try makeAccessControl(
                requiresBiometric: protection == .secureEnclaveWithBiometric
            )
            
            privateKeyAttributes[kSecAttrAccessControl as String] =
            accessControl
            
            attributes[kSecAttrTokenID as String] =
            kSecAttrTokenIDSecureEnclave
        }
        
        attributes[kSecPrivateKeyAttrs as String] = privateKeyAttributes
        
        return attributes
    }
    
    /// アクセス制御の作成
    private func makeAccessControl(requiresBiometric: Bool) throws -> SecAccessControl {
        var flags: SecAccessControlCreateFlags = .privateKeyUsage
        
        if requiresBiometric {
            flags.insert(.biometryCurrentSet)
        }
        
        var error: Unmanaged<CFError>?
        
        guard let accessControl = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            flags,
            &error
        ) else {
            if let error {
                throw error.takeRetainedValue() as Error
            }
            throw KeychainError.unableToCreateAccessControl
        }
        return accessControl
    }
}
