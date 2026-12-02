import SwiftUI
@MainActor @Observable
final class SampleScreenViewState {
    var isFetchCompleted: Bool = false
    var isStreamDataFetched: Bool = false
    var primaryTask: Task<Void,Never>?
    var secondaryTask: Task<Void,Never>?
    var model: SampleModel?
    var models: [SampleModel] = []
    
    var interactor: SampleInteractorProtocol
    
    init(interactor: SampleInteractorProtocol) {
        self.interactor = interactor
    }
    
    func onPrimaryButtonPressed() {
        primaryTask = Task {
            defer {
                isFetchCompleted = false
            }
            do {
                model = try await interactor.fetchData()
                isFetchCompleted = true
            } catch {
                print(error)
            }
        }
    }
    
    func onSecondaryButtonPressed() {
        secondaryTask = Task {
            defer {
                isStreamDataFetched = false
            }
            do {
                for try await model in interactor.fetchStreamData() {
                    models.append(model)
                }
                isStreamDataFetched = true
            } catch {
                print(error)
            }
        }
    }
    
    func onDissapear() {
        primaryTask?.cancel()
        secondaryTask?.cancel()
        primaryTask = nil
        secondaryTask = nil
    }
}
