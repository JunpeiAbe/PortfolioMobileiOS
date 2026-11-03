enum LocationError: Error, Equatable, Sendable {
    case requestInProgress
    case locationAccessNotDetermined
    case locationAccessDenied
    case locationAccessRestricted
}
