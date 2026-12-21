import Foundation
import MultipeerConnectivity

struct PendingInvitation: @unchecked Sendable {
    let id: UUID
    let handler: (Bool, MCSession?) -> Void
}
