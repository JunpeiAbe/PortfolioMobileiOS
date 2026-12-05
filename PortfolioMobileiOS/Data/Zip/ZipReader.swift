import Foundation
import zlib

protocol ZipReader: Sendable {
    var data: Data { get set }
    func contents(of entry: Entry) throws -> Data
}

struct Entry {
    let name: String
    let components: [String]
    let isDirectory: Bool
    let method: Int
    let checksum: UInt32
    let uncompressedSize: Int
    let dataOffset: Int
    let compressedSize: Int
}
