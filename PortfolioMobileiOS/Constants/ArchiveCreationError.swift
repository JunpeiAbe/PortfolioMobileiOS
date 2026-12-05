import Foundation

enum ArchiveCreationError: Error {
    case invalidFileURL
    case sourceIsNotRegularFile
    case invalidFileName
    case missingArchive
}
