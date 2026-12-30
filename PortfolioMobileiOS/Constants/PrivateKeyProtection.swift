import Foundation
/// 秘密鍵の保護方式
enum PrivateKeyProtection {
    /// 通常のKeychain
    case keychain
    /// Secure Enclave
    case secureEnclave
    /// Secure Enclave + 生体認証
    case secureEnclaveWithBiometric
}
