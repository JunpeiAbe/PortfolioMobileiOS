import Foundation

struct DefaultZipReader {
    var data: Data
    private(set) var entries: [Entry] = []
    
    
    init(data: Data) throws {
        self.data = data
        let eocdOffset = try Self.findEndOfCentralDirectory(in: data)
        guard let diskNumber = data.readLittleEndianInteger(at: eocdOffset + 4, as: UInt16.self),
              let directoryDisk = data.readLittleEndianInteger(at: eocdOffset + 6, as: UInt16.self),
              let diskEntryCount = data.readLittleEndianInteger(at: eocdOffset + 8, as: UInt16.self),
              let entryCount = data.readLittleEndianInteger(at: eocdOffset + 10, as: UInt16.self),
              let directorySize = data.readLittleEndianInteger(at: eocdOffset + 12, as: UInt32.self),
              let directoryOffset = data.readLittleEndianInteger(at: eocdOffset + 16, as: UInt32.self) else {
            throw ZipReadError.malformedZIP
        }
        guard diskNumber == 0,
              directoryDisk == 0,
              diskEntryCount == entryCount,
              entryCount < UInt16.max,
              directorySize < UInt32.max,
              directoryOffset < UInt32.max else {
            throw ZipReadError.unsupportedZIP
        }
        // ファイル一覧の終了位置とEOCDの開始位置が一致することを確認
        guard Int(directoryOffset) + Int(directorySize) == eocdOffset else {
            throw ZipReadError.malformedZIP
        }
        
        var offset = Int(directoryOffset)
        var names = Set<String>()
        for _ in 0..<Int(entryCount) {
            let result = try readEntry(
                at: offset,
                directoryStart: Int(directoryOffset),
                directoryEnd: eocdOffset
            )
            
            guard names.insert(result.entry.name).inserted else {
                throw ZipReadError.invalidPath
            }
            entries.append(result.entry)
            offset = result.nextOffset
        }
        
        guard offset == eocdOffset else {
            throw ZipReadError.malformedZIP
        }
    }
    
    func contents(of entry: Entry) throws -> Data {
        return Data()
    }
    // Zipの末尾からファイル一覧の位置をさがす
    // End of Central Directory(EOCD)にファイル一覧の開始位置と件数が記載されている
    // [各ファイルのヘッダーとデータ] [ファイル一覧] [EOCD] [コメント]
    private static func findEndOfCentralDirectory(in data: Data) throws -> Int {
        // EOCDの先頭4バイト
        let signature: [UInt8] = [0x50, 0x4B, 0x05, 0x06]
        let fixedSize = 22
        let maxCommentLength = Int(UInt16.max) // 2バイトの最大値なので65535バイト
        
        guard data.count >= fixedSize else {
            throw ZipReadError.malformedZIP
        }
        // lastOffsetは可変であるコメントが0バイトの場合のEOCDが開始位置
        let lastOffset = data.count - fixedSize
        // firstOffsetは可変であるコメントが65535バイト(最大)の場合のEOCDが開始位置
        let firstOffset = max(0, lastOffset - maxCommentLength)
        /*
         全体が100,000バイトの場合
         コメントが0バイト
         99,978          100,000
         |-- EOCD 22B --|
         コメントが最大長
         34,443          34,465                 100,000
         |-- EOCD 22B --|-- コメント 65,535B --|
         */
        // 指定した開始位置から終了位置まで一定間隔で値を生成する(1ずつ減らす)
        // 99978〜34443まで1バイトずつ末尾から先頭方向に移動し各位置にEOCDのシグネチャがあるかを確認する
        for offset in stride(from: lastOffset, through: firstOffset, by: -1) {
            // offset = 2の時、0 + 2 = 2
            let index = data.startIndex + offset
            // 取り出した4バイトがsignatureと順序ふくめ一致するかを確認する
            // index = 2の時、data[2..<6]で2〜5バイトが検索対象
            guard data[index..<(index + 4)].elementsEqual(signature) else {
                continue
            }
            // コメントの長さ(EOCDの20〜21：2バイト)を取得する
            // Zipはリトルエンディアン形式で整数を格納するため下位バイトから先に格納される
            /*
             コメントの長さが300byteの場合、
             上位バイトが0x01 = 1、下位バイトが0x2C = 44
             0x 01 2C
             ↑  ↑
             上位  下位
             がリトルエンディアン形式で
             0x 2C 01
             の順となる
             */
            let lowByte = Int(data[index + 20])
            let highByte = Int(data[index + 21])
            let commentLength = lowByte + (highByte << 8)
            if commentLength == data.count - offset - fixedSize {
                return offset
            }
        }
        
        throw ZipReadError.malformedZIP
    }
    
