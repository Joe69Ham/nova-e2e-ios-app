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

/// Center behind the avatar. Set `circleDiameter` to the avatar's diameter when
/// the halo view itself occupies a larger area.
final class NovaHaloView: UIView {

    enum Mode: Equatable {
        case ringing
        case active
        case dimmed
    }

    var mode: Mode = .active {
        didSet {
            if mode != oldValue { updateAppearance() }
        }
    }

    /// A value of zero uses the shorter side of `bounds`.
    var circleDiameter: CGFloat = 0 {
        didSet {
            if circleDiameter != oldValue { setNeedsLayout() }
        }
    }

    private static let turquoise = UIColor(
        red: 63.0 / 255, green: 208.0 / 255, blue: 201.0 / 255, alpha: 1
    )
    private static let blue = UIColor(
        red: 58.0 / 255, green: 123.0 / 255, blue: 1, alpha: 1
    )

    private let glow = CAGradientLayer()
    private let rim = CAGradientLayer()
    private let rimMask = CAShapeLayer()
    private let orbitReplicator = CAReplicatorLayer()
    private let orbit = CALayer()

    private var avatarRadius: CGFloat = 0
    private var renderedOrbitRadius: CGFloat = 0
    private var renderedDisplayScale: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayers()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func setDiameter(_ diameter: CGFloat) {
        circleDiameter = diameter
    }

    /// Grok NIEDRIG 12: versteckt = keine Animation im Hintergrund.
    override var isHidden: Bool {
        didSet { if isHidden != oldValue { updateAppearance() } }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
        updateAppearance()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let diameter = circleDiameter > 0 && circleDiameter.isFinite
            ? circleDiameter
            : min(bounds.width, bounds.height)
        avatarRadius = max(0, diameter / 2)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if avatarRadius > 0 {
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let rimRadius = avatarRadius + 6
            let rimSide = 2 * (rimRadius + rimMask.lineWidth)
            let glowRadius = max(avatarRadius * 1.36, rimRadius + 18)

            rim.bounds = CGRect(x: 0, y: 0, width: rimSide, height: rimSide)
            rim.position = center
            // Joe 02.12. (eckiges Türkis hinter dem Kreis): Verlaufsflächen zusätzlich rund beschneiden.
            rim.cornerRadius = rimSide / 2
            rim.masksToBounds = true
            rimMask.frame = rim.bounds
            let rimInset = rimSide / 2 - rimRadius
            rimMask.path = UIBezierPath(
                ovalIn: rim.bounds.insetBy(dx: rimInset, dy: rimInset)
            ).cgPath

            glow.bounds = CGRect(x: 0, y: 0, width: 2 * glowRadius, height: 2 * glowRadius)
            glow.position = center
            glow.cornerRadius = glowRadius
            glow.masksToBounds = true
            let innerStop = NSNumber(value: Double(rimRadius / glowRadius))
            glow.locations = [0, innerStop, 1]

            orbitReplicator.frame = bounds
            orbit.position = CGPoint(x: orbitReplicator.bounds.midX, y: orbitReplicator.bounds.midY)
        }

        CATransaction.commit()
        updateAppearance()
    }

    private func configureLayers() {
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = false

        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        // Gerätetest 02.12. (eckiges Türkis): bei `.radial` sind die Radien |end − start| je Achse – mit y = 0.5 war der
        // senkrechte Radius 0 und die ganze Ebene wurde gefüllt. (1, 1) ⇒ Kreis mit halber Kantenlänge.
        glow.endPoint = CGPoint(x: 1, y: 1)
        let glowColor = Self.turquoise.withAlphaComponent(0.35).cgColor
        glow.colors = [glowColor, glowColor, Self.turquoise.withAlphaComponent(0).cgColor]

        rim.startPoint = CGPoint(x: 0, y: 0)
        rim.endPoint = CGPoint(x: 1, y: 1)
        rim.colors = [Self.turquoise.cgColor, Self.blue.cgColor]
        rimMask.fillColor = nil
        rimMask.strokeColor = UIColor.white.cgColor
        rimMask.lineWidth = 3
        rim.mask = rimMask

        orbitReplicator.instanceCount = 3
        orbitReplicator.instanceDelay = 0.4
        orbit.opacity = 0
        orbitReplicator.addSublayer(orbit)

        layer.addSublayer(glow)
        layer.addSublayer(orbitReplicator)
        layer.addSublayer(rim)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reduceMotionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
        updateAppearance()
    }

