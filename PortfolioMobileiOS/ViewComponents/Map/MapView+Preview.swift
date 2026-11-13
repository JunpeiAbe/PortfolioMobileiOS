import CoreLocation
import Foundation
import MapKit
import SwiftUI
import UIKit

struct MapView_Previews: PreviewProvider {
    static var previews: some View {
        MapViewPreview()
    }
}

/// タップ通知、赤いマーカーの移動と座標の受け取り、固定マーカー、200mの円を確認するプレビュー。
@MainActor
private struct MapViewPreview: View {
    private static let center = CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671)
    @State private var markers = [
        MapMarker(
            coordinate: Self.center,
            image: Self.markerImage(color: .systemRed),
            isDraggable: true
        ),
        MapMarker(
            coordinate: .init(latitude: 35.682, longitude: 139.768),
            image: Self.markerImage(color: .systemGreen)
        )
    ]
    @State private var tappedMarkerID: UUID?

    var body: some View {
        VStack(spacing: 16) {
            MapView(
                initialRegion: MKCoordinateRegion(center: Self.center, latitudinalMeters: 900, longitudinalMeters: 900),
                markers: markers,
                circleCenter: Self.center,
                onMarkerTapped: { id, _ in
                    tappedMarkerID = id
                },
                onMarkerDragEnded: { id, coordinate in
                    guard let index = markers.firstIndex(where: { $0.id == id }) else { return }
                    markers[index].coordinate = coordinate
                }
            )
            Text("赤いマーカーを長押しして移動できます")
            if let tappedMarkerID {
                Text("タップしたマーカー: \(tappedMarkerID.uuidString.prefix(8))")
                    .font(.caption)
            }
            if let destination = markers.first {
                Text(String(format: "緯度 %.5f / 経度 %.5f", destination.coordinate.latitude, destination.coordinate.longitude))
                    .monospacedDigit()
                    .padding(.bottom)
            }
        }
    }

    private static func markerImage(color: UIColor) -> UIImage {
        let configuration = UIImage.SymbolConfiguration(pointSize: 36)
        return UIImage(systemName: "mappin.circle.fill", withConfiguration: configuration)?
            .withTintColor(color, renderingMode: .alwaysOriginal) ?? UIImage()
    }
}
