import Testing
@testable import PortfolioMobileiOS

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct TaskContainerTests {
    private final class Screen: ScreenTaskOwner {
        enum TaskID: Hashable, Sendable {
            case refresh
            case loadMore
        }

        let tasks = TaskContainer<TaskID>()
    }

    // 同じIDで再実行した後に古い処理が終了しても、新しい処理をキャンセルできる。
    @Test func replacingTaskCancelsOnlyThePreviousTask() async {
        let screen = Screen()
        let (events, signal) = AsyncStream<Void>.makeStream()
        var iterator = events.makeAsyncIterator()
        let (first, releaseFirst) = AsyncStream<Void>.makeStream()
        let (second, releaseSecond) = AsyncStream<Void>.makeStream()

        screen.tasks.run(id: .refresh) {
            signal.yield(())
            for await _ in first {}
            #expect(Task.isCancelled)
            signal.yield(())
        }
        await iterator.next()
        screen.tasks.run(id: .refresh) {
            signal.yield(())
            for await _ in second {}
            #expect(Task.isCancelled)
            signal.yield(())
        }
        releaseFirst.finish()
        // 前の処理の終了と次の処理の開始を両方待つ。
        await iterator.next()
        await iterator.next()

        screen.tasks.cancel(id: .refresh)
        releaseSecond.finish()
        await iterator.next()
    }

    // 同じ画面の別IDと、別インスタンスの同じIDは独立している。
    @Test func cancellationIsScopedToScreenAndID() async {
        let first = Screen()
        let second = Screen()
        let (events, signal) = AsyncStream<Void>.makeStream()
        var iterator = events.makeAsyncIterator()
        let (gate, release) = AsyncStream<Void>.makeStream()

        first.tasks.run(id: .refresh) {
            Issue.record("開始前にキャンセルした処理が実行されました。")
        }
        first.tasks.cancel(id: .refresh)
        first.tasks.run(id: .loadMore) {
            signal.yield(())
            for await _ in gate {}
            #expect(Task.isCancelled)
            signal.yield(())
        }
        second.tasks.run(id: .refresh) {
            signal.yield(())
            for await _ in gate {}
            #expect(!Task.isCancelled)
            signal.yield(())
        }
        await iterator.next()
        await iterator.next()

        first.tasks.cancelAll()
        release.finish()
        await iterator.next()
        await iterator.next()
    }

    // 完了監視のTaskがコンテナを保持せず、画面破棄時に実行中の処理をキャンセルする。
    @Test func releasingScreenCancelsRunningTask() async {
        var screen: Screen? = Screen()
        let (events, signal) = AsyncStream<Void>.makeStream()
        var iterator = events.makeAsyncIterator()
        let (gate, release) = AsyncStream<Void>.makeStream()
        screen?.tasks.run(id: .refresh) {
            signal.yield(())
            for await _ in gate {}
            #expect(Task.isCancelled)
            signal.yield(())
        }
        await iterator.next()

        screen = nil
        release.finish()
        await iterator.next()
    }

    // キャンセルは通知せず、通常のエラーは呼び出し元に渡す。
    @Test func reportsOnlyNonCancellationErrors() async {
        let screen = Screen()
        let (events, signal) = AsyncStream<Void>.makeStream()
        var iterator = events.makeAsyncIterator()
        screen.tasks.run(id: .refresh) {
            signal.yield(())
            throw CancellationError()
        } onError: { _ in
            Issue.record("キャンセルがエラーとして通知されました。")
        }
        await iterator.next()
        screen.tasks.run(id: .loadMore) {
            throw TestError.expected
        } onError: { error in
            #expect(error as? TestError == .expected)
            signal.yield(())
        }
        await iterator.next()
    }

    // 監視の差し替えや取り消し後に古いタイムアウト処理を実行しない。
    @Test func onlyLatestTimeoutFires() async {
        let screen = Screen()
        let (events, signal) = AsyncStream<Void>.makeStream()
        var iterator = events.makeAsyncIterator()
        screen.tasks.scheduleTimeout(id: .refresh, after: .zero) {
            Issue.record("差し替えた監視が発火しました。")
        }
        screen.tasks.scheduleTimeout(id: .loadMore, after: .zero) {
            Issue.record("取り消した監視が発火しました。")
        }
        screen.tasks.cancel(id: .loadMore)
        screen.tasks.scheduleTimeout(id: .refresh, after: .zero) {
            signal.yield(())
        }
        await iterator.next()
    }
}
