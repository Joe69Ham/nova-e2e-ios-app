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
import WireCommonComponents
import WireDesign

protocol IconLabelButtonInput {
    func icon(forState state: UIControl.State) -> StyleKitIcon
    var label: String { get }
    var accessibilityIdentifier: String { get }
}

class IconLabelButton: ButtonWithLargerHitArea {
    /// Grundgröße (auch Video-/Gruppenleiste im unteren Blatt). Variante D setzt 72/84 pt nur im Audio-Bildschirm
    /// über `updateButtonWidth` (Grok HOCH 3: die Leiste im Blatt ist auf 85 pt Höhe/392 pt Breite ausgelegt).
    private static let width: CGFloat = 64

    /// Variante D: Türkis → Blau (Annehmen, „Mit Video“, Zurückrufen) und Rot (Ablehnen, Auflegen).
    static let novaTurquoise = UIColor(red: 63 / 255, green: 208 / 255, blue: 201 / 255, alpha: 1)
    static let novaBlue = UIColor(red: 58 / 255, green: 123 / 255, blue: 1, alpha: 1)
    static let novaRed = UIColor(red: 240 / 255, green: 84 / 255, blue: 95 / 255, alpha: 1)
    /// Joe 03.12.: Neutrale Knöpfe. Farbtönung auf dem Glas, nicht die volle Fläche.
    static let novaGlassTintAlpha: CGFloat = 0.40
    /// Joe 03.12.: Ablehnen, Auflegen, Annehmen, „Mit Video“ und „Nur Audio“. Kräftiger, weiter glasig.
    static let novaAccentTintAlpha: CGFloat = 0.70
    /// Rand weiß, wenig Deckkraft. Bei „Kontrast erhöhen“ kräftiger.
    static let novaGlassBorderAlpha: CGFloat = 0.20
    static let novaContrastBorderAlpha: CGFloat = 0.55
    /// Glanz über das obere Drittel des Kreises.
    static let novaShineAlpha: CGFloat = 0.12
    /// Dieselbe dunkle Fläche wie der Vorschau-Schleier. Liegt unter der Tönung, damit das weiße
    /// Symbol über einer hellen Kamera mindestens 3:1 hält. Eng wird es bei neutral 40 %.
    static let novaButtonScrimAlpha: CGFloat = 0.40

    enum GlassTone: Equatable {
        case neutral
        case accept
        case decline
    }

    private(set) var iconButton = IconButton()
    private(set) var subtitleTransformLabel = TransformLabel()
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let shineView = UIView()
    private let shineLayer = CAGradientLayer()
    private var widthConstraint: NSLayoutConstraint!
    private var circleWidthConstraint: NSLayoutConstraint!

    var glassTone: GlassTone = .neutral {
        didSet { updateState() }
    }

    var appearance: CallActionAppearance = .dark(blurred: false) {
        didSet {
            updateState()
        }
    }

    /// Variante D (Grok MITTEL 7): „aktiv“ = weißer Kreis mit dunklem Symbol. Beim Mikrofon heißt
    /// `isSelected` „Mikrofon an“; aktiv (stumm) ist dort der Normalzustand – daher `.normal` setzen.
    var novaActiveState: UIControl.State = .selected {
        didSet { updateState() }
    }

    /// Klingeln, ausgehend und Audio: Kamera an und Lautsprecher an bleiben der weiße Kreis.
    /// Laufendes Video und das untere Blatt setzen das aus. Stumm bleibt weiß, weil dort der
    /// Normalzustand aktiv ist und diese Schalter nicht greift.
    var novaActiveWhiteCircle = true {
        didSet { updateState() }
    }

    /// Leichter Schatten nur auf Video- und Gruppenleisten, damit die Beschriftung über hellem
    /// Video mindestens 4,5:1 hält. Die Design-D-Karte (Klingeln, ausgehend, Audio) bleibt ohne.
    var novaLegibilityShadow = false {
        didSet {
            guard novaLegibilityShadow != oldValue else { return }
            if novaLegibilityShadow {
                subtitleTransformLabel.layer.shadowColor = UIColor.black.cgColor
                subtitleTransformLabel.layer.shadowOpacity = 0.55
                subtitleTransformLabel.layer.shadowRadius = 1.5
                subtitleTransformLabel.layer.shadowOffset = CGSize(width: 0, height: 0.5)
                subtitleTransformLabel.layer.masksToBounds = false
            } else {
                subtitleTransformLabel.layer.shadowOpacity = 0
            }
        }
    }

