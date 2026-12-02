import Testing
import Foundation
@MainActor
struct SampleScreenStateTests {
    
    @Test func testSuccessOnPrimaryButtonPressed() async {
        let interactor = StubSampleInteractor()
        let model: SampleModel = .init(id: .init(), name: "TestUser", count: 1)
        interactor.fetchDataResult = .success(model)
        let state = makeScreenState(interactor: interactor)
        await state.onPrimaryButtonPressed()
        #expect(state.model == model)
        #expect(state.isFetchCompleted == true)
    }
    
    @Test func testFailureOnPrimaryButtonPressed() async {
        let interactor = StubSampleInteractor()
        interactor.fetchDataResult = .failure(SampleInteractorError.fetchFailed)
        let state = makeScreenState(interactor: interactor)
        await state.onPrimaryButtonPressed()
        #expect(
            state.fetchDataError as? SampleInteractorError == .fetchFailed
        )
        #expect(state.model == nil)
        #expect(state.isFetchCompleted == false)
    }
    
    @Test func testSuccessOnSecondaryButtonPressed() async {
        let interactor = StubSampleInteractor()
        let models: [SampleModel] = [.init(id: .init(), name: "User1", count: 1),
                                     .init(id: .init(), name: "User2", count: 2),
                                     .init(id: .init(), name: "User3", count: 3)]
        interactor.fetchStreamDataResults = [.success(models[0]),
                                             .success(models[1]),
                                             .success(models[2])]
        let state = makeScreenState(interactor: interactor)
        await state.onSecondaryButtonPressed()
        #expect(state.models == models)
        #expect(state.isStreamDataFetched == true)
    }
    
    @Test func testFailureOnSecondaryButtonPressed() async {
        let interactor = StubSampleInteractor()
        let models: [SampleModel] = [.init(id: .init(), name: "User1", count: 1),
                                     .init(id: .init(), name: "User2", count: 2),
                                     .init(id: .init(), name: "User3", count: 3)]
        interactor.fetchStreamDataResults = [.success(models[0]),
                                             .success(models[1]),
                                             .failure(SampleInteractorError.fetchStreamFailed)]
        let state = makeScreenState(interactor: interactor)
        await state.onSecondaryButtonPressed()
        #expect(
            state.fetchStreamDataError as? SampleInteractorError == .fetchStreamFailed
        )
        #expect(state.models.isEmpty)
        #expect(state.isStreamDataFetched == false)
    }
    
    @Test func testOnDisappear() async {}
    
    func makeScreenState(interactor: StubSampleInteractor) -> SampleScreenState {
        return SampleScreenState(interactor: interactor)
    }
    
    func makeInteractor() -> SampleInteractor {
        let repository = SampleRepository()
        return SampleInteractor(repository: repository)
    }
}

final class StubSampleInteractor: SampleInteractorProtocol {
    var fetchDataResult: Result<SampleModel, Error> = .success(
        .init(id: .init(), name: "TestUser", count: 1)
    )
    
    var fetchStreamDataResults: [Result<SampleModel, Error>] = []
    
    func fetchData() async throws -> SampleModel {
        try fetchDataResult.get()
    }
    
    func fetchStreamData() -> AsyncThrowingStream<SampleModel, Error> {
        AsyncThrowingStream { continuation in
            for result in fetchStreamDataResults {
                switch result {
                case .success(let model):
                    continuation.yield(model)
                    
                case .failure(let error):
                    continuation.finish(throwing: error)
                    return
                }
            }
            continuation.finish()
        }
    }
}
