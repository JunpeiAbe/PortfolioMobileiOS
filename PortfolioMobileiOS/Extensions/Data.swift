import Foundation

extension Data {
    /// 指定したバイト一からリトルエンディアン形式の整数を読み取る
    /// 読み取るバイト数は、指定された整数型のビット幅から算出する
    /// - Parameters:
    ///   - offset: データの先頭（`startIndex`）を基準とした読み取り開始位置。
    ///   - type: 読み取る整数型（`UInt16.self`、`UInt32.self` など）。
    /// - Returns: 読み取った整数値。読み取り範囲が不正、または整数型のビット幅が8の倍数でない場合は `nil`。
    func readLittleEndianInteger<T: FixedWidthInteger>(
        at offset: Int,
        as type: T.Type
    ) -> T? {
        // 読み取りバイト数を指定された型から算出
        let byteCount = type.bitWidth / 8
        guard type.bitWidth.isMultiple(of: 8),
              offset >= .zero,
              offset <= count - byteCount else {
            return nil
        }
        var value: T = .zero
        for byteOffset in .zero..<byteCount {
            let index = startIndex + offset + byteOffset
            let byte = T(truncatingIfNeeded: self[index])
            value |= byte << (byteOffset * 8)
        }
        return value
    }
}
