import CoreLocation
import Foundation
import UIKit

/// SwiftUIからマップへ渡すマーカー。生成後は同じUUIDを保持して座標・画像を更新する。
struct MapMarker: Identifiable {
    let id: UUID
    var coordinate: CLLocationCoordinate2D
    /// 画像の下端中央を座標に合わせる。表示サイズはUIImageのサイズ（ポイント）に従う。
    var image: UIImage
    var isDraggable: Bool = false

    /// IDは生成時に一度だけ作る。保存済みのマーカーを復元する場合は同じUUIDを指定する。
    init(id: UUID = UUID(), coordinate: CLLocationCoordinate2D, image: UIImage, isDraggable: Bool = false) {
        self.id = id
        self.coordinate = coordinate
        self.image = image
        self.isDraggable = isDraggable
    }
}
