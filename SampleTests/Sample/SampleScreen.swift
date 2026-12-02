import SwiftUI

struct SampleScreen: View {
    
    @State var state: SampleScreenViewState
    
    init(state: SampleScreenViewState) {
        self.state = state
    }
    
    var body: some View {
        VStack {
            Button {
                state.onPrimaryButtonPressed()
            } label: {
                Text("Primary")
            }
            .buttonStyle(.plain)
            
            Button {
                state.onSecondaryButtonPressed()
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
