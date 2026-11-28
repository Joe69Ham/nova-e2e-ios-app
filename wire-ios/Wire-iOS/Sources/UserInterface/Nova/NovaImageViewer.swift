//
// Nova E2E
// Copyright (C) 2026 Avegando AI Labs LLC
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see http://www.gnu.org/licenses/.
//

import UIKit
import WireDataModel

/// Nova E2E (Joe 18.11.2026): Profilbild im Vollbild ansehen – Zoomen mit zwei Fingern oder Doppeltippen,
/// Schließen durch Wischen nach unten oder mit dem Knopf „Schließen“.
final class NovaImageViewer: UIViewController, UIScrollViewDelegate {

    private let image: UIImage
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let closeButton = UIButton(type: .system)

    static func present(image: UIImage, from presenter: UIViewController) {
        let viewer = NovaImageViewer(image: image)
        viewer.modalPresentationStyle = .overFullScreen
        viewer.modalTransitionStyle = .crossDissolve
        presenter.present(viewer, animated: true)
    }

    /// Bilddaten eines Nutzers (groß, sonst Vorschau) – nil ohne Profilbild
    static func profileImage(of user: UserType) -> UIImage? {
        (user.completeImageData ?? user.previewImageData).flatMap(UIImage.init(data:))
    }

    init(image: UIImage) {
        self.image = image
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityLabel = String(localized: "nova.profile.picture.view", defaultValue: "View")
        imageView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(imageView)

        closeButton.setTitle(String(localized: "nova.image.viewer.close", defaultValue: "Close"), for: .normal)
        closeButton.titleLabel?.font = UIFont.preferredFont(forTextStyle: .headline)
        closeButton.titleLabel?.adjustsFontForContentSizeCategory = true
        closeButton.tintColor = .white
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            closeButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            closeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(swipeDown(_:)))
        pan.delegate = self
        view.addGestureRecognizer(pan)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func close() {
        dismiss(animated: true)
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1 {
            scrollView.setZoomScale(1, animated: true)
        } else {
            let punkt = gesture.location(in: imageView)
            let groesse = CGSize(width: scrollView.bounds.width / 2.5, height: scrollView.bounds.height / 2.5)
            scrollView.zoom(to: CGRect(origin: CGPoint(x: punkt.x - groesse.width / 2, y: punkt.y - groesse.height / 2), size: groesse), animated: true)
        }
    }

    /// Nach unten wischen schließt (nur ohne Zoom); kurzes Wischen federt zurück
    @objc private func swipeDown(_ gesture: UIPanGestureRecognizer) {
        let weg = max(0, gesture.translation(in: view).y)
        switch gesture.state {
        case .changed:
            scrollView.transform = CGAffineTransform(translationX: 0, y: weg)
            view.backgroundColor = UIColor.black.withAlphaComponent(max(0.3, 1 - weg / 400))
        case .ended, .cancelled:
            if weg > 120 || gesture.velocity(in: view).y > 900 {
                close()
            } else {
                UIView.animate(withDuration: 0.2) {
                    self.scrollView.transform = .identity
                    self.view.backgroundColor = .black
                }
            }
        default:
            break
        }
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }
}

extension NovaImageViewer: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        return scrollView.zoomScale <= 1 && v.y > abs(v.x)
    }

    /// The full-screen scroll view's own pan can win the touch at zoom 1 (bounce), so swipe-to-close often did nothing.
    /// At zoom 1 let both run; the scroll view has nothing to scroll there.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        otherGestureRecognizer === scrollView.panGestureRecognizer && scrollView.zoomScale <= 1
    }
}
