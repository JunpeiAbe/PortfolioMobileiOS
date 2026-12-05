import Foundation

struct DefaultZipArchiveClient: ZipArchiveClient {
    
    @concurrent
    func createArchive(from fileURL: URL, to archiveURL: URL) async throws {
        guard fileURL.isFileURL, archiveURL.isFileURL else {
            throw ArchiveCreationError.invalidFileURL
        }
        let values = try fileURL.resourceValues(forKeys: [ .isRegularFileKey])
        guard let isRegularFile = values.isRegularFile, isRegularFile else {
            throw ArchiveCreationError.sourceIsNotRegularFile
        }
        
        let fileManager: FileManager = .default
        let stagingURL: URL = archiveURL.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: stagingURL) }
        
        try withTemporaryArchive(
            fileName: fileURL.lastPathComponent,
            writeEntry: { entryURL in
                try fileManager.copyItem(at: fileURL, to: entryURL)
            },
            useArchive: { temporaryArchiveURL in
                try fileManager.copyItem(at: temporaryArchiveURL, to: stagingURL)
            }
        )
        
        // 完成したZipを指定先に移動する。同名ファイルがあればエラーになる。
        try fileManager.moveItem(at: stagingURL, to: archiveURL)
    }
    
    @concurrent
    func createArchive(from data: Data, fileName: String) async throws -> Data {
        try withTemporaryArchive(
            fileName: fileName,
            writeEntry: { entryURL in
                try data.write(to: entryURL)
            },
            useArchive: { temporaryArchiveURL in
                try Data(contentsOf: temporaryArchiveURL)
            }
        )
    }
    
    @concurrent
    func extractArchive(at archiveURL: URL, to directoryURL: URL) async throws {
        guard archiveURL.isFileURL, directoryURL.isFileURL else {
            throw ZipReadError.invalidURL
        }
        let zip = try DefaultZipReader(data: Data(contentsOf: archiveURL))
        let fileManager: FileManager = .default
        let stagingURL: URL = directoryURL.deletingLastPathComponent()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: stagingURL) }
        
        for entry in zip.entries {
            try Task.checkCancellation()
            
            let targetURL = entry.components.reduce(stagingURL) { url, components in
                url.appendingPathComponent(components)
            }
            
            if entry.isDirectory {
                try fileManager.createDirectory(at: targetURL, withIntermediateDirectories: true)
            } else {
                try fileManager.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try zip.contents(of: entry).write(to: targetURL, options: .withoutOverwriting)
            }
        }
        
        try Task.checkCancellation()
        try fileManager.moveItem(at: stagingURL, to: directoryURL)
    }
    
    func extractEntry(named fileName: String, from archiveData: Data) async throws -> Data {
        let zip = try DefaultZipReader(data: archiveData)
        guard let entry = zip.entries.first(where: { !$0.isDirectory && $0.name == fileName }) else {
            throw ZipReadError.entryNotFound(fileName)
        }
        return try zip.contents(of: entry)
    }
}

extension DefaultZipArchiveClient {
    private func withTemporaryArchive<Value>(
        fileName: String,
        writeEntry: (URL) throws -> Void,
        useArchive: (URL) throws -> Value
    ) throws -> Value {
        /// スラッシュ(/), バックスラッシュ(\\), null文字(u{0000})
        let invalidChracters = CharacterSet(charactersIn: "/\\\u{0000}")
        guard !fileName.isEmpty, fileName != ".", fileName != "..",
              fileName.rangeOfCharacter(from: invalidChracters) == nil else {
            throw ArchiveCreationError.invalidFileName
        }
        let fileManager: FileManager = .default
        let directoryURL: URL = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: directoryURL) }
        // Zipに入れる元ファイルの書き込み先URLを返す
        try writeEntry(directoryURL.appendingPathComponent(fileName, isDirectory: false))
        
        let coordinator: NSFileCoordinator = .init(filePresenter: nil)
        var coordinatorError: NSError?
        var result: Result<Value, Error>?
        coordinator
            .coordinate(
                readingItemAt: directoryURL,
                options: .forUploading,
                error: &coordinatorError
            ) { temporaryArchiveURL in
                result = Result {
                    // 作成済みの一時ZipファイルのURLを返す
                    try useArchive(temporaryArchiveURL)
                }
            }
        
        if let coordinatorError {
            throw coordinatorError
        }
        
        guard let result else {
            throw ArchiveCreationError.missingArchive
        }
        return try result.get()
    }
}
