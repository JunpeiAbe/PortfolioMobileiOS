import SwiftUI

struct FeatureDetailScreen: View {
    @State var state: FeatureDetailScreenState
    @Environment(\.loading) var loading
    private let screenBuilder: ScreensBuilder

    init(state: FeatureDetailScreenState, screenBuilder: ScreensBuilder) {
        self.state = state
        self.screenBuilder = screenBuilder
    }

    var body: some View {
        VStack(spacing: .zero) {
            switch state.feature.category {
            case .multipeerConnectivity:
                screenBuilder.multipeerConnectivityScreen()
            default:
                emptyContent()
            }
        }
        .screenBackground()
        .toolBar(
            title: state.feature.title,
            leftButtonAction: {
                state.backButtonPressed()
            },
            logoutButtonAction: {},
            helpButtonAction: {}
        )
        .onAppearOnce {
            state.onAppear()
        }
        .onChange(of: state.loadingState.isLoading) { _, newValue in
            if newValue {
                loading.show()
            } else {
                loading.hide()
            }
        }
    }
    
    private struct emptyContent: View {
        var body: some View {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 80))
                .foregroundStyle(.primaryWhite)
        }
    }
}

#Preview {
    let dependency: AppDependency = .debug(keychainClient: StubKeychainClient())
    ScreensBuilder(dependency: dependency).featureDetailScreen(
        feature: .init(
            id: UUID().uuidString,
            title: FeatureCategory.multipeerConnectivity.title,
            category: .multipeerConnectivity
        )
    )
}