    private static let novaDarkIcon = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 1)

    init(input: IconLabelButtonInput, iconSize: StyleKitIcon.Size = .tiny) {
        super.init()
        setupViews()
        createConstraints()
        iconButton.setIcon(input.icon(forState: .normal), size: iconSize, for: .normal)
        iconButton.setIcon(input.icon(forState: .selected), size: iconSize, for: .selected)
        if let type = input as? CallActionIconType {
            NovaCallGlyph.apply(type, to: iconButton, pointSize: iconSize.rawValue)
        }
        subtitleTransformLabel.text = input.label
        accessibilityIdentifier = input.accessibilityIdentifier
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(novaAccessibilityChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(novaAccessibilityChanged),
            name: UIAccessibility.darkerSystemColorsStatusDidChangeNotification,
            object: nil
        )
    }

    @objc
    private func novaAccessibilityChanged() {
        updateState()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        apply(appearance)
    }

    private func setupViews() {
        iconButton
            .translatesAutoresizingMaskIntoConstraints = false
        iconButton.isUserInteractionEnabled = false
        iconButton.borderWidth = 0
        iconButton.circular = true
        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.clipsToBounds = true
        blurView.layer.cornerRadius = IconLabelButton.width / 2
        blurView.isUserInteractionEnabled = false
        shineView.isUserInteractionEnabled = false
        shineView.isAccessibilityElement = false
        shineLayer.colors = [
            UIColor(white: 1, alpha: Self.novaShineAlpha).cgColor,
            UIColor(white: 1, alpha: 0).cgColor
        ]
        shineLayer.startPoint = CGPoint(x: 0.5, y: 0)
        shineLayer.endPoint = CGPoint(x: 0.5, y: 1)
        shineView.layer.addSublayer(shineLayer)
        subtitleTransformLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleTransformLabel.textTransform = .none // Variante D: „Ablehnen“, nicht „ABLEHNEN“
        subtitleTransformLabel.textAlignment = .center
        subtitleTransformLabel.numberOfLines = 1
        subtitleTransformLabel.adjustsFontSizeToFitWidth = true
        subtitleTransformLabel.minimumScaleFactor = 0.7
        subtitleTransformLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        subtitleTransformLabel.setContentHuggingPriority(.required, for: .horizontal)
        subtitleTransformLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        subtitleTransformLabel.isUserInteractionEnabled = false
        titleLabel?.font = .systemFont(ofSize: 12, weight: .medium) // Variante D
        isAccessibilityElement = true
        accessibilityTraits = .button
        iconButton.isAccessibilityElement = false
        subtitleTransformLabel.isAccessibilityElement = false
        blurView.isAccessibilityElement = false
        [blurView, iconButton, subtitleTransformLabel].forEach(addSubview)
    }

    private func createConstraints() {
        widthConstraint = widthAnchor.constraint(greaterThanOrEqualToConstant: IconLabelButton.width)
        circleWidthConstraint = iconButton.widthAnchor.constraint(equalToConstant: IconLabelButton.width)
        NSLayoutConstraint.activate([
            widthConstraint,
            circleWidthConstraint,
            iconButton.heightAnchor.constraint(equalTo: iconButton.widthAnchor),
            iconButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconButton.topAnchor.constraint(equalTo: topAnchor),
            blurView.leadingAnchor.constraint(equalTo: iconButton.leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: iconButton.trailingAnchor),
            blurView.topAnchor.constraint(equalTo: iconButton.topAnchor),
            blurView.bottomAnchor.constraint(equalTo: iconButton.bottomAnchor),
            subtitleTransformLabel.topAnchor.constraint(equalTo: iconButton.bottomAnchor, constant: 8.0),
            subtitleTransformLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            subtitleTransformLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            subtitleTransformLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            subtitleTransformLabel.heightAnchor.constraint(equalToConstant: 16)
        ])
    }

    func updateState() {
        apply(appearance)
        subtitleTransformLabel.font = titleLabel?.font
        subtitleTransformLabel.textColor = titleColor(for: state)
    }

    func updateButtonWidth(width: CGFloat) {
        widthConstraint.constant = width
        circleWidthConstraint.constant = width
        blurView.layer.cornerRadius = width / 2
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        blurView.layer.cornerRadius = iconButton.bounds.width / 2
        if shineView.superview !== iconButton {
            iconButton.insertSubview(shineView, at: 0)
        }
        shineView.frame = iconButton.bounds
        shineView.layer.cornerRadius = iconButton.bounds.width / 2
        shineView.clipsToBounds = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shineLayer.frame = CGRect(
            x: 0,
            y: 0,
            width: shineView.bounds.width,
            height: shineView.bounds.height * 0.35
        )
        CATransaction.commit()
        hitAreaPadding.width = novaLabelHitPadding()
    }

    /// Schrumpft die Beschriftung in den Knopf, bleibt die Trefferfläche im Knopf.
    /// Die ungekürzte Textbreite würde bei schmaler Reihe den Nachbarn überdecken.
    private func novaLabelHitPadding() -> CGFloat {
        let label = subtitleTransformLabel
        let full = label.intrinsicContentSize.width
        let limit = label.bounds.width > 0 ? label.bounds.width : bounds.width
        guard limit > 0, full > limit + 0.5 else { return 0 }
        guard !label.adjustsFontSizeToFitWidth else { return 0 }
        return (full - limit) / 2
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Deaktiviert: die Oberklasse lehnt den Kreis ab. Die Beschriftung darf den Tipp nicht doch annehmen.
        guard isEnabled else { return false }
        if super.point(inside: point, with: event) { return true }
        return subtitleTransformLabel.frame.contains(point)
    }

    override var isHighlighted: Bool {
        didSet {
            iconButton.isHighlighted = isHighlighted
            updateState()
        }
    }

    override var isSelected: Bool {
        didSet {
            iconButton.isSelected = isSelected
            updateState()
        }
    }

    override var isEnabled: Bool {
        didSet {
            iconButton.isEnabled = isEnabled
            updateState()
            // VoiceOver liest deaktivierte Knöpfe als „nicht verfügbar“ (englisch „dimmed“).
            accessibilityTraits = isEnabled
                ? UIAccessibilityTraits.button
                : [.button, .notEnabled]
        }
    }

    // swiftlint:disable:next todo_requires_jira_link
    // TODO: - [AGIS] Clean this up
    // The content of this method needs to be deleted and replaced with
    // what's in CallingActionButton
    func apply(_ configuration: CallActionAppearance) {
        // Joe 03.12.: Glas mit leichter Tönung. Stumm-aktiv bleibt der volle weiße Kreis.
        // „Transparenz reduzieren“: deckende Farben wie vorher. „Kontrast erhöhen“: kräftigerer Rand.
        let reduce = UIAccessibility.isReduceTransparencyEnabled
        let borderAlpha = UIAccessibility.isDarkerSystemColorsEnabled
            ? Self.novaContrastBorderAlpha
            : Self.novaGlassBorderAlpha
        let activeNow = isNovaActive(state)
        let border = UIColor(white: 1, alpha: activeNow ? 0 : borderAlpha)
        let label = UIColor.white
        iconButton.borderWidth = activeNow ? 0 : 1
        blurView.isHidden = reduce || activeNow
        shineView.isHidden = reduce || activeNow
        blurView.effect = Self.novaGlassMaterial(prefersBlur: configuration.showBlur)
        blurView.contentView.backgroundColor = (reduce || activeNow)
            ? .clear
            : UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: Self.novaButtonScrimAlpha)

        setTitleColor(label, for: .normal)
        setTitleColor(label.withAlphaComponent(0.4), for: .disabled)
        setTitleColor(label.withAlphaComponent(0.4), for: .disabledAndSelected)
        subtitleTransformLabel.textColor = label

        let iconStates: [UIControl.State] = [.normal, .selected, .highlighted, .selectedAndHighlighted]
        for state in iconStates {
            iconButton.setIconColor(isNovaActive(state) ? Self.novaDarkIcon : .white, for: state)
            iconButton.setBackgroundImageColor(fill(for: state, reduceTransparency: reduce), for: state)
        }
        for state in [UIControl.State.disabled, .disabledAndSelected] {
            iconButton.setIconColor(
                (isNovaActive(state) ? Self.novaDarkIcon : .white).withAlphaComponent(0.4), for: state
            )
            iconButton.setBackgroundImageColor(
                fill(for: state, reduceTransparency: reduce).withAlphaComponent(0.4),
                for: state
            )
        }

        let states: [UIControl.State] = [
            .normal, .selected, .disabled, .highlighted, .disabledAndSelected, .selectedAndHighlighted
        ]
        states.forEach { iconButton.setBorderColor(border, for: $0) }
        guard reduce, glassTone == .accept else { return }
        iconButton.setBackgroundImage(Self.novaGradientNormal, for: .normal)
        iconButton.setBackgroundImage(Self.novaGradientPressed, for: .highlighted)
        iconButton.setBackgroundImage(Self.novaGradientPressed, for: .selectedAndHighlighted)
    }

    /// Ab iOS 26 Liquid Glass, darunter das dünne dunkle Systemmaterial.
    static func novaGlassMaterial(prefersBlur: Bool) -> UIVisualEffect {
        if #available(iOS 26, *) {
            return UIGlassEffect(style: .regular)
        }
        return UIBlurEffect(style: prefersBlur ? .systemUltraThinMaterialDark : .systemThinMaterialDark)
    }

    private func fill(for state: UIControl.State, reduceTransparency: Bool) -> UIColor {
        let highlighted = state.contains(.highlighted)
        if isNovaActive(state) {
            return UIColor(white: 1, alpha: highlighted ? 0.8 : 1)
        }
        if reduceTransparency {
            return opaqueFill(highlighted: highlighted)
        }
        return glassFill(highlighted: highlighted)
    }

    private func opaqueFill(highlighted: Bool) -> UIColor {
        switch glassTone {
        case .neutral:
            UIColor(white: highlighted ? 0.32 : 0.22, alpha: 1)
        case .accept:
            Self.novaBlue
        case .decline:
            Self.novaRed.withAlphaComponent(highlighted ? 0.8 : 1)
        }
    }

    /// Grok MITTEL 10: einmal zeichnen statt bei jeder Zustandsänderung.
    static let novaGradientNormal = novaGradientImage(dimmed: false)
    static let novaGradientPressed = novaGradientImage(dimmed: true)

    private static func novaGradientImage(dimmed: Bool) -> UIImage {
        let size = CGSize(width: 84, height: 84)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors = [novaTurquoise.cgColor, novaBlue.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: []
                )
            }
            if dimmed {
                UIColor(white: 0, alpha: 0.18).setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
    }

    /// Nur neutrale Glasknöpfe werden „aktiv weiß“; Annehmen/Ablehnen bleiben farbig.
    private func isNovaActive(_ state: UIControl.State) -> Bool {
        guard novaActiveWhiteCircle else { return false }
        guard glassTone == .neutral else { return false }
        let selected = state.contains(.selected)
        return novaActiveState == .normal ? !selected : selected
    }

    private func glassFill(highlighted: Bool) -> UIColor {
        let base = glassTone == .neutral ? Self.novaGlassTintAlpha : Self.novaAccentTintAlpha
        let alpha = highlighted ? min(1, base + 0.12) : base
        switch glassTone {
        case .neutral:
            return UIColor(white: 1, alpha: alpha)
        case .accept:
            return Self.novaBlue.withAlphaComponent(alpha)
        case .decline:
            return Self.novaRed.withAlphaComponent(alpha)
        }
    }

}

// MARK: - Helper

extension UIControl.State {
    static let disabledAndSelected: UIControl.State = [.disabled, .selected]
    static let selectedAndHighlighted: UIControl.State = [.highlighted, .selected]
}
