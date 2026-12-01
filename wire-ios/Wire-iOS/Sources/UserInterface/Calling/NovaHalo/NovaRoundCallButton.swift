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

final class NovaRoundCallButton: UIControl {

    enum Style: Equatable {
        case normal
        case selected
        case destructive
        case primary
    }

    var style: Style = .normal {
        didSet {
            if style != oldValue {
                isSelected = style == .selected
                updateAppearance()
            }
        }
    }

    var isCompact = false {
        didSet {
            if isCompact != oldValue {
                invalidateIntrinsicContentSize()
                setNeedsLayout()
            }
        }
    }

    var image: UIImage? {
        didSet { iconView.image = image?.withRenderingMode(.alwaysTemplate) }
    }

    var title: String = "" {
        didSet {
            caption.text = title
            accessibilityLabel = title
        }
    }

    private let circle = UIView()
    private let gradient = CAGradientLayer()
    private let iconView = UIImageView()
    private let pressOverlay = UIView()
    private let caption = UILabel()
    private let feedback = UIImpactFeedbackGenerator(style: .light)

    private let labelSpacing: CGFloat = 8
    /// Grok NIEDRIG 11: Zeilenhöhe folgt der (gedeckelten) Dynamic-Type-Schrift.
    private var labelHeight: CGFloat { ceil(caption.font.lineHeight) }
    /// Beschriftung darf seitlich über den Kreis hinausragen („Zurückrufen“, „Lautsprecher“).
    private let captionOverhang: CGFloat = 10

    private var diameter: CGFloat {
        if traitCollection.horizontalSizeClass == .regular {
            return isCompact ? 76 : 84
        }
        return isCompact ? 64 : 72
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: diameter, height: diameter + labelSpacing + labelHeight)
    }

    override var isHighlighted: Bool {
        didSet {
            if isHighlighted != oldValue { updatePressedAppearance(animated: true) }
        }
    }

    override var isEnabled: Bool {
        didSet {
            if !isEnabled { isHighlighted = false }
            alpha = isEnabled ? 1 : 0.4
            updateAccessibilityTraits()
        }
    }

    override var isSelected: Bool {
        didSet {
            if isSelected != oldValue { updateAppearance() }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureViews()
    }

    convenience init(title: String, image: UIImage?, style: Style = .normal) {
        self.init(frame: .zero)
        // Gerätetest 02.12. (Verpasst: leere graue Kreise): `didSet` läuft im eigenen Initialisierer nicht –
        // Titel, Symbol und Stil daher ausdrücklich anwenden.
        self.title = title
        self.image = image
        self.style = style
        caption.text = title
        accessibilityLabel = title
        iconView.image = image?.withRenderingMode(.alwaysTemplate)
        isSelected = style == .selected
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureViews()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass
            || previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        circle.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        circle.center = CGPoint(x: bounds.midX, y: bounds.minY + diameter / 2)
        circle.layer.cornerRadius = diameter / 2

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = circle.bounds
        CATransaction.commit()

        let iconSide: CGFloat = 28
        iconView.bounds = CGRect(x: 0, y: 0, width: iconSide, height: iconSide)
        iconView.center = CGPoint(x: circle.bounds.midX, y: circle.bounds.midY)
        pressOverlay.frame = circle.bounds

        caption.frame = CGRect(
            x: bounds.minX - captionOverhang,
            y: bounds.minY + diameter + labelSpacing,
            width: bounds.width + 2 * captionOverhang,
            height: labelHeight
        )
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard isEnabled, super.beginTracking(touch, with: event) else { return false }
        isHighlighted = true
        feedback.impactOccurred()
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let shouldContinue = super.continueTracking(touch, with: event) && isEnabled
        isHighlighted = shouldContinue && point(inside: touch.location(in: self), with: event)
        return shouldContinue
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        isHighlighted = false
        super.endTracking(touch, with: event)
    }

    override func cancelTracking(with event: UIEvent?) {
        isHighlighted = false
        super.cancelTracking(with: event)
    }

    override func accessibilityActivate() -> Bool {
        guard isEnabled else { return false }
        feedback.impactOccurred()
        sendActions(for: .touchUpInside)
        return true
    }

    private func configureViews() {
        isAccessibilityElement = true
        accessibilityLabel = title

        circle.isUserInteractionEnabled = false
        circle.clipsToBounds = true

        gradient.colors = [
            UIColor(red: 63.0 / 255, green: 208.0 / 255, blue: 201.0 / 255, alpha: 1).cgColor,
            UIColor(red: 58.0 / 255, green: 123.0 / 255, blue: 1, alpha: 1).cgColor
        ]
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        circle.layer.addSublayer(gradient)

        iconView.contentMode = .scaleAspectFit
        circle.addSubview(iconView)

        pressOverlay.backgroundColor = UIColor(white: 0, alpha: 0.16)
        pressOverlay.alpha = 0
        circle.addSubview(pressOverlay)

        caption.isUserInteractionEnabled = false
        caption.isAccessibilityElement = false
        caption.font = UIFontMetrics(forTextStyle: .caption1)
            .scaledFont(for: .systemFont(ofSize: 12, weight: .medium), maximumPointSize: 16)
        caption.adjustsFontForContentSizeCategory = true
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.7
        caption.textColor = UIColor(white: 1, alpha: 0.85)
        caption.textAlignment = .center
        caption.numberOfLines = 1
        caption.lineBreakMode = .byTruncatingTail

        addSubview(circle)
        addSubview(caption)

        alpha = isEnabled ? 1 : 0.4
        updateAppearance()
    }

    private func updateAppearance() {
        let appearance = isSelected ? Style.selected : style

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        gradient.isHidden = appearance != .primary
        circle.layer.borderWidth = appearance == .normal ? 1 : 0
        circle.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
        iconView.tintColor = .white

        switch appearance {
        case .normal:
            circle.backgroundColor = UIColor(white: 1, alpha: 0.10)
        case .selected:
            circle.backgroundColor = .white
            iconView.tintColor = UIColor(red: 10.0 / 255, green: 12.0 / 255, blue: 15.0 / 255, alpha: 1)
        case .destructive:
            circle.backgroundColor = UIColor(red: 240.0 / 255, green: 84.0 / 255, blue: 95.0 / 255, alpha: 1)
        case .primary:
            circle.backgroundColor = .clear
        }

        CATransaction.commit()
        updateAccessibilityTraits()
    }

    private func updatePressedAppearance(animated: Bool) {
        let pressed = isEnabled && isHighlighted
        let changes = {
            self.circle.transform = pressed ? CGAffineTransform(scaleX: 0.94, y: 0.94) : .identity
            self.pressOverlay.alpha = pressed ? 1 : 0
        }

        if animated && window != nil {
            UIView.animate(
                withDuration: 0.12,
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction],
                animations: changes
            )
        } else {
            changes()
        }
    }

    private func updateAccessibilityTraits() {
        var traits: UIAccessibilityTraits = .button
        if style == .selected || isSelected { traits.insert(.selected) }
        if !isEnabled { traits.insert(.notEnabled) }
        accessibilityTraits = traits
    }
}
