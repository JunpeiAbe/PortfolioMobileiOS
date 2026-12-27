import Foundation

struct TimeoutError: Error {}

extension Task where Success == Never, Failure == Never {
    /// 非同期処理の実行前後にキャンセル状態を確認する
    static func withCancellationCheck<Value>(
        isolation: isolated (any Actor)? = #isolation,
        operation: () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        let value = try await operation()
        try Task.checkCancellation()
        return value
    }

    /// 指定時間内に非同期処理が完了しなければキャンセルを要求する。
    static func withTimeout<Value: Sendable>(
        _ duration: Duration,
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        return try await withThrowingTaskGroup(of: Value.self) { group in
            defer { group.cancelAll() }
            // 実行対象の処理
            group.addTask {
                try await operation()
            }
            // タイムアウトの処理
            group.addTask {
                try await Task.sleep(for: duration)
                throw TimeoutError()
            }
            guard let value = try await group.next() else {
                throw Swift.CancellationError()
            }
            try Task.checkCancellation()
            return value
        }
    }

    /// 指定時間経過後に処理を実行する。
    /// 監視を終了する場合は返却されたTaskをキャンセルする。
    static func scheduleTimeout(
        after duration: Duration,
        onTimeout: @escaping @Sendable () async -> Void
    ) -> Task<Void, Never> {
        Task<Void, Never> {
            do {
                try await Task.sleep(for: duration)
                try Task.checkCancellation()
            } catch {
                return
            }

            await onTimeout()
        }
    }
}
