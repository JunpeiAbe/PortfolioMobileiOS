import Foundation

enum PeerInvitationError: Error {
    /// 対応する招待が存在しない
    case invalidInvitation
    /// 招待を許可できる状態ではない
    case cannotAccept
}