    /// - Parameters:
    ///   - offset: 現在読み取り対象となっているエントリの開始位置
    ///   - directoryStart: セントラルディレクトリ全体の開始位置
    ///   - directoryEnd: セントラルディレクトリ全体の終了位置(EOCDの開始位置)
    /// - Returns: 読み取った整数値。読み取り範囲が不正、または整数型のビット幅が8の倍数でない場合は `nil`。
    private func readEntry(
        at offset: Int,
        directoryStart: Int,
        directoryEnd: Int
    ) throws -> (entry: Entry, nextOffset: Int) {
        // セントラルディレクトリヘッダーの固定部分サイズ
        let fixedSize = 46
        
        guard offset >= directoryStart, // 読み取り開始位置がセントラルディレクトリの範囲内にあることを確認
              offset <= directoryEnd - fixedSize, // 現在の位置から固定部分の46バイトを読み取れることを確認
              data.readLittleEndianInteger(at: offset, as: UInt32.self) == 0x02014B50, // シグネチャの確認(固定4バイト)
              let flags = data.readLittleEndianInteger(at: offset + 8, as: UInt16.self),
              let method = data.readLittleEndianInteger(at: offset + 10, as: UInt16.self),
              let checksum = data.readLittleEndianInteger(at: offset + 16, as: UInt32.self),
              let compressedSize = data.readLittleEndianInteger(at: offset + 20, as: UInt32.self),
              let uncompressedSize = data.readLittleEndianInteger(at: offset + 24, as: UInt32.self),
              let nameLength = data.readLittleEndianInteger(at: offset + 28, as: UInt16.self),
              let extraLength = data.readLittleEndianInteger(at: offset + 30, as: UInt16.self),
              let commentLength = data.readLittleEndianInteger(at: offset + 32, as: UInt16.self),
              let diskNumber = data.readLittleEndianInteger(at: offset + 34, as: UInt16.self),
              let externalAttributes = data.readLittleEndianInteger(at: offset + 38, as: UInt32.self),
              let localHeaderOffset = data.readLittleEndianInteger(at: offset + 42, as: UInt32.self) else {
            throw ZipReadError.malformedZIP
        }
        
        guard flags & ~0x080E == 0, //~で各ビットの0と1を反転させ0(true)となることを確認
              method == 0 || method == 8, // Store(無圧縮)またはDeflate方式であることを確認
              diskNumber == 0, // 単一ディスクの ZIP の先頭ディスクに属していること
              compressedSize < UInt32.max, // 圧縮後のサイズがZIP64の識別値に達していないこと
              uncompressedSize < UInt32.max, // 圧縮前のサイズに同様に確認
              localHeaderOffset < UInt32.max else { // ローカルヘッダーの位置について同様に確認
            throw ZipReadError.unsupportedZIP
        }
        
        let nameOffset = offset + fixedSize
        let nextOffset = nameOffset // 次のエントリの開始位置を算出
        + Int(nameLength)
        + Int(extraLength)
        + Int(commentLength)
        
        guard nextOffset <= directoryEnd else {
            throw ZipReadError.malformedZIP
        }
        
        let nameIndex = data.startIndex + nameOffset
        let nameData = data[nameIndex..<(nameIndex + Int(nameLength))]
        // ファイル名の確認(ヌル文字が含まれていないこと、バックスラッシュが含まれていないこと、UTF-8に変換できること)
        guard let name = String(data: nameData, encoding: .utf8),
              !nameData.contains(0),
              !nameData.contains(0x5C) else {
            throw ZipReadError.invalidPath
        }
        // 最後の1バイトが/であること
        let isDirectory = nameData.last == 0x2F
        
        var components = nameData
            .split(separator: 0x2F, omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
        
        if isDirectory {
            components.removeLast()
        }
        
        guard !components.isEmpty,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw ZipReadError.invalidPath
        }
        
        let fileType = (externalAttributes >> 16) & 0xF000
        // 0x4000：通常ファイル、0x8000：ディレクトリ
        guard fileType == 0 || fileType == (isDirectory ? 0x4000 : 0x8000) else {
            throw ZipReadError.unsupportedZIP
        }
        
        // ローカルファイルヘッダーからファイル本体の開始位置を取得
        let local = Int(localHeaderOffset)
        let localFixedSize = 30
        
        guard local <= directoryStart - localFixedSize, // 開始位置の確認
              data.readLittleEndianInteger(at: local, as: UInt32.self) == 0x04034B50, // シグネチャの確認
              data.readLittleEndianInteger(at: local + 6, as: UInt16.self) == flags, // 各項目の一致確認
              data.readLittleEndianInteger(at: local + 8, as: UInt16.self) == method,
              data.readLittleEndianInteger(at: local + 26, as: UInt16.self) == nameLength,
              let localExtraLength = data.readLittleEndianInteger(at: local + 28, as: UInt16.self) else {
            throw ZipReadError.malformedZIP
        }
    
        let dataOffset = local
        + localFixedSize
        + Int(nameLength)
        + Int(localExtraLength)
        // ファイル本体の読み取り範囲を確認する
        guard dataOffset + Int(compressedSize) <= directoryStart else {
            throw ZipReadError.malformedZIP
        }
        
        let localNameIndex = data.startIndex + local + localFixedSize
        
        guard data[localNameIndex..<(localNameIndex + Int(nameLength))]
            .elementsEqual(nameData) else {
            throw ZipReadError.malformedZIP
        }
        
        let entry = Entry(
            name: name,
            components: components,
            isDirectory: isDirectory,
            method: Int(method),
            checksum: checksum,
            uncompressedSize: Int(uncompressedSize),
            dataOffset: dataOffset,
            compressedSize: Int(compressedSize)
        )
        
        return (entry, nextOffset)
    }
}
