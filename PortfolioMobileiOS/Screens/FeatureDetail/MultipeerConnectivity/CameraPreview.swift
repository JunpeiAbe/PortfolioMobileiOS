import SwiftUI
import AVFoundation

struct CameraPreview: UIViewRepresentable {
    let previewlayer: AVCaptureVideoPreviewLayer
    
    init(previewlayer: AVCaptureVideoPreviewLayer) {
        self.previewlayer = previewlayer
    }
    
    func makeUIView(context: Context) -> PreviewView {
        PreviewView()
    }
    
    func updateUIView(_ view: PreviewView, context: Context) {
        guard view.previewLayer !== previewlayer else { return }
        view.previewLayer?.removeFromSuperlayer()
        view.previewLayer = previewlayer
        view.layer.addSublayer(previewlayer)
        view.setNeedsLayout()
    }
    
    final class PreviewView: UIView {
        var previewLayer: AVCaptureVideoPreviewLayer?
        
        override func layoutSubviews() {
            super.layoutSubviews()
            previewLayer?.frame = bounds
        }
    }
}
