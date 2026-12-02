import Foundation

enum SampleError: Error {
    case invalid
    case unknown
}

final class SampleRepository: SampleRepositoryProtocol {
    func fetchData() async throws -> SampleModel {
        try await Task.sleep(for: .seconds(1))
        return .init(id: .init(), name: "TestUser", count: Int.random(in: 1...1000))
    }
    
    func fetchStreamData() -> AsyncThrowingStream<SampleModel, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                 for _ in 1...100 {
                    do {
                        try await Task.sleep(for: .seconds(1))
                        let model: SampleModel = .init(
                            id: .init(),
                            name: "TestUser\(Int.random(in: 1...1000))",
                            count: Int.random(in: 1...1000)
                        )
                        continuation.yield(model)
                    } catch {
                        continuation.yield(with: .failure(SampleError.unknown))
                    }
                }
            }
            
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

protocol SampleRepositoryProtocol {
    func fetchData() async throws -> SampleModel
    func fetchStreamData() -> AsyncThrowingStream<SampleModel, Error>
}
