import SwiftUI

extension View {
    /// 画面が非表示になったときに、その画面が所有するTaskをキャンセルする。
    @MainActor
    func cancelTasksOnDisappear(of owner: some ScreenTaskOwner) -> some View {
        onDisappear {
            owner.tasks.cancelAll()
        }
    }
}
