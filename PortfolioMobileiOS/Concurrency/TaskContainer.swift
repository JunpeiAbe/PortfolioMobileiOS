/// IDごとに最新のTaskを保持する。画面やClientのインスタンスごとに生成する。
@MainActor
final class TaskContainer<ID: Hashable & Sendable> {
    private var tasks: [ID: Task<Void, Never>] = [:]

    deinit {
        for task in tasks.values {
            task.cancel()
        }
    }

    /// 同じIDのTaskにキャンセルを要求し、終了を待たずに新しい処理を開始する。
    func run(
        id: ID,
        operation: @escaping @MainActor () async -> Void
    ) {
        let task = Task {
            guard !Task.isCancelled else { return }
            await operation()
        }
        register(task, id: id)
    }

    /// キャンセル時はエラーを通知しない。
    func run(
        id: ID,
        operation: @escaping @MainActor () async throws -> Void,
        onError: @escaping @MainActor (any Error) -> Void
    ) {
        run(id: id) {
            do {
                try await operation()
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                onError(error)
            }
        }
    }

    /// 指定時間後に実行する処理を登録する。
    func scheduleTimeout(
        id: ID,
        after duration: Duration,
        onTimeout: @escaping @MainActor () -> Void
    ) {
        let task = Task.scheduleTimeout(after: duration) { @MainActor in
            guard !Task.isCancelled else { return }
            onTimeout()
        }
        register(task, id: id)
    }

    func cancel(id: ID) {
        tasks.removeValue(forKey: id)?.cancel()
    }

    func cancelAll() {
        let current = tasks.values
        tasks.removeAll()
        for task in current {
            task.cancel()
        }
    }

    private func register(_ task: Task<Void, Never>, id: ID) {
        tasks.updateValue(task, forKey: id)?.cancel()

        Task { [weak self] in
            await task.value
            // 完了を待つ間に同じIDで再実行された場合は、新しいTaskを残す。
            guard self?.tasks[id] == task else { return }
            self?.tasks[id] = nil
        }
    }
}
