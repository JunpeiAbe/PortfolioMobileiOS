import CoreLocation
import Foundation
import MapKit
import SwiftUI

/// iOS 15以降で使用できる画像マーカー付きマップ。
/// 位置取得・住所変換は呼び出し側で行い、このViewには表示する座標を渡す。
struct MapView: UIViewRepresentable {
    /// 初回生成時だけ適用する表示範囲。再描画でユーザーのパン・ズームを戻さない。
    let initialRegion: MKCoordinateRegion
    /// ドラッグ中は、対象マーカーの画像と移動可否を変更しない。
    let markers: [MapMarker]
    /// 指定座標を中心に半径200mの円を表示する。nilの場合は非表示。
    var circleCenter: CLLocationCoordinate2D? = nil
    /// タップしたマーカーのUUIDと座標を返す。同じマーカーの連続タップも通知する。
    var onMarkerTapped: ((_ markerID: UUID, _ coordinate: CLLocationCoordinate2D) -> Void)? = nil
    /// 移動を確定したマーカーのIDと座標を返す。呼び出し側でmarkersの座標にも反映する。
    let onMarkerDragEnded: (_ markerID: UUID, _ coordinate: CLLocationCoordinate2D) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView(frame: .zero)
        mapView.delegate = context.coordinator
        mapView.setRegion(initialRegion, animated: false)
        updateUIView(mapView, context: context)
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        context.coordinator.update(
            mapView,
            markers: markers,
            circleCenter: circleCenter,
            onMarkerTapped: onMarkerTapped,
            onMarkerDragEnded: onMarkerDragEnded
        )
    }

    static func dismantleUIView(_ mapView: MKMapView, coordinator: Coordinator) {
        coordinator.detach(from: mapView)
    }
}
