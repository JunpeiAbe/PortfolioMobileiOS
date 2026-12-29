import Security

protocol PrivateKeychainClient: Sendable {
    func generateAndSavePrivateKey(tag: String) throws -> SecKey
    func loadPrivateKey(tag: String) throws -> SecKey
    func deletePrivateKey(tag: String) throws
}
