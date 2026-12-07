import Foundation
import Testing
@testable import PortfolioMobileiOS

struct DefaultZipArchiveClientTests {
    /// 指定したURLのファイルをZip化して指定先に保存する
    @Test
    func createArchiveSuccess() async throws {
        // 準備
        let fileManager: FileManager = .default
        let directoryURL: URL = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directoryURL) }
        let fileURL: URL = directoryURL.appendingPathComponent("report.txt")
        let archiveURL: URL = directoryURL.appendingPathComponent("report.zip")
        print(archiveURL.path())
        try Data("ZIP test".utf8).write(to: fileURL)
        let client: DefaultZipArchiveClient = .init()
        // 実行
        try await client.createArchive(from: fileURL, to: archiveURL)
        // 確認
        #expect(fileManager.fileExists(atPath: archiveURL.path()))
    }
    
    /// 指定したURLが不正によりZip化失敗
    @Test(arguments: [true, false])
    func createArchiveThrowingInvalidFileURL(sourceIsInvalid: Bool) async throws {
        let client: DefaultZipArchiveClient = .init()
        let invalidURL: URL = try #require(URL(string: "https://example.com/report"))
        let directoryURL: URL = FileManager.default.temporaryDirectory
        let fileURL: URL = sourceIsInvalid
        ? invalidURL
        : directoryURL.appendingPathComponent("report.txt")
        let archiveURL: URL = sourceIsInvalid
        ? directoryURL.appendingPathComponent("report.zip")
        : invalidURL
        
        await #expect(throws: ArchiveCreationError.invalidFileURL) {
            try await client.createArchive(from: fileURL, to: archiveURL)
        }
    }
    
    /// 指定したURLがファイルでない(ディレクトリ)場合にZip化失敗
    @Test
    func createArchiveThrowingSourceIsNotRegularFile() async throws {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        
        let sourceURL = directoryURL.appendingPathComponent("source", isDirectory: true)
        print(sourceURL)
        let archiveURL = directoryURL.appendingPathComponent("report.zip")
        
        try fileManager.createDirectory(at: sourceURL, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directoryURL) }
        
        await #expect(throws: ArchiveCreationError.sourceIsNotRegularFile) {
            try await DefaultZipArchiveClient().createArchive(from: sourceURL, to: archiveURL)
        }
    }
    
    /// すでに同名のファイルがZipファイルの格納先にある場合にZip化失敗
    @Test
    func createArchiveThrowsWhenDestinationAlreadyExists() async throws {
        let fileManager = FileManager.default
        let directoryURL = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: false)
        defer { try? fileManager.removeItem(at: directoryURL) }
        
        let fileURL = directoryURL.appendingPathComponent("report.txt")
        let archiveURL = directoryURL.appendingPathComponent("report.zip")
        let existingData = Data("Existing file".utf8)
        try Data("ZIP test".utf8).write(to: fileURL)
        try existingData.write(to: archiveURL)
        let error = await #expect(throws: CocoaError.self) {
            try await DefaultZipArchiveClient().createArchive(from: fileURL, to: archiveURL)
        }
        
        #expect(error?.code == .fileWriteFileExists)
        // 既存データが上書きされていないことを確認
        let savedData = try Data(contentsOf: archiveURL)
            #expect(savedData == existingData)
        // 作業フォルダに残っている項目が、元ファイルの report.txt と既存の report.zip の2つだけであることを確認
        let remainingFiles = try fileManager.contentsOfDirectory(atPath: directoryURL.path)
            #expect(Set(remainingFiles) == Set(["report.txt", "report.zip"]))
    }
    
    /// 指定したデータをZip化してバイナリとして返却
    @Test
    func createArchiveReturnDataSuccess() async throws {
        let client = DefaultZipArchiveClient()
        let originalData = Data("ZIP test".utf8)
        let fileName = "report.txt"
        let zipData = try await client.createArchive(
            from: originalData,
            fileName: fileName
        )
        // Zip化したファイルのローカルファイルヘッダーの冒頭固定4バイト
        #expect(zipData.starts(with: [0x50, 0x4B, 0x03, 0x04]))
        
        // Zip化ファイルを解凍して元のデータと比較する
//        let extractedData = try await client.extractEntry(
//            named: fileName,
//            from: zipData
//        )
//        
//        #expect(extractedData == originalData)
    }
    
    /// 不正なファイル名を指定した場合にエラーを返すことを確認
    @Test
    func createArchiveThrowsInvalidFileNameWhenNameContainsSlash() async {
        await #expect(throws: ArchiveCreationError.invalidFileName) {
            _ = try await DefaultZipArchiveClient().createArchive(
                from: Data("ZIP test".utf8),
                fileName: "report/report.txt"
            )
        }
    }
}
