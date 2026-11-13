import CoreLocation
import Foundation
import MapKit
import UIKit

/// MapKitが扱う内部マーカー。生成・更新はCoordinatorのMainActor上で行う。
final class MapAnnotation: NSObject, MKAnnotation {
    let id: UUID
    // MapKitがドラッグで座標を書き換え、表示位置の変化をKVOで監視できるようにする。
    dynamic var coordinate: CLLocationCoordinate2D
    var image: UIImage
    var isDraggable: Bool

    init(marker: MapMarker) {
        id = marker.id
        coordinate = marker.coordinate
        image = marker.image
        isDraggable = marker.isDraggable
        super.init()
    }

    func update(from marker: MapMarker) {
        image = marker.image
        isDraggable = marker.isDraggable
    }
}
