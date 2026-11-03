enum PeerDataDeliveryMode: Sendable {
    /// 到達と順序を保証するモード。接続切断などによる失敗はあり得る。
    case reliable
    /// 到達と順序を保証しないモード。
    case unreliable
}
