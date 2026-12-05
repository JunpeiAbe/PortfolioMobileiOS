import Foundation

enum ZipReadError: Error {
    case invalidURL
    case malformedZIP
    case unsupportedZIP
    case invalidPath
    case checksumMismatch
    case entryNotFound(String)
    case entryTooLarge
}
