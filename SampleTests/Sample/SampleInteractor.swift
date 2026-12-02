import Foundation

enum SampleInteractorError: Error {
    case fetchFailed
    case fetchStreamFailed
}


@MainActor
final class SampleInteractor: SampleInteractorProtocol {
    
    var repository: SampleRepositoryProtocol
    
    init(repository: SampleRepositoryProtocol) {
        self.repository = repository
    }
    
    func fetchData() async throws -> SampleModel {
        do {
            return try await repository.fetchData()
        } catch {
            throw SampleInteractorError.fetchFailed
        }
    }
    
    func fetchStreamData() -> AsyncThrowingStream<SampleModel, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await model in repository.fetchStreamData() {
                        continuation.yield(model)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(
                        throwing: SampleInteractorError.fetchStreamFailed
                    )
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

protocol SampleInteractorProtocol {
    func fetchData() async throws -> SampleModel
    func fetchStreamData() -> AsyncThrowingStream<SampleModel, Error>
}
