import Security

/// キーチェーンのデータアクセス制御レベル
enum KeychainAccessibility: Sendable {
    /// デバイスのロック解除中のみアクセス可能
    case whenUnlocked
    /// 再起動後、最初のロック解除以降はアクセス可能
    case afterFirstUnlock
    /// パスコード設定必須、ロック解除中のみアクセス可能
    case whenPasscodeSetThisDeviceOnly
    /// ロック解除中のみアクセス可能、他端末への移行不可
    case whenUnlockedThisDeviceOnly
    /// 最初のロック解除以降はアクセス可能、他端末への移行不可
    case afterFirstUnlockThisDeviceOnly

    var rawValue: CFString {
        switch self {
        case .whenUnlocked:
            return kSecAttrAccessibleWhenUnlocked
        case .afterFirstUnlock:
            return kSecAttrAccessibleAfterFirstUnlock
        case .whenPasscodeSetThisDeviceOnly:
            return kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        case .whenUnlockedThisDeviceOnly:
            return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        case .afterFirstUnlockThisDeviceOnly:
            return kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        }
    }
}

extension KeychainAccessibility {
    var supportsSynchronization: Bool {
        switch self {
        case .whenUnlocked, .afterFirstUnlock:
            return true
        case .whenPasscodeSetThisDeviceOnly,
             .whenUnlockedThisDeviceOnly,
             .afterFirstUnlockThisDeviceOnly:
            return false
        }
    }
}
