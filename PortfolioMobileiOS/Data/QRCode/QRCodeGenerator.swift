import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

struct QRCodeGenerator {
    /// UUID文字列を、周囲に4モジュールの余白を持つQR画像へ変換する。
    /// SwiftUIでは `.interpolation(.none)` を指定して表示する。
    func generate(uuid: UUID, scale: Int = 8) throws -> UIImage {
        guard scale > 0 else {
            throw QRCodeGenerationError.invalidScale
        }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(uuid.uuidString.utf8)
        filter.correctionLevel = "H"

        guard let output = filter.outputImage else {
            throw QRCodeGenerationError.generationFailed
        }

        let extent = output.extent.insetBy(dx: -4, dy: -4)
        let background = CIImage(color: .white).cropped(to: extent)
        let image = output
            .composited(over: background)
            .cropped(to: extent)
            .transformed(by: CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale)))

        guard let cgImage = CIContext().createCGImage(image, from: image.extent) else {
            throw QRCodeGenerationError.generationFailed
        }

        return UIImage(cgImage: cgImage)
    }
}
