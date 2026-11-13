import CoreLocation
import Foundation
import MapKit
import UIKit

extension MapView {
    /// SwiftUIとMKMapViewの間を仲介するDelegate。
    /// SwiftUIのViewが再生成されても、表示中のマーカー・円・ドラッグ状態を保持する。
    @MainActor
    final class Coordinator: NSObject {
        /// マーカーIDとMapKit上のAnnotationの対応表。同じIDなら既存のAnnotationを更新する。
        private var annotationsByID: [UUID: MapAnnotation] = [:]
        /// このMapViewが追加した200mの円。他のOverlayを削除せず、この円だけを更新するために保持する。
        private var circle: MKCircle?
        /// updateで設定する移動確定の通知先。初回updateまでは何も通知しない。
        private var onMarkerDragEnded: (UUID, CLLocationCoordinate2D) -> Void = { _, _ in }
        /// updateで設定するタップの通知先。未指定の場合もドラッグは通常どおり利用できる。
        private var onMarkerTapped: ((UUID, CLLocationCoordinate2D) -> Void)?
        /// ドラッグ対象と開始位置を保持する。取消時の復元と、再描画による座標上書きの防止に使う。
        private var drag: (
            // 操作対象のAnnotation。同じIDで作り直された別のAnnotationとは区別する。
            annotation: MapAnnotation,
            // ドラッグが取り消された場合に戻す座標。
            startCoordinate: CLLocationCoordinate2D
        )?

        /// MapViewのmakeUIView・updateUIViewから呼ばれ、SwiftUIの入力をマップへ反映する。
        /// 更新するのは通知先・マーカー・円で、地図の表示範囲やズームは変更しない。
        func update(
            _ mapView: MKMapView,
            markers: [MapMarker],
            circleCenter: CLLocationCoordinate2D?,
            onMarkerTapped: ((UUID, CLLocationCoordinate2D) -> Void)? = nil,
            onMarkerDragEnded: @escaping (UUID, CLLocationCoordinate2D) -> Void
        ) {
            // SwiftUIの再描画後も、最新のState・Bindingを参照するクロージャへ通知する。
            self.onMarkerDragEnded = onMarkerDragEnded
            self.onMarkerTapped = onMarkerTapped
            updateMarkers(markers, on: mapView)
            updateCircle(center: circleCenter, on: mapView)
        }

        /// IDを使ってマーカーを追加・更新・削除する。全件を作り直さず、操作中のAnnotationを維持する。
        private func updateMarkers(_ markers: [MapMarker], on mapView: MKMapView) {
            // MapKitへ無効な緯度・経度を渡さないようにし、有効な入力に存在しなくなったIDを探す。
            let validMarkers = markers.filter { CLLocationCoordinate2DIsValid($0.coordinate) }
            let markerIDs = Set(validMarkers.map(\.id))
            let removedIDs = annotationsByID.keys.filter { !markerIDs.contains($0) }
            for id in removedIDs {
                guard let annotation = annotationsByID.removeValue(forKey: id) else { continue }
                if drag?.annotation === annotation {
                    // 操作対象が削除された場合、その後のドラッグ通知を確定操作として扱わない。
                    drag = nil
                }
                mapView.removeAnnotation(annotation)
            }

            for marker in validMarkers {
                if let annotation = annotationsByID[marker.id] {
                    if drag?.annotation === annotation {
                        // ドラッグ中の座標を古い入力で上書きしない。
                        // 画像・移動可否は、呼び出し側でも操作中に変更しない前提とする。
                        continue
                    }
                    if !sameCoordinate(annotation.coordinate, marker.coordinate) {
                        // 座標が変わった時だけ代入し、不要なKVO通知・表示位置の更新を避ける。
                        annotation.coordinate = marker.coordinate
                    }
                    annotation.update(from: marker)
                    if let view = mapView.view(for: annotation) {
                        // すでに表示中のViewへ画像・移動可否を反映する。
                        // 画面外のマーカーは、表示が必要になった時にviewForで設定する。
                        configure(view, for: annotation)
                    }
                } else {
                    // 未登録のIDだけAnnotationを作る。表示用のViewの生成はMapKitがDelegateへ要求する。
                    let annotation = MapAnnotation(marker: marker)
                    annotationsByID[marker.id] = annotation
                    mapView.addAnnotation(annotation)
                }
            }
        }

        /// 指定座標を中心とする半径200mの円を同期する。マーカーの移動とは独立して更新する。
        private func updateCircle(center: CLLocationCoordinate2D?, on mapView: MKMapView) {
            guard let center, CLLocationCoordinate2DIsValid(center) else {
                // 中心が未指定・無効なら、このCoordinatorが管理している円だけを非表示にする。
                if let circle {
                    mapView.removeOverlay(circle)
                    self.circle = nil
                }
                return
            }
            if let circle, sameCoordinate(circle.coordinate, center) {
                // 中心が同じ場合は既存の円を維持し、不要な削除・追加を避ける。
                return
            }
            if let circle {
                mapView.removeOverlay(circle)
            }
            // 中心が変わった場合は円を差し替える。道路より上のOverlayレイヤーへ追加する。
            let circle = MKCircle(center: center, radius: 200)
            self.circle = circle
            mapView.addOverlay(circle, level: .aboveRoads)
        }

        /// 新規・再利用・更新時に共通の表示設定を適用する。
        /// 再利用されたViewに前のマーカーの画像・移動可否が残らないよう、毎回設定する。
        private func configure(_ view: MKAnnotationView, for annotation: MapAnnotation) {
            view.annotation = annotation
            view.image = annotation.image
            // Viewの中心から画像の高さの半分だけ上へずらし、画像の下端中央を座標に重ねる。
            view.centerOffset = CGPoint(x: 0, y: -annotation.image.size.height / 2)
            view.isDraggable = annotation.isDraggable
            // 吹き出しは使用せず、画像マーカーだけを表示する。
            view.canShowCallout = false
        }

