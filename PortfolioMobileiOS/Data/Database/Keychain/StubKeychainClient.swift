import Foundation

struct StubKeychainClient: KeychainClient {
    func save(_ data: Data, for key: KeychainKey, accessibility: KeychainAccessibility?) throws {}
    func load(for key: KeychainKey) throws -> Data { return Data() }
    func update(_ data: Data, forKey key: String) throws {}
    func delete(for key: KeychainKey) throws {}
    func deleteAll() throws {}
    func load(for key: KeychainKey) throws -> String { return String() }
    func save<T>(_ object: T, for key: KeychainKey) throws where T : Decodable, T : Encodable {}
    func load<T>(forKey key: KeychainKey, as type: T.Type) throws -> T where T : Decodable, T : Encodable { return T.self as! T }
}
