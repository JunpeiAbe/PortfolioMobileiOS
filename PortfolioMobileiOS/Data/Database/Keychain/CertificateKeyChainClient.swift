import Security

protocol CertificateKeychainClient: Sendable {
    func saveCertificate(_ certificate: SecCertificate, label: String) throws
    func loadCertificate(label: String) throws -> SecCertificate
    func deleteCertificate(label: String) throws
}

extension CertificateKeychainClient {
    func saveCertificate(_ certificate: SecCertificate, label: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecValueRef as String: certificate,
            kSecAttrLabel as String: label // 証明書を識別検索するためのラベル
        ]
        
        let status = SecItemAdd(query as CFDictionary, nil)
        
        guard status == errSecSuccess else {
            throw KeychainError.unableToSave(status)
        }
    }
    
    func loadCertificate(label: String) throws -> SecCertificate {
        // kSecAttrLabelでは証明書の一意性を保証できないため全件取得(kSecMatchLimitAll)を指定
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate, // 証明書を検索対象に指定
            kSecAttrLabel as String: label, // 保存時に指定したラベルで検索
            kSecReturnRef as String: true, // 証明書のオブジェクト参照を取得
            kSecMatchLimit as String: kSecMatchLimitAll // 検索条件に一致する全件を取得
        ]
        
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        if status == errSecItemNotFound {
            throw KeychainError.itemNotFound(status)
        }
        
        guard status == errSecSuccess else {
            throw KeychainError.unableToLoad(status)
        }
        
        guard let certificates = result as? [SecCertificate],
              let certificate = certificates.first else {
            throw KeychainError.unexpectedData
        }
        
        guard certificates.count == 1 else {
            throw KeychainError.multipleCertificatesFound
        }
        
        return certificate
    }
    
    func deleteCertificate(label: String) throws {
        let certificate: SecCertificate
        // 削除対象の証明書を取得
        do {
            certificate = try loadCertificate(label: label)
        } catch {
            // 既に削除されている場合は正常終了
            return
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassCertificate,
            kSecMatchItemList as String: [certificate]
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess ||
                status == errSecItemNotFound else {
            throw KeychainError.unableToDelete(status)
        }
    }
}
