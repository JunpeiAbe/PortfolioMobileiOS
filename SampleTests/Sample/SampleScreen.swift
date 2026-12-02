import SwiftUI

struct SampleScreen: View {
    
    @State var state: SampleScreenState
    
    init(state: SampleScreenState) {
        self.state = state
    }
    
    var body: some View {
        VStack {
            Button {
                state.primaryTask?.cancel()
                state.primaryTask = Task {
                    await state.onPrimaryButtonPressed()
                }
            } label: {
                Text("Primary")
            }
            .buttonStyle(.plain)
            
            Button {
                state.secondaryTask?.cancel()
                state.secondaryTask = Task {
                    await state.onSecondaryButtonPressed()
                }
            } label: {
                Text("Secondary")
            }
            .buttonStyle(.plain)
        }
        .onDisappear {
            state.onDissapear()
        }
    }
}
