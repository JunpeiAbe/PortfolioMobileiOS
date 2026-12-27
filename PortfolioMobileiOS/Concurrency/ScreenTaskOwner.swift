/// 画面固有のTaskIDを定義し、ScreenStateごとにTaskを管理する。
@MainActor
protocol ScreenTaskOwner: AnyObject {
    associatedtype TaskID: Hashable & Sendable
    var tasks: TaskContainer<TaskID> { get }
}
