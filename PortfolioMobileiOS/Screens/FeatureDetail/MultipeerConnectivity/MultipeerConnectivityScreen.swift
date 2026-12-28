import SwiftUI

struct MultipeerConnectivityScreen: View {
    @State var state: MultipeerConnectivityScreenState
    @Environment(\.loading) var loading
    private typealias Tab = MultipeerConnectivityScreenState.SelectableTab
    private var selection: Binding<Tab> {
        Binding(
            get: { state.selectedTab },
            set: { state.onTabSelected(selection: $0) }
        )
    }
    
    init(state: MultipeerConnectivityScreenState) {
        self.state = state
    }
    
    var body: some View {
        VStack(spacing: 16) {
            Picker(String.init(), selection: selection) {
                Text("QRコード").tag(Tab.qr)
                Text("カメラ").tag(Tab.camera)
            }
            .pickerStyle(.segmented)
            
            content
            
            Spacer()
        }
        .padding(16)
        .onAppear {
            state.onAppear()
        }
        .onDisappear {
            state.onDisappear()
        }
        .onChange(of: state.pendingInvitationID, initial: true) { _, id in
            state.isInvitationPresented = id != nil
        }
        .onChange(of: state.loadingState.isLoading) { _, newValue in
            if newValue {
                loading.show()
            } else {
                loading.hide()
            }
        }
        .onChange(of: state.connectionState) { _, newValue in
            print("接続状態: \(newValue)")
        }
        .alert(
            "接続の招待",
            isPresented: $state.isInvitationPresented,
            presenting: state.pendingInvitationID) { id in
            Button("キャンセル", role: .cancel) {
                Task {
                    await state.respondToInvitation(
                        id: id,
                        accept: false
                    )
                }
            }
            Button("許可") {
                Task {
                    await state.respondToInvitation(
                        id: id,
                        accept: true
                    )
                }
            }
        } message: { _ in
            Text("近くの端末からの接続を許可しますか？")
        }
    }
    
    @ViewBuilder
    private var content: some View {
        switch state.selectedTab {
        case .qr:
            if let image = state.qrCodeImage {
                Text("相手の端末でこのQRコードを読み取ってください。")
                    .bodyFont()
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(maxWidth: 320)

                if state.canSend {
                    Button("送信") {
                        state.sendButtonPressed()
                    }
                    .buttonStyle(.filled())
                    .headlineFont()
                    .frame(maxWidth: 320)
                    .frame(height: 48)
                }
            } else {
                ProgressView("QRコードを準備しています...")
            }
        case .camera:
            Text("相手の端末のQRコードを枠内に合わせてください。")
                .bodyFont()
            CameraPreview(previewlayer: state.previewLayer)
                .scaledToFit()
                .frame(maxWidth: 320)
                .clipShape(
                    RoundedRectangle(cornerRadius: 16)
                )
        }
    }
}

#Preview {
    let dependency: AppDependency = .debug(keychainClient: StubKeychainClient())
    MultipeerConnectivityScreen(state: dependency.makeMultipeerConnectivityState())
}
