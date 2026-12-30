import Foundation
import Security

struct DefaultKeychainClient: KeychainClient {
    private let serviceName: String
    private let defaultAccessibility: KeychainAccessibility
    private let accessGroup: String?
    private let isSynchronizable: Bool

    init(
        serviceName: String,
        defaultAccessibility: KeychainAccessibility? = nil,
        isSynchronizable: Bool = false
    ) {
        self.serviceName = serviceName
        self.defaultAccessibility = defaultAccessibility
            ?? (isSynchronizable ? .whenUnlocked : .whenUnlockedThisDeviceOnly)
        self.accessGroup = nil
        self.isSynchronizable = isSynchronizable
    }
    
    init(
        serviceName: String,
        defaultAccessibility: KeychainAccessibility? = nil,
        accessGroup: String,
        isSynchronizable: Bool = false
    ) {
        self.serviceName = serviceName
        self.defaultAccessibility = defaultAccessibility
            ?? (isSynchronizable ? .whenUnlocked : .whenUnlockedThisDeviceOnly)
        self.accessGroup = accessGroup
        self.isSynchronizable = isSynchronizable
    }
    
    func save(_ data: Data, for key: KeychainKey, accessibility: KeychainAccessibility?) throws {
        let accessibility = accessibility ?? defaultAccessibility
        guard !isSynchronizable || accessibility.supportsSynchronization else {
            throw KeychainError.incompatibleAccessibilityForSynchronization
        }

        let query = makeQuery(for: key)
        
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: accessibility.rawValue
        ]
        
        let status = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )
        
        switch status {
        case errSecSuccess:
            return
            
        case errSecItemNotFound:
            // Dictionaryを結合しまとめる
            let addQuery = query.merging(attributes) { _, new in new }
            
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            
            guard addStatus == errSecSuccess else {
                throw KeychainError.unableToSave(addStatus)
            }
            
        default:
            throw KeychainError.unableToUpdate(status)
        }
    }
    
    func load(for key: KeychainKey) throws -> Data {
        var query = makeQuery(for: key)
        
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess else {
            throw KeychainError.itemNotFound(status)
        }
        
        guard let data = result as? Data else {
            throw KeychainError.unexpectedData
        }
        
        return data
    }
    
    func delete(for key: KeychainKey) throws {
        let query = makeQuery(for: key)
        
        let status = SecItemDelete(query as CFDictionary)
        
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
    
    func deleteAll() throws {
        let query = makeQuery()
        
        let status = SecItemDelete(query as CFDictionary)
        
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
    
    private func makeQuery(for key: KeychainKey? = nil) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrSynchronizable as String: isSynchronizable
        ]
        if let key {
            query[kSecAttrAccount as String] = key.rawValue
        }
        
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        
        return query
    }
}

extension DefaultKeychainClient: BiometricKeychainClient {}
extension DefaultKeychainClient: CertificateKeychainClient {}
extension DefaultKeychainClient: PrivateKeychainClient {}
