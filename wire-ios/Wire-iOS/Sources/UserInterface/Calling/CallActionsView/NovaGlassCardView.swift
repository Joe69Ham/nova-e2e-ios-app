//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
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

/// Dieselbe schwebende Glas-Karte wie beim Klingeln (Joe 03.12., „Glasleiste in allen Zuständen“ 07.12.).
/// Eine Implementierung für Klingeln, Audio, laufendes Video und das untere Blatt.
final class NovaGlassCardView: UIView {

    static let radius: CGFloat = 28
    static let borderAlpha: CGFloat = 0.18
    static let contrastBorderAlpha: CGFloat = 0.55
    static let shineAlpha: CGFloat = 0.12
    static let shadowOpacity: Float = 0.25
    static let shadowRadius: CGFloat = 20
    static let shadowOffsetY: CGFloat = 8
    static let innerInset: CGFloat = 16
    static let scrimAlpha: CGFloat = 0.45
    /// „Transparenz reduzieren“: deckend, nicht das Milchglas.
    static let opaqueBackground = UIColor(red: 26 / 255, green: 29 / 255, blue: 34 / 255, alpha: 1)
    static let scrim = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: scrimAlpha)

    private let material = UIVisualEffectView()
    private let shine = CAGradientLayer()

    /// Klingeln setzt Glanz und Schatten nach dem Layout der Elternansicht, sonst nimmt das Glas
    /// den Glanz in den Schnappschuss auf und die bestehenden Referenzen ändern sich.
    /// Das untere Blatt setzt das, damit der Glanz dort sichtbar ist.
    var capturesChromeInLayout = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = Self.shadowOpacity
        layer.shadowRadius = Self.shadowRadius
        layer.shadowOffset = CGSize(width: 0, height: Self.shadowOffsetY)

        material.translatesAutoresizingMaskIntoConstraints = false
        material.clipsToBounds = true
        material.layer.cornerRadius = Self.radius
        material.layer.borderWidth = 1
        material.isUserInteractionEnabled = false
        material.contentView.backgroundColor = Self.scrim
        shine.colors = [
            UIColor(white: 1, alpha: Self.shineAlpha).cgColor,
            UIColor(white: 1, alpha: 0).cgColor
        ]
        shine.startPoint = CGPoint(x: 0.5, y: 0)
        shine.endPoint = CGPoint(x: 0.5, y: 1)
        material.contentView.layer.addSublayer(shine)
        addSubview(material)
        NSLayoutConstraint.activate([
            material.leadingAnchor.constraint(equalTo: leadingAnchor),
            material.trailingAnchor.constraint(equalTo: trailingAnchor),
            material.topAnchor.constraint(equalTo: topAnchor),
            material.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        refreshChrome()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessibilityChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessibilityChanged),
            name: UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if capturesChromeInLayout {
            refreshFrames()
        }
    }

    /// Nach dem Layout der Elternansicht noch einmal, damit Glanz und Schatten
    /// dieselben Maße wie bisher in `CallActionsView.layoutSubviews` bekommen.
    func refreshFrames() {
        material.layer.cornerRadius = Self.radius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shine.frame = CGRect(
            x: 0,
            y: 0,
            width: material.bounds.width,
            height: material.bounds.height * 0.35
        )
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: Self.radius).cgPath
        CATransaction.commit()
    }

    @objc
    private func accessibilityChanged() {
        refreshChrome()
    }

    private func refreshChrome() {
        let borderAlpha = UIAccessibility.isDarkerSystemColorsEnabled ? Self.contrastBorderAlpha : Self.borderAlpha
        material.layer.borderColor = UIColor(white: 1, alpha: borderAlpha).cgColor
        if UIAccessibility.isReduceTransparencyEnabled {
            material.effect = nil
            // Die deckende Farbe liegt auf dieser Ansicht. Ohne Radius bleiben die Ecken eckig.
            // Schatten ist hier aus, deshalb darf die Ansicht die Ecken abschneiden.
            backgroundColor = Self.opaqueBackground
            layer.cornerRadius = Self.radius
            layer.masksToBounds = true
            shine.isHidden = true
            layer.shadowOpacity = 0
        } else {
            backgroundColor = .clear
            layer.cornerRadius = 0
            layer.masksToBounds = false
            material.effect = IconLabelButton.novaGlassMaterial(prefersBlur: true)
            shine.isHidden = false
            layer.shadowOpacity = Self.shadowOpacity
        }
    }
}
