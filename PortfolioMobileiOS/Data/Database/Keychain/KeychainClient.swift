import Foundation

protocol KeychainClient: Sendable {
    func save(_ data: Data, for key: KeychainKey, accessibility: KeychainAccessibility?) throws
    func load(for key: KeychainKey) throws -> Data
    func delete(for key: KeychainKey) throws
    func deleteAll() throws
    // MARK: - String
    func save(_ string: String, for key: KeychainKey) throws
    func load(for key: KeychainKey) throws -> String
    // MARK: - Codable
    func save<T: Codable>(_ object: T, for key: KeychainKey) throws
    func load<T: Codable>(forKey key: KeychainKey, as type: T.Type) throws -> T
}
