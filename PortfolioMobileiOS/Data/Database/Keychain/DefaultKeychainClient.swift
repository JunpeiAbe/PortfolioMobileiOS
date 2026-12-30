import Foundation
import Security

struct DefaultKeychainClient: KeychainClient {
    private let serviceName: String
    private let defaultAccessibility: KeychainAccessibility
    
    
    init(
        serviceName: String = Bundle.main.bundleIdentifier ?? "keychain client",
        defaultAccessibility: KeychainAccessibility = .whenUnlockedThisDeviceOnly
    ) {
        self.serviceName = serviceName
        self.defaultAccessibility = defaultAccessibility
    }
    
    func save(_ data: Data, for key: KeychainKey, accessibility: KeychainAccessibility?) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue
        ]
        
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String:
                (accessibility ?? defaultAccessibility).rawValue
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
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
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
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key.rawValue
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
    
    func deleteAll() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
}

extension DefaultKeychainClient: BiometricKeychainClient {}
extension DefaultKeychainClient: CertificateKeychainClient {}
extension DefaultKeychainClient: PrivateKeychainClient {}
