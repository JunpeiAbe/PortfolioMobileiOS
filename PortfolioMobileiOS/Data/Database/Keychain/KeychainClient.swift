import Foundation

protocol KeychainClient: Sendable {
    func save(_ data: Data, for key: KeychainKey, accessibility: KeychainAccessibility?) throws
    func load(for key: KeychainKey) throws -> Data
    func delete(for key: KeychainKey) throws
    func deleteAll() throws
}

extension KeychainClient {
    // MARK: - String
    func save(_ string: String, for key: KeychainKey) throws {
        guard let data = string.data(using: .utf8) else {
            throw KeychainError.unexpectedData
        }
        try save(data, for: key, accessibility: nil)
    }
    
    func load(for key: KeychainKey) throws -> String {
        let data: Data = try load(for: key)
        guard let string = String(data: data, encoding: .utf8) else {
            throw KeychainError.unexpectedData
        }
        return string
    }
    
    // MARK: - Codable
    func save<T: Codable>(_ object: T, for key: KeychainKey) throws {
        let data = try JSONEncoder().encode(object)
        try save(data, for: key, accessibility: nil)
    }
    
    func load<T: Codable>(forKey key: KeychainKey, as type: T.Type) throws -> T {
        let data: Data = try load(for: key)
        return try JSONDecoder().decode(type, from: data)
    }
}
