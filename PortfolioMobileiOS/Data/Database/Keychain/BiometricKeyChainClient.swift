import Foundation
import LocalAuthentication

protocol BiometricKeychainClient: Sendable {
    func saveWithBiometric(_ data: Data, for key: KeychainKey) throws
    func loadWithBiometric(for key: KeychainKey, reason: String) async throws -> Data
}

extension BiometricKeychainClient {
    func saveWithBiometric(_ data: Data, for key: KeychainKey) throws {
        let context = LAContext()
        // 生体認証が利用可能か確認
        guard context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: nil
        ) else {
            throw KeychainError.unableToSave(errSecNotAvailable)
        }
        // AccessControlListの作成
        guard let accessControl = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .biometryCurrentSet,
            nil
        ) else {
            throw KeychainError.unableToSave(errSecInternalError)
        }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key.rawValue,
            kSecValueData as String: data,
            kSecAttrAccessControl as String: accessControl,
            kSecUseAuthenticationContext as String: context
        ]
        
        SecItemDelete(query as CFDictionary)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unableToSave(status)
        }
    }
    
    func loadWithBiometric(for key: KeychainKey, reason: String) async throws -> Data {
        let context = LAContext()
        context.localizedReason = reason
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecUseAuthenticationContext as String: context
        ]
        return try await withCheckedThrowingContinuation { continuation in
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            
            if status == errSecSuccess, let data = result as? Data {
                continuation.resume(returning: data)
            } else {
                continuation.resume(throwing: KeychainError.itemNotFound(status))
            }
        }
    }
}
