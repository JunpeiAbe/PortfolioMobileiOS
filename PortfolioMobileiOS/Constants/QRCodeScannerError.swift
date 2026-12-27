enum QRCodeScannerError: Error, Sendable {
    case cameraAccessDenied
    case cameraAccessRestricted
    case cameraUnavailable
    case configurationFailed
    case captureFailed
    case invalidValue
}
