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
    /// So weit rückt das Dock bei eingeklappter Tastatur in die Safe Area (= Dock-Innenabstand unten 4 + 9 pt)
    static let lowerIntoSafeArea: CGFloat = 13
    static let dockInset: CGFloat = 8
    static let dockPadding: CGFloat = 10
    static let gap: CGFloat = 8
    static let dockHeight: CGFloat = 62

    static let iconColor = NovaWebColors.foreground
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
        let dock = NovaGradientView(colors: [NovaWebColors.glass(alpha: 0.12), NovaWebColors.glass(alpha: 0.04)])
        dock.layer.cornerRadius = 26
        dock.layer.cornerCurve = .continuous
        dock.layer.borderWidth = 1
        dock.updateNovaLayerColors { [weak dock] traits in
            dock?.layer.borderColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
        }
        dock.isUserInteractionEnabled = false
        return dock
    }

    /// Eingabefeld (`.input-bar-field`): Weiß .06, Rand rgba(225,230,235,.26), Radius 22
    static func makeField() -> UIView {
        let field = UIView()
        field.backgroundColor = NovaWebColors.glass(alpha: 0.06)
        field.layer.cornerRadius = 22
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.updateNovaLayerColors { [weak field] traits in
            field?.layer.borderColor = NovaWebColors.adaptive(
                light: 0x24292E,
                dark: 0xE1E6EB,
                lightAlpha: 0.26,
                darkAlpha: 0.26
            ).resolvedColor(with: traits).cgColor
        }
        field.isUserInteractionEnabled = false
        return field
    }
}

/// Senkrechter Verlauf, passt sich der Größe an
final class NovaGradientView: UIView {

    override class var layerClass: AnyClass { CAGradientLayer.self }

    private let colors: [UIColor]

