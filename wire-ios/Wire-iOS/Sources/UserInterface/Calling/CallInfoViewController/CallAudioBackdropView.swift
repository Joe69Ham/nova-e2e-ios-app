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

import CoreImage
import UIKit
import WireDesign

/// Full-screen audio-call background: the profile photo, strongly blurred, with a dark veil.
/// Without a photo, a dark gradient in the Nova colors.
final class CallAudioBackdropView: UIView {

    private let photoView = UIImageView()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    private let dimView = UIView()
    private let gradient = CAGradientLayer()
    /// Nova E2E (Variante D · Halo+Orbit): Zeichen-Quallen der Web-Anmeldeseite, abgedunkelt, statt unscharfem Kontaktfoto.
    private let jellies = NovaWebJelliesView(mode: .auth)
    private let jelliesDim = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true

        photoView.contentMode = .scaleAspectFill
        photoView.clipsToBounds = true
        dimView.backgroundColor = UIColor(white: 0, alpha: 0.42)
        gradient.colors = [
            // #1A1D22 / #24292E / #0B0D10 (UIColor(novaHex:) ist nur in WireDesign sichtbar).
            // Fest dunkel: der Anrufbildschirm hat immer weiße Schrift; `accent900` wäre im hellen Modus weiß.
            UIColor(red: 14 / 255, green: 17 / 255, blue: 21 / 255, alpha: 1).cgColor, // Variante D: dunkler (#0E1115)
            UIColor(red: 16 / 255, green: 20 / 255, blue: 25 / 255, alpha: 1).cgColor,
            UIColor(red: 11 / 255, green: 13 / 255, blue: 16 / 255, alpha: 1).cgColor
        ]
        gradient.locations = [0, 0.55, 1]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)

        jellies.alpha = 0.55
        // Grok MITTEL 9: bei „Bewegung reduzieren“ keine laufenden Quallen
        jellies.isHidden = UIAccessibility.isReduceMotionEnabled
        jelliesDim.backgroundColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 0.35)
        [photoView, blurView, dimView, jellies, jelliesDim].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }
        [jellies, jelliesDim].forEach { $0.isUserInteractionEnabled = false }
        layer.insertSublayer(gradient, at: 0)
        showGradient()

        NSLayoutConstraint.activate([
            photoView.leadingAnchor.constraint(equalTo: leadingAnchor),
            photoView.trailingAnchor.constraint(equalTo: trailingAnchor),
            photoView.topAnchor.constraint(equalTo: topAnchor),
            photoView.bottomAnchor.constraint(equalTo: bottomAnchor),
            blurView.leadingAnchor.constraint(equalTo: leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: trailingAnchor),
            blurView.topAnchor.constraint(equalTo: topAnchor),
            blurView.bottomAnchor.constraint(equalTo: bottomAnchor),
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),
            jellies.leadingAnchor.constraint(equalTo: leadingAnchor),
            jellies.trailingAnchor.constraint(equalTo: trailingAnchor),
            jellies.topAnchor.constraint(equalTo: topAnchor),
            jellies.bottomAnchor.constraint(equalTo: bottomAnchor),
            jelliesDim.leadingAnchor.constraint(equalTo: leadingAnchor),
            jelliesDim.trailingAnchor.constraint(equalTo: trailingAnchor),
            jelliesDim.topAnchor.constraint(equalTo: topAnchor),
            jelliesDim.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradient.frame = bounds
    }

    /// Increases with every `setHeroImage`, so a slower blur of an older image cannot overwrite a newer one.
    private var heroImageGeneration = 0

    static let novaHaloDesign = true

    func setHeroImage(_ image: UIImage?) {
        heroImageGeneration += 1
        // Variante D: dunkler Grund mit Quallen, kein Kontaktfoto im Hintergrund (Foto bleibt im Kreis).
        guard let image, !Self.novaHaloDesign else {
            showGradient()
            return
        }

        gradient.isHidden = true
        photoView.isHidden = false
        blurView.isHidden = false
        dimView.isHidden = false
        // The visual effect view already blurs on top; show the photo at once and swap in the pre-blurred
        // version when it is ready. The Gaussian blur runs off the main thread so the call screen does not stall.
        photoView.image = image
        let generation = heroImageGeneration
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let blurred = CallHeroImageBlur.blurred(image)
            DispatchQueue.main.async {
                guard let self, generation == self.heroImageGeneration else { return }
                self.photoView.image = blurred
            }
        }
    }

    private func showGradient() {
        photoView.image = nil
        photoView.isHidden = true
        blurView.isHidden = true
        dimView.isHidden = true
        gradient.isHidden = false
    }
}

enum CallHeroImageBlur {

    /// `CIContext` is thread-safe; blurring runs on a background queue.
    private static let context = CIContext(options: nil)

    /// Large photos are blurred at this size at most; the result is fully blurred anyway, so detail is not lost.
    private static let maxPixelSide: CGFloat = 512

    static func blurred(_ image: UIImage) -> UIImage {
        guard var ciImage = CIImage(image: image) else { return image }
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return image }
        var radius: CGFloat = 40
        let longestSide = max(ciImage.extent.width, ciImage.extent.height)
        if longestSide > maxPixelSide {
            let scale = maxPixelSide / longestSide
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            radius *= scale
        }
        filter.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage else { return image }
        let cropped = output.cropped(to: ciImage.extent.integral)
        guard let cgImage = context.createCGImage(cropped, from: cropped.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
}