    @objc private func reduceMotionChanged() {
        updateAppearance()
    }

    private func updateAppearance() {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let hasGeometry = avatarRadius > 0
        let ringing = window != nil && !isHidden && mode == .ringing && !reduceMotion && hasGeometry
        let opacity: Float = mode == .dimmed ? 0.35 : 1

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        rim.isHidden = !hasGeometry
        glow.isHidden = reduceMotion || !hasGeometry
        orbitReplicator.isHidden = !ringing
        rim.opacity = opacity
        glow.opacity = opacity

        if ringing {
            prepareOrbitImage()
            startAnimations()
        } else {
            rim.removeAnimation(forKey: "rotation")
            glow.removeAnimation(forKey: "breathing")
            orbit.removeAnimation(forKey: "outward")
        }

        CATransaction.commit()
    }

    private func prepareOrbitImage() {
        let displayScale = window?.screen.scale ?? max(1, traitCollection.displayScale)
        guard avatarRadius != renderedOrbitRadius || displayScale != renderedDisplayScale else { return }
        renderedOrbitRadius = avatarRadius
        renderedDisplayScale = displayScale

        // Draw at the largest radius for crisp text throughout the expansion.
        let radius = avatarRadius * 1.45
        let side = ceil(2 * (radius + 10))
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = displayScale
        format.opaque = false

        let glyphs = Array(" .·:+*")
        let attributes: [[NSAttributedString.Key: Any]] = glyphs.enumerated().map { index, _ in
            [
                .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .medium),
                .foregroundColor: index.isMultiple(of: 3) ? UIColor.white : Self.turquoise
            ]
        }
        let count = max(12, Int((2 * .pi * avatarRadius / 10).rounded()))
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            for index in 0..<count {
                let glyphIndex = index % glyphs.count
                let glyph = String(glyphs[glyphIndex]) as NSString
                let style = attributes[glyphIndex]
                let glyphSize = glyph.size(withAttributes: style)
                let angle = 2 * CGFloat.pi * CGFloat(index) / CGFloat(count)
                let point = CGPoint(
                    x: side / 2 + cos(angle) * radius - glyphSize.width / 2,
                    y: side / 2 + sin(angle) * radius - glyphSize.height / 2
                )
                glyph.draw(at: point, withAttributes: style)
            }
        }

        orbit.bounds = CGRect(origin: .zero, size: size)
        orbit.contentsScale = displayScale
        orbit.contents = image.cgImage
    }

    private func startAnimations() {
        if rim.animation(forKey: "rotation") == nil {
            let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
            rotation.fromValue = 0
            rotation.toValue = 2 * Double.pi
            rotation.duration = 6
            rotation.repeatCount = .infinity
            rim.add(rotation, forKey: "rotation")
        }

        if glow.animation(forKey: "breathing") == nil {
            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [1, 1.06, 1, 0.94, 1]
            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [0.85, 1, 0.85, 0.70, 0.85]
            let easing = CAMediaTimingFunction(name: .easeInEaseOut)
            for animation in [scale, opacity] {
                animation.keyTimes = [0, 0.25, 0.5, 0.75, 1]
                animation.timingFunctions = Array(repeating: easing, count: 4)
                animation.duration = 1.4
            }

            let breathing = CAAnimationGroup()
            breathing.animations = [scale, opacity]
            breathing.duration = 1.4
            breathing.repeatCount = .infinity
            glow.add(breathing, forKey: "breathing")
        }

        if orbit.animation(forKey: "outward") == nil {
            let expansion = CABasicAnimation(keyPath: "transform.scale")
            expansion.fromValue = 1.0 / 1.45
            expansion.toValue = 1
            expansion.duration = 1.2

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.9
            fade.toValue = 0
            fade.duration = 1.2

            let outward = CAAnimationGroup()
            outward.animations = [expansion, fade]
            outward.duration = 1.2
            outward.repeatCount = .infinity
            outward.beginTime = orbit.convertTime(CACurrentMediaTime(), from: nil) - 0.8
            orbit.add(outward, forKey: "outward")
        }
    }
}