        /// Viewの新規生成時だけ、タップ通知用のGestureRecognizerを追加する。
        /// 再利用・表示更新ではconfigureだけを呼ぶため、名前の管理や重複確認は不要。
        private func makeAnnotationView(for annotation: MapAnnotation, reuseIdentifier: String) -> MKAnnotationView {
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: reuseIdentifier)
            let tap = UITapGestureRecognizer(target: self, action: #selector(markerTapped(_:)))
            // MapKit側にもタッチを届け、マーカーの選択や長押しドラッグを維持する。
            tap.cancelsTouchesInView = false
            tap.delegate = self
            view.addGestureRecognizer(tap)
            return view
        }

        /// GestureRecognizerからタップ完了時に呼ばれる。固定・移動可能の両方のマーカーを通知する。
        @objc func markerTapped(_ recognizer: UITapGestureRecognizer) {
            guard recognizer.state == .ended,
                  drag == nil,
                  let view = recognizer.view as? MKAnnotationView,
                  let annotation = view.annotation as? MapAnnotation,
                  annotationsByID[annotation.id] === annotation else { return }
            // 選択解除を行わず、MapKitの長押しドラッグに必要な選択状態を維持する。
            onMarkerTapped?(annotation.id, annotation.coordinate)
        }

        /// 確定・取消に共通の後処理。ドラッグ状態を解除して通常表示へ戻す。
        private func finishDrag(view: MKAnnotationView) {
            // Viewの状態変更による追加通知を、同じドラッグの再確定として扱わないよう先に解除する。
            drag = nil
            view.setDragState(.none, animated: true)
        }

        /// MapViewのdismantleUIViewから呼ばれる終了処理。
        /// MKMapViewとCoordinatorを一緒に破棄する前提で、Delegateの関連付けだけを解除する。
        func detach(from mapView: MKMapView) {
            mapView.delegate = nil
        }

        /// 緯度・経度が完全に一致するかを確認する。距離や誤差範囲による比較は行わない。
        private func sameCoordinate(_ lhs: CLLocationCoordinate2D, _ rhs: CLLocationCoordinate2D) -> Bool {
            lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
        }
    }
}

extension MapView.Coordinator: MKMapViewDelegate {
    /// マーカーの表示が必要になった時などにMapKitから呼ばれるDelegate。
    /// 再利用できるViewがあれば使い、なければ生成して、画像と移動可否を設定する。
    func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
        // 独自のMapAnnotation以外はカスタマイズせず、MapKit側の処理に任せる。
        guard let annotation = annotation as? MapAnnotation else { return nil }
        let identifier = "MapMarker"
        let view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
            ?? makeAnnotationView(for: annotation, reuseIdentifier: identifier)
        configure(view, for: annotation)
        return view
    }

    /// マーカーのドラッグ状態が変わった時にMapKitから呼ばれるDelegate。
    /// 開始・確定・取消を処理し、座標の通知は確定した時だけ行う。
    func mapView(
        _ mapView: MKMapView,
        annotationView view: MKAnnotationView,
        didChange newState: MKAnnotationView.DragState,
        fromOldState oldState: MKAnnotationView.DragState
    ) {
        // 削除済み、または同じIDで置き換わった古いAnnotationからの通知は処理しない。
        guard let annotation = view.annotation as? MapAnnotation,
              annotationsByID[annotation.id] === annotation else { return }
        switch newState {
        case .starting:
            guard annotation.isDraggable else { return }
            // 取消に備えて開始位置を記録し、画像Viewをドラッグ中の状態へ進める。
            drag = (annotation, annotation.coordinate)
            view.setDragState(.dragging, animated: true)
        case .ending:
            guard let drag, drag.annotation === annotation else { return }
            // MapKitがAnnotationへ反映した最終座標を取り出し、終了処理後に呼び出し元へ返す。
            // 呼び出し元では、この座標をSwiftUI側のmarkersにも反映する。
            let coordinate = annotation.coordinate
            finishDrag(view: view)
            onMarkerDragEnded(annotation.id, coordinate)
        case .canceling:
            guard let drag, drag.annotation === annotation else { return }
            // 取消では開始位置へ戻して終了する。移動確定のコールバックは呼ばない。
            annotation.coordinate = drag.startCoordinate
            finishDrag(view: view)
        case .none, .dragging:
            // 待機中・移動途中は追加処理を行わず、確定・取消の通知を待つ。
            break
        @unknown default:
            break
        }
    }

    /// Overlayを描画する時にMapKitから呼ばれるDelegate。
    /// MKCircleには赤い枠線と半透明の青い塗りを設定し、それ以外には汎用Rendererを返す。
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        guard let circle = overlay as? MKCircle else {
            return MKOverlayRenderer(overlay: overlay)
        }
        let renderer = MKCircleRenderer(circle: circle)
        renderer.strokeColor = .systemRed
        renderer.fillColor = UIColor.systemBlue.withAlphaComponent(0.15)
        return renderer
    }
}

extension MapView.Coordinator: UIGestureRecognizerDelegate {
    /// 独自タップの認識でMapKit側の選択処理などを妨げないよう、同時認識を許可する。
    /// このDelegateを設定するのは新規Viewに追加した専用タップだけなので、名前による識別は不要。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    /// 相手が長押しの場合は、その認識が失敗した時だけ独自タップの認識を許可する。
    /// すぐ指を離せばタップを通知し、長押しが成立した場合はドラッグだけを処理する。
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        otherGestureRecognizer is UILongPressGestureRecognizer
    }
}
