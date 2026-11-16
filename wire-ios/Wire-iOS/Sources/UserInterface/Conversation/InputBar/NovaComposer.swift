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
import WireDesign

/// Nova E2E: Nachrichtenleiste wie in der Web-Vorschau (novae2e-chat.less, gemessen 16.11.2026 am Telefon-Layout):
/// rundes Glas-„+“ links (44 pt), abgerundetes Eingabefeld (44 pt, Radius 22), rundes silbernes Mikro/Senden rechts
/// (44 pt), alles in einer Glas-Leiste (Radius 26). Alle Funktionen der alten Werkzeugleiste liegen hinter dem „+“
/// in einem Glas-Menü (Joe, Build-10-Feedback). Schalter `isEnabled` (false = Wire-Leiste, nicht gelöscht).
enum NovaComposer {

    static let isEnabled = true

    static let buttonSize: CGFloat = 44
    /// Glas-Leiste: 8 pt vom Rand, 10 pt Innenabstand, 8 pt zwischen den Teilen
    static let dockInset: CGFloat = 8
    static let dockPadding: CGFloat = 10
    static let gap: CGFloat = 8
    static let dockHeight: CGFloat = 62

    static let iconColor = UIColor(red: 238 / 255, green: 241 / 255, blue: 244 / 255, alpha: 1)
    static let darkIconColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 1)

    /// Glas-„+“ (`.nova-input-plus`)
    static func makePlusButton() -> UIButton {
        let button = UIButton(type: .custom)
        NovaGlass.stylePearl(button, size: buttonSize)
        let config = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        button.setImage(UIImage(systemName: "plus", withConfiguration: config), for: .normal)
        button.tintColor = iconColor
        button.accessibilityLabel = "Anhänge und mehr"
        return button
    }

    /// Silberne runde Taste (`.input-bar-buttons__send`): Verlauf #f6f8fa → #c6cdd4 (55 %) → #8e979f, dunkles Symbol
    static func styleSilverButton(_ button: UIButton) {
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: buttonSize),
            button.heightAnchor.constraint(equalToConstant: buttonSize)
        ])
        button.layer.cornerRadius = buttonSize / 2
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor(white: 1, alpha: 0.16).cgColor
        button.layer.masksToBounds = false
        button.backgroundColor = .clear
        let verlauf = CAGradientLayer()
        verlauf.name = "nova-silber"
        verlauf.colors = [
            UIColor(red: 246 / 255, green: 248 / 255, blue: 250 / 255, alpha: 1).cgColor,
            UIColor(red: 198 / 255, green: 205 / 255, blue: 212 / 255, alpha: 1).cgColor,
            UIColor(red: 142 / 255, green: 151 / 255, blue: 159 / 255, alpha: 1).cgColor
        ]
        verlauf.locations = [0, 0.55, 1]
        verlauf.frame = CGRect(x: 0, y: 0, width: buttonSize, height: buttonSize)
        verlauf.cornerRadius = buttonSize / 2
        button.layer.sublayers?.filter { $0.name == "nova-silber" }.forEach { $0.removeFromSuperlayer() }
        button.layer.insertSublayer(verlauf, at: 0)
        button.layer.shadowColor = UIColor.white.cgColor
        button.layer.shadowOpacity = 0.12
        button.layer.shadowRadius = 8
        button.layer.shadowOffset = CGSize(width: 0, height: 4)
    }

    /// Dunkles Symbol mittig auf einer silbernen Taste (über allen Ebenen der Taste)
    static func setSilverSymbol(_ systemName: String, on button: UIButton) {
        let tag = 0x0A0C
        button.viewWithTag(tag)?.removeFromSuperview()
        let config = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        let symbol = UIImageView(image: UIImage(systemName: systemName, withConfiguration: config))
        symbol.tintColor = darkIconColor
        symbol.tag = tag
        symbol.isUserInteractionEnabled = false
        symbol.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(symbol)
        NSLayoutConstraint.activate([
            symbol.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            symbol.centerYAnchor.constraint(equalTo: button.centerYAnchor)
        ])
    }

    /// Glas-Leiste hinter „+“, Feld und Mikro (`.conversation-input-bar__input`): Verlauf Weiß .12 → .04,
    /// Rand .14, Radius 26, obere Lichtkante, Schatten 0 14 34 / .55
    static func makeDock() -> UIView {
        let dock = NovaGradientView(colors: [UIColor(white: 1, alpha: 0.12), UIColor(white: 1, alpha: 0.04)])
        dock.layer.cornerRadius = 26
        dock.layer.cornerCurve = .continuous
        dock.layer.borderWidth = 1
        dock.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        dock.isUserInteractionEnabled = false
        return dock
    }

    /// Eingabefeld (`.input-bar-field`): Weiß .06, Rand rgba(225,230,235,.26), Radius 22
    static func makeField() -> UIView {
        let field = UIView()
        field.backgroundColor = UIColor(white: 1, alpha: 0.06)
        field.layer.cornerRadius = 22
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = UIColor(red: 225 / 255, green: 230 / 255, blue: 235 / 255, alpha: 0.26).cgColor
        field.isUserInteractionEnabled = false
        return field
    }
}