    init(colors: [UIColor]) {
        self.colors = colors
        super.init(frame: .zero)
        let verlauf = layer as! CAGradientLayer
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: NovaGradientView, _) in
            view.updateColors()
        }
    }

    private func updateColors() {
        verlauf.colors = colors.map { $0.resolvedColor(with: traitCollection).cgColor }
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

    /// Darstellung des Menüs (Joe, Build-11-Feedback: bei offener Tastatur zu hoch → kompakter, zwei Varianten zur Wahl)
    enum Style: String {
        /// Liste mit Namen (wie Web), Einträge 52 pt hoch
        case list
        /// Variante A: eine Reihe runder Glas-Symbole mit kurzem Namen darunter, seitlich wischbar
        case row
        /// Variante B: Raster mit 4 Spalten, runde Glas-Symbole mit Namen darunter
        case grid

        /// Standard ab Build 13: Variante A (eine Reihe), passt auch über die offene Tastatur (Joe, TestFlight-Feedback
        /// 16.11.: die Liste rutschte oben weg). Zum Vergleichen per `nova.composer.menuStyle` umschaltbar.
        static var current: Style {
            UserDefaults.standard.string(forKey: "nova.composer.menuStyle").flatMap(Style.init(rawValue:)) ?? .row
        }
    }

    private let stack = UIStackView()
    private let onClose: () -> Void
    let style: Style

    init(items: [Item], style: Style = .current, onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.style = style
        super.init(frame: .zero)

        let hintergrund = NovaGradientView(colors: [
            NovaWebColors.adaptive(light: 0xF4F6F8, dark: 0x2C3036, darkAlpha: 0.92),
            NovaWebColors.adaptive(light: 0xE4E9EE, dark: 0x14161A, darkAlpha: 0.96)
        ])
        hintergrund.layer.cornerRadius = 22
        hintergrund.layer.cornerCurve = .continuous
        hintergrund.layer.borderWidth = 1
        hintergrund.updateNovaLayerColors { [weak hintergrund] traits in
            hintergrund?.layer.borderColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
        }
        hintergrund.clipsToBounds = true
        hintergrund.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintergrund)

        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.6
        layer.shadowRadius = 20
        layer.shadowOffset = CGSize(width: 0, height: 18)

        NSLayoutConstraint.activate([
            hintergrund.topAnchor.constraint(equalTo: topAnchor),
            hintergrund.bottomAnchor.constraint(equalTo: bottomAnchor),
            hintergrund.leadingAnchor.constraint(equalTo: leadingAnchor),
            hintergrund.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        switch style {
        case .list:
            stack.axis = .vertical
            stack.spacing = 2
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                widthAnchor.constraint(greaterThanOrEqualToConstant: 236)
            ])
            items.forEach { stack.addArrangedSubview(row(for: $0)) }

        case .row:
            // eine Reihe, 64 pt pro Eintrag, seitlich wischbar, wenn sie nicht ganz passt
            let scroll = UIScrollView()
            scroll.showsHorizontalScrollIndicator = false
            scroll.alwaysBounceHorizontal = true
            scroll.translatesAutoresizingMaskIntoConstraints = false
            addSubview(scroll)
            stack.axis = .horizontal
            stack.spacing = 0
            stack.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(stack)
            NSLayoutConstraint.activate([
                scroll.topAnchor.constraint(equalTo: topAnchor, constant: 8),
                scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
                scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
                stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
                stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
                stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
                stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
                // Symbol 46 + Abstand 4 + zwei Zeilen Namen
                heightAnchor.constraint(equalToConstant: 96)
            ])
            items.forEach { stack.addArrangedSubview(tile(for: $0, width: 64)) }

        case .grid:
            // Raster 4 Spalten
            stack.axis = .vertical
            stack.spacing = 4
            stack.translatesAutoresizingMaskIntoConstraints = false
            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
                stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
                stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
                stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
            ])
            var reihe: UIStackView?
            for (nummer, item) in items.enumerated() {
                if nummer % 4 == 0 {
                    let neu = UIStackView()
                    neu.axis = .horizontal
                    neu.distribution = .fillEqually
                    stack.addArrangedSubview(neu)
                    reihe = neu
                }
                reihe?.addArrangedSubview(tile(for: item, width: nil))
            }
            // letzte Reihe auffüllen, damit alle Spalten gleich breit bleiben
            while let letzte = reihe, letzte.arrangedSubviews.count < 4 {
                letzte.addArrangedSubview(UIView())
            }
        }
        accessibilityViewIsModal = true
    }

    private func tile(for item: Item, width: CGFloat?) -> UIView {
        let kachel = NovaMenuTile(item: item)
        if let width {
            kachel.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        kachel.addAction(UIAction { [onClose] _ in
            onClose()
            item.action()
        }, for: .touchUpInside)
        return kachel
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

/// Kompakter Eintrag: rundes Glas-Symbol (46 pt) und kurzer Name darunter (11 pt)
private final class NovaMenuTile: UIControl {

    private let kreis = UIView()

    init(item: NovaInputMenuView.Item) {
        super.init(frame: .zero)
        isEnabled = item.isEnabled
        alpha = item.isEnabled ? 1 : 0.4
        accessibilityLabel = item.title
        accessibilityTraits = .button
        isAccessibilityElement = true

        kreis.isUserInteractionEnabled = false
        kreis.layer.cornerRadius = 23
        kreis.layer.borderWidth = 1
        kreis.updateNovaLayerColors { [weak kreis] traits in
            kreis?.layer.borderColor = NovaWebColors.glass(alpha: 0.24).resolvedColor(with: traits).cgColor
        }
        kreis.backgroundColor = NovaWebColors.glass(alpha: 0.1)
        kreis.translatesAutoresizingMaskIntoConstraints = false
        addSubview(kreis)

        let symbol = UIImageView(image: item.icon)
        symbol.tintColor = NovaComposer.iconColor
        symbol.contentMode = .center
        symbol.translatesAutoresizingMaskIntoConstraints = false
        kreis.addSubview(symbol)

        let titel = UILabel()
        titel.text = Self.shortTitle(item.title)
        titel.textColor = NovaComposer.iconColor.withAlphaComponent(0.85)
        titel.font = .systemFont(ofSize: 11, weight: .medium)
        titel.textAlignment = .center
        titel.numberOfLines = 2
        titel.lineBreakMode = .byWordWrapping
        titel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titel)

        NSLayoutConstraint.activate([
            kreis.widthAnchor.constraint(equalToConstant: 46),
            kreis.heightAnchor.constraint(equalToConstant: 46),
            kreis.topAnchor.constraint(equalTo: topAnchor),
            kreis.centerXAnchor.constraint(equalTo: centerXAnchor),
            symbol.centerXAnchor.constraint(equalTo: kreis.centerXAnchor),
            symbol.centerYAnchor.constraint(equalTo: kreis.centerYAnchor),
            titel.topAnchor.constraint(equalTo: kreis.bottomAnchor, constant: 4),
            titel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            titel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            titel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// kurze Namen unter den Symbolen
    private static func shortTitle(_ title: String) -> String {
        switch title {
        case "Bild hinzufügen": "Bild"
        case "Datei senden": "Datei"
        // zweizeilig, damit nichts abgeschnitten wird (Joe, Build-13-Test)
        case "Selbstlöschende Nachricht": "Selbst-\nlöschend"
        case "Foto aufnehmen": "Kamera"
        case "Video aufnehmen": "Video"
        case "Jemanden erwähnen": "Erwähnen"
        case "Standort teilen": "Standort"
        case "Formatierung ausblenden": "Aa aus"
        case "Formatierung": "Format"
        default: title
        }
    }

    override var isHighlighted: Bool {
        didSet { kreis.backgroundColor = NovaWebColors.glass(alpha: isHighlighted ? 0.22 : 0.1) }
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
        kreis.updateNovaLayerColors { [weak kreis = self.kreis] traits in
            kreis?.layer.borderColor = NovaWebColors.glass(alpha: 0.3).resolvedColor(with: traits).cgColor
        }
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
        didSet { backgroundColor = isHighlighted ? NovaWebColors.glass(alpha: 0.08) : .clear }
    }
}
