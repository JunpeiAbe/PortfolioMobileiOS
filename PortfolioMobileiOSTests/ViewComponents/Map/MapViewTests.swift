import CoreLocation
import Foundation
import MapKit
import SwiftUI
import Testing
import UIKit
@testable import PortfolioMobileiOS

// SwiftUIにも同名の型があるため、アプリ側のマーカー・Annotationを明示する。
private typealias MapMarker = PortfolioMobileiOS.MapMarker
private typealias MapAnnotation = PortfolioMobileiOS.MapAnnotation

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MapViewTests {
    private let center = CLLocationCoordinate2D(latitude: 35.6812, longitude: 139.7671)

    @Test func updatesMarkersByIDAndConfiguresImagesAndDragging() throws {
        let mapView = MKMapView()
        let coordinator = MapView.Coordinator()
        let movable = marker(draggable: true)
        let fixed = marker()
        coordinator.update(mapView, markers: [movable, fixed], circleCenter: nil) { _, _ in }
        let annotation = try #require(annotation(id: movable.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        let fixedAnnotation = try #require(self.annotation(id: fixed.id, in: mapView))
        let fixedView = try #require(coordinator.mapView(mapView, viewFor: fixedAnnotation))

        #expect(view.isDraggable)
        #expect(!fixedView.isDraggable)
        #expect(view.image == movable.image)
        #expect(view.centerOffset.y == -movable.image.size.height / 2)

        var updated = movable
        updated.coordinate.latitude += 0.001
        updated.image = image(width: 40)
        updated.isDraggable = false
        coordinator.update(mapView, markers: [updated], circleCenter: nil) { _, _ in }

        #expect(mapView.annotations.count == 1)
        #expect(self.annotation(id: movable.id, in: mapView) === annotation)
        #expect(annotation.coordinate.latitude == updated.coordinate.latitude)
        let updatedView = try #require(coordinator.mapView(mapView, viewFor: annotation))
        #expect(updatedView.image == updated.image)
        #expect(!updatedView.isDraggable)
    }

    @Test func dragReturnsIDAndFinalCoordinateToLatestCallbackOnce() throws {
        let mapView = MKMapView()
        var oldCallbackCount = 0
        var results: [(UUID, CLLocationCoordinate2D)] = []
        let coordinator = MapView.Coordinator()
        let marker = marker(draggable: true)
        coordinator.update(mapView, markers: [marker], circleCenter: center) { _, _ in oldCallbackCount += 1 }
        let annotation = try #require(annotation(id: marker.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        coordinator.mapView(mapView, annotationView: view, didChange: .starting, fromOldState: .none)
        let moved = CLLocationCoordinate2D(latitude: 35.683, longitude: 139.769)
        annotation.coordinate = moved

        // ドラッグ中の再描画でも、移動中の座標を古い入力値で上書きしない。
        coordinator.update(mapView, markers: [marker], circleCenter: center) { id, coordinate in
            results.append((id, coordinate))
        }
        #expect(annotation.coordinate.latitude == moved.latitude)
        coordinator.mapView(mapView, annotationView: view, didChange: .ending, fromOldState: .dragging)
        coordinator.mapView(mapView, annotationView: view, didChange: .ending, fromOldState: .dragging)

        #expect(oldCallbackCount == 0)
        #expect(results.count == 1)
        #expect(results.first?.0 == marker.id)
        #expect(results.first?.1.latitude == moved.latitude)
        #expect(results.first?.1.longitude == moved.longitude)
        #expect(view.dragState == .none)
        let circle = try #require(mapView.overlays.first as? MKCircle)
        #expect(circle.coordinate.latitude == center.latitude)
        #expect(circle.coordinate.longitude == center.longitude)
    }

    @Test func fixedMarkerDoesNotSendDragCompletion() throws {
        let mapView = MKMapView()
        var callbackCount = 0
        let coordinator = MapView.Coordinator()
        let marker = marker()
        coordinator.update(mapView, markers: [marker], circleCenter: nil) { _, _ in callbackCount += 1 }
        let annotation = try #require(annotation(id: marker.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))

        coordinator.mapView(mapView, annotationView: view, didChange: .starting, fromOldState: .none)
        coordinator.mapView(mapView, annotationView: view, didChange: .ending, fromOldState: .dragging)

        #expect(!view.isDraggable)
        #expect(callbackCount == 0)
    }

    @Test func cancelledDragRestoresCoordinateWithoutCompletion() throws {
        let mapView = MKMapView()
        var callbackCount = 0
        let coordinator = MapView.Coordinator()
        let original = marker(draggable: true)
        coordinator.update(mapView, markers: [original], circleCenter: nil) { _, _ in callbackCount += 1 }
        let annotation = try #require(annotation(id: original.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        coordinator.mapView(mapView, annotationView: view, didChange: .starting, fromOldState: .none)
        let movedLatitude = original.coordinate.latitude + 0.002
        annotation.coordinate.latitude = movedLatitude
        coordinator.update(mapView, markers: [original], circleCenter: nil) { _, _ in callbackCount += 1 }
        #expect(annotation.coordinate.latitude == movedLatitude)
        #expect(view.isDraggable)
        #expect(view.image == original.image)

        coordinator.mapView(mapView, annotationView: view, didChange: .canceling, fromOldState: .dragging)

        #expect(annotation.coordinate.latitude == original.coordinate.latitude)
        #expect(annotation.coordinate.longitude == original.coordinate.longitude)
        #expect(view.image == original.image)
        #expect(view.isDraggable)
        #expect(view.dragState == .none)
        #expect(callbackCount == 0)
    }

    @Test func removingDraggedMarkerDoesNotSendCompletion() throws {
        let mapView = MKMapView()
        var callbackCount = 0
        let coordinator = MapView.Coordinator()
        let marker = marker(draggable: true)
        coordinator.update(mapView, markers: [marker], circleCenter: nil) { _, _ in callbackCount += 1 }
        let annotation = try #require(annotation(id: marker.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        coordinator.mapView(mapView, annotationView: view, didChange: .starting, fromOldState: .none)
        coordinator.update(mapView, markers: [], circleCenter: nil) { _, _ in callbackCount += 1 }

        coordinator.mapView(mapView, annotationView: view, didChange: .ending, fromOldState: .dragging)

        #expect(mapView.annotations.isEmpty)
        #expect(callbackCount == 0)
    }

    @Test func circleHas200MeterRadiusAndOnlyOwnedOverlayIsUpdated() throws {
        let mapView = MKMapView()
        let coordinator = MapView.Coordinator()
        let otherOverlay = MKCircle(center: center, radius: 50)
        mapView.addOverlay(otherOverlay)
        coordinator.update(mapView, markers: [], circleCenter: center) { _, _ in }
        let first = try #require(mapView.overlays.compactMap { $0 as? MKCircle }.first { $0 !== otherOverlay })
        #expect(abs(first.radius - 200) < 0.001)

        coordinator.update(mapView, markers: [], circleCenter: center) { _, _ in }
        #expect(mapView.overlays.contains { $0 === first })
        let moved = CLLocationCoordinate2D(latitude: center.latitude + 0.001, longitude: center.longitude)
        coordinator.update(mapView, markers: [], circleCenter: moved) { _, _ in }
        #expect(!mapView.overlays.contains { $0 === first })
        let updated = try #require(mapView.overlays.compactMap { $0 as? MKCircle }.first { $0 !== otherOverlay })
        #expect(updated.coordinate.latitude == moved.latitude)

        let renderer = try #require(coordinator.mapView(mapView, rendererFor: updated) as? MKCircleRenderer)
        #expect(renderer.strokeColor == UIColor.systemRed)
        #expect(renderer.fillColor == UIColor.systemBlue.withAlphaComponent(0.15))
        coordinator.update(mapView, markers: [], circleCenter: nil) { _, _ in }
        #expect(mapView.overlays.count == 1)
        #expect(mapView.overlays.first === otherOverlay)
    }

    @Test func invalidCoordinatesAreNotAddedToMapKit() {
        let mapView = MKMapView()
        let coordinator = MapView.Coordinator()
        var invalid = marker()
        invalid.coordinate.latitude = 100

        coordinator.update(mapView, markers: [invalid], circleCenter: invalid.coordinate) { _, _ in }

        #expect(mapView.annotations.isEmpty)
        #expect(mapView.overlays.isEmpty)
    }

    @Test func detachClearsDelegate() {
        let mapView = MKMapView()
        let coordinator = MapView.Coordinator()
        mapView.delegate = coordinator
        coordinator.update(mapView, markers: [marker()], circleCenter: center) { _, _ in }

        coordinator.detach(from: mapView)

        #expect(mapView.delegate == nil)
    }

    @Test func swiftUIHostsMapAndKeepsCameraOnRedraw() async throws {
        let initialRegion = MKCoordinateRegion(center: center, latitudinalMeters: 900, longitudinalMeters: 900)
        let marker = marker(draggable: true)
        let host = UIHostingController(rootView: MapView(
            initialRegion: initialRegion,
            markers: [marker],
            circleCenter: center,
            onMarkerDragEnded: { _, _ in }
        ))
        // SwiftUIの描画を開始するため、HostingControllerを実際のWindowへ関連付ける。
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousKeyWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try await waitForTasks()
        host.view.layoutIfNeeded()
        let mapView = try #require(findMap(in: host.view))
        let annotation = try #require(self.annotation(id: marker.id, in: mapView))
        let displayedRegion = mapView.region
        #expect(!mapView.showsUserLocation)
        #expect(mapView.overlays.count == 1)

        host.rootView = MapView(
            initialRegion: MKCoordinateRegion(center: .init(latitude: 34, longitude: 135), span: initialRegion.span),
            markers: [marker],
            circleCenter: nil,
            onMarkerDragEnded: { _, _ in }
        )
        try await waitForTasks()
        host.view.layoutIfNeeded()

        #expect(findMap(in: host.view) === mapView)
        #expect(self.annotation(id: marker.id, in: mapView) === annotation)
        #expect(abs(mapView.region.center.latitude - displayedRegion.center.latitude) < 0.000001)
        #expect(abs(mapView.region.center.longitude - displayedRegion.center.longitude) < 0.000001)
        #expect(mapView.overlays.isEmpty)
    }

    @Test(arguments: [false, true])
    func tapReturnsUUIDAndCoordinateOnEveryTapToLatestCallback(draggable: Bool) throws {
        let mapView = MKMapView()
        var oldCallbackCount = 0
        var results: [(UUID, CLLocationCoordinate2D)] = []
        let coordinator = MapView.Coordinator()
        let marker = marker(draggable: draggable)
        coordinator.update(
            mapView,
            markers: [marker],
            circleCenter: nil,
            onMarkerTapped: { _, _ in oldCallbackCount += 1 },
            onMarkerDragEnded: { _, _ in }
        )
        let annotation = try #require(annotation(id: marker.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        let installedTap = try #require(view.gestureRecognizers?.first { $0.delegate === coordinator } as? UITapGestureRecognizer)
        #expect(!installedTap.cancelsTouchesInView)
        #expect(coordinator.gestureRecognizer(installedTap, shouldRequireFailureOf: UILongPressGestureRecognizer()))
        #expect(!coordinator.gestureRecognizer(installedTap, shouldRequireFailureOf: UITapGestureRecognizer()))
        #expect(coordinator.gestureRecognizer(installedTap, shouldRecognizeSimultaneouslyWith: UITapGestureRecognizer()))
        coordinator.update(
            mapView,
            markers: [marker],
            circleCenter: nil,
            onMarkerTapped: { id, coordinate in results.append((id, coordinate)) },
            onMarkerDragEnded: { _, _ in }
        )

        let tap = CompletedMarkerTap()
        view.addGestureRecognizer(tap)
        view.setSelected(true, animated: false)
        coordinator.markerTapped(tap)
        annotation.coordinate.latitude += 0.001
        coordinator.markerTapped(tap)

        #expect(oldCallbackCount == 0)
        #expect(results.count == 2)
        #expect(results.allSatisfy { $0.0 == marker.id })
        #expect(results.first?.1.latitude == marker.coordinate.latitude)
        #expect(results.last?.1.latitude == annotation.coordinate.latitude)
        #expect(view.isSelected)
    }

    @Test func reusedAnnotationViewKeepsOneTapRecognizerAndReportsNewMarker() throws {
        let mapView = ReusingAnnotationMapView()
        let coordinator = MapView.Coordinator()
        let first = marker()
        let second = marker(draggable: true)
        var tappedID: UUID?
        coordinator.update(
            mapView,
            markers: [first, second],
            circleCenter: nil,
            onMarkerTapped: { id, _ in tappedID = id },
            onMarkerDragEnded: { _, _ in }
        )
        let firstAnnotation = try #require(annotation(id: first.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: firstAnnotation))
        let installedTap = try #require(view.gestureRecognizers?.first { $0.delegate === coordinator })
        mapView.reusableView = view

        let secondAnnotation = try #require(annotation(id: second.id, in: mapView))
        let reusedView = try #require(coordinator.mapView(mapView, viewFor: secondAnnotation))
        #expect(reusedView === view)
        #expect(reusedView.isDraggable)
        #expect(reusedView.gestureRecognizers?.filter { $0.delegate === coordinator }.count == 1)
        #expect(reusedView.gestureRecognizers?.contains { $0 === installedTap } == true)

        let tap = CompletedMarkerTap()
        reusedView.addGestureRecognizer(tap)
        coordinator.markerTapped(tap)
        #expect(tappedID == second.id)
    }

    @Test func tapDoesNotNotifyWhileDragging() throws {
        let mapView = MKMapView()
        var tapCount = 0
        let coordinator = MapView.Coordinator()
        let marker = marker(draggable: true)
        coordinator.update(
            mapView,
            markers: [marker],
            circleCenter: nil,
            onMarkerTapped: { _, _ in tapCount += 1 },
            onMarkerDragEnded: { _, _ in }
        )
        let annotation = try #require(annotation(id: marker.id, in: mapView))
        let view = try #require(coordinator.mapView(mapView, viewFor: annotation))
        let tap = CompletedMarkerTap()
        view.addGestureRecognizer(tap)

        coordinator.mapView(mapView, annotationView: view, didChange: .starting, fromOldState: .none)
        coordinator.markerTapped(tap)
        #expect(tapCount == 0)
        coordinator.mapView(mapView, annotationView: view, didChange: .canceling, fromOldState: .dragging)
        coordinator.markerTapped(tap)
        #expect(tapCount == 1)
    }

    @Test func tapIgnoresReplacedAnnotations() throws {
        let mapView = MKMapView()
        var tapCount = 0
        let coordinator = MapView.Coordinator()
        let marker = marker()
        let onTap: (UUID, CLLocationCoordinate2D) -> Void = { _, _ in tapCount += 1 }
        coordinator.update(mapView, markers: [marker], circleCenter: nil, onMarkerTapped: onTap) { _, _ in }
        let oldAnnotation = try #require(annotation(id: marker.id, in: mapView))
        let oldView = try #require(coordinator.mapView(mapView, viewFor: oldAnnotation))
        let oldTap = CompletedMarkerTap()
        oldView.addGestureRecognizer(oldTap)

        coordinator.update(mapView, markers: [], circleCenter: nil, onMarkerTapped: onTap) { _, _ in }
        coordinator.update(mapView, markers: [marker], circleCenter: nil, onMarkerTapped: onTap) { _, _ in }
        coordinator.markerTapped(oldTap)
        #expect(tapCount == 0)

        let currentAnnotation = try #require(annotation(id: marker.id, in: mapView))
        let currentView = try #require(coordinator.mapView(mapView, viewFor: currentAnnotation))
        let currentTap = CompletedMarkerTap()
        currentView.addGestureRecognizer(currentTap)
        coordinator.markerTapped(currentTap)
        #expect(tapCount == 1)
    }

    private func marker(id: UUID = UUID(), draggable: Bool = false) -> MapMarker {
        MapMarker(id: id, coordinate: center, image: image(width: 24), isDraggable: draggable)
    }

    private func image(width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: 36)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemRed.setFill()
            context.cgContext.fill(CGRect(origin: .zero, size: size))
        }
    }

    private func annotation(id: UUID, in mapView: MKMapView) -> MapAnnotation? {
        mapView.annotations.compactMap { $0 as? MapAnnotation }.first { $0.id == id }
    }

    private func findMap(in view: UIView) -> MKMapView? {
        if let mapView = view as? MKMapView { return mapView }
        return view.subviews.lazy.compactMap { findMap(in: $0) }.first
    }
}

/// 実際のタッチ入力なしで、タップ完了後の通知経路を検証する。
@MainActor
private final class CompletedMarkerTap: UITapGestureRecognizer {
    override var state: UIGestureRecognizer.State {
        get { .ended }
        set {}
    }
}

/// MapKitの再利用キューから同じViewが返る状況を、画面スクロールなしで再現する。
@MainActor
private final class ReusingAnnotationMapView: MKMapView {
    var reusableView: MKAnnotationView?

    override func dequeueReusableAnnotationView(withIdentifier identifier: String) -> MKAnnotationView? {
        reusableView
    }
}