/// Senkrechter Verlauf, passt sich der Größe an
final class NovaGradientView: UIView {

    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(colors: [UIColor]) {
        super.init(frame: .zero)
        let verlauf = layer as! CAGradientLayer
        verlauf.colors = colors.map(\.cgColor)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// Glas-Menü über dem „+“ (`.nova-input-menu--open ul.input-bar-controls`): Radius 22, Innenabstand 6,
/// Verlauf rgba(44,48,54,.92) → rgba(20,22,26,.96), Rand .14, Schatten 0 18 40 / .6; Einträge 52 pt hoch mit
/// rundem Glas-Symbol (Mitte bei 30 pt) und Namen ab 62 pt (15,5 pt, halbfett).
final class NovaInputMenuView: UIView {

    struct Item {
        let title: String
        let icon: UIImage?
        let isEnabled: Bool
        let action: () -> Void
    }

    private let stack = UIStackView()
    private let onClose: () -> Void

    init(items: [Item], onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(frame: .zero)

        let hintergrund = NovaGradientView(colors: [
            UIColor(red: 44 / 255, green: 48 / 255, blue: 54 / 255, alpha: 0.92),
            UIColor(red: 20 / 255, green: 22 / 255, blue: 26 / 255, alpha: 0.96)
        ])
        hintergrund.layer.cornerRadius = 22
        hintergrund.layer.cornerCurve = .continuous
        hintergrund.layer.borderWidth = 1
        hintergrund.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        hintergrund.clipsToBounds = true
        hintergrund.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintergrund)

        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.6
        layer.shadowRadius = 20
        layer.shadowOffset = CGSize(width: 0, height: 18)

        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            hintergrund.topAnchor.constraint(equalTo: topAnchor),
            hintergrund.bottomAnchor.constraint(equalTo: bottomAnchor),
            hintergrund.leadingAnchor.constraint(equalTo: leadingAnchor),
            hintergrund.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 236)
        ])

        items.forEach { stack.addArrangedSubview(row(for: $0)) }
        accessibilityViewIsModal = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func accessibilityPerformEscape() -> Bool {
        onClose()
        return true
    }

    private func row(for item: Item) -> UIView {
        let zeile = NovaMenuRow(item: item)
        zeile.addAction(UIAction { [onClose] _ in
            onClose()
            item.action()
        }, for: .touchUpInside)
        return zeile
    }
}

private final class NovaMenuRow: UIControl {

    private let kreis = UIView()
    private let ring = CAGradientLayer()

    init(item: NovaInputMenuView.Item) {
        super.init(frame: .zero)
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        isEnabled = item.isEnabled
        alpha = item.isEnabled ? 1 : 0.4
        accessibilityLabel = item.title
        accessibilityTraits = .button
        isAccessibilityElement = true

        // rundes Glas-Symbol: radial Weiß .22 → .07, Ring Weiß .30 (Durchmesser 36)
        kreis.isUserInteractionEnabled = false
        kreis.layer.cornerRadius = 18
        kreis.layer.borderWidth = 1
        kreis.layer.borderColor = UIColor(white: 1, alpha: 0.3).cgColor
        kreis.clipsToBounds = true
        ring.type = .radial
        ring.colors = [UIColor(white: 1, alpha: 0.22).cgColor, UIColor(white: 1, alpha: 0.07).cgColor]
        ring.startPoint = CGPoint(x: 0.5, y: 0.5)
        ring.endPoint = CGPoint(x: 1, y: 1)
        ring.frame = CGRect(x: 0, y: 0, width: 36, height: 36)
        kreis.layer.addSublayer(ring)
        kreis.translatesAutoresizingMaskIntoConstraints = false
        addSubview(kreis)

        let symbol = UIImageView(image: item.icon)
        symbol.tintColor = NovaComposer.iconColor
        symbol.contentMode = .center
        symbol.translatesAutoresizingMaskIntoConstraints = false
        kreis.addSubview(symbol)

        let titel = UILabel()
        titel.text = item.title
        titel.textColor = NovaComposer.iconColor
        titel.font = .systemFont(ofSize: 15.5, weight: .semibold)
        titel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),
            kreis.widthAnchor.constraint(equalToConstant: 36),
            kreis.heightAnchor.constraint(equalToConstant: 36),
            kreis.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 30),
            kreis.centerYAnchor.constraint(equalTo: centerYAnchor),
            symbol.centerXAnchor.constraint(equalTo: kreis.centerXAnchor),
            symbol.centerYAnchor.constraint(equalTo: kreis.centerYAnchor),
            titel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 62),
            titel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            titel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { backgroundColor = isHighlighted ? UIColor(white: 1, alpha: 0.08) : .clear }
    }
}
