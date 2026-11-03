import CoreImage
import Foundation
import Testing
import UIKit
@testable import PortfolioMobileiOS

struct QRCodeGeneratorTests {
    @Test func generatedCodeContainsUUID() throws {
        let uuid = UUID(uuidString: "12345678-1234-5678-9ABC-123456789ABC")!
        let image = try QRCodeGenerator().generate(uuid: uuid)
        let cgImage = try #require(image.cgImage)
        let detector = try #require(CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: CIContext(),
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ))
        let features = detector.features(in: CIImage(cgImage: cgImage))
        let code = try #require(features.first as? CIQRCodeFeature)

        #expect(code.messageString == uuid.uuidString)
    }

    @Test(arguments: [0, -1])
    func rejectsInvalidScale(scale: Int) {
        #expect(throws: QRCodeGenerationError.invalidScale) {
            try QRCodeGenerator().generate(uuid: UUID(), scale: scale)
        }
    }
}
