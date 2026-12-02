import SwiftUI
@MainActor @Observable
final class SampleScreenState {
    var isFetchCompleted: Bool = false
    var isStreamDataFetched: Bool = false
    var fetchDataError: Error?
    var fetchStreamDataError: Error?
    var primaryTask: Task<Void,Never>?
    var secondaryTask: Task<Void,Never>?
    var model: SampleModel?
    var models: [SampleModel] = []
    
    var interactor: SampleInteractorProtocol
    
    init(interactor: SampleInteractorProtocol) {
        self.interactor = interactor
    }
    
    func onPrimaryButtonPressed() async {
        do {
            model = try await interactor.fetchData()
            isFetchCompleted = true
        } catch {
            model = nil
            fetchDataError = error
            isFetchCompleted = false
            print(error)
        }
    }
    
    func onSecondaryButtonPressed() async {
        do {
            for try await model in interactor.fetchStreamData() {
                models.append(model)
            }
            isStreamDataFetched = true
        } catch {
            models = []
            fetchStreamDataError = error
            isStreamDataFetched = false
            print(error)
        }
    }
    
    func onDissapear() {
        primaryTask?.cancel()
        secondaryTask?.cancel()
        primaryTask = nil
        secondaryTask = nil
    }
}
