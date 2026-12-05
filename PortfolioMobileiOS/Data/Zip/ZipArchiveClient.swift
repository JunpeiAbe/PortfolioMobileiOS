import Foundation

protocol ZipArchiveClient: Sendable {
    /// 指定したファイルから指定したパスにZipファイルを作成する
    func createArchive(from fileURL: URL, to archiveURL: URL) async throws
    /// データをZip内の1ファイルとして格納し、ZIP のバイト列を返す。
    func createArchive(from data: Data, fileName: String) async throws -> Data
    /// Zipファイルの内容を指定したディレクトリに展開する
    func extractArchive(at archiveURL: URL, to directoryURL: URL) async throws
    /// メモリ上のZipから指定したファイルを取り出し、その内容を返す。
    func extractEntry(named fileName: String, from archiveData: Data) async throws -> Data
}
