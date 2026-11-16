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

/// Nova E2E: Glas-Bausteine der Chatliste wie in der Web-Vorschau (novae2e.less, Joe 16.11.2026).
/// Schalter: `useListCards`, `usePendingClock` (false = Wire-Darstellung, abgeschaltet, nicht gelöscht).
enum NovaGlass {

    static let useListCards = true
    static let usePendingClock = true

    private static let silberHell = UIColor(red: 0xEE / 255, green: 0xF1 / 255, blue: 0xF4 / 255, alpha: 1)

    /// `.nova-pearl`: rund, Rand rgba(255,255,255,.16), Glas (Verlauf .24 → .03), Schatten 0 6 16 / .45
    static func stylePearl(_ button: UIButton, size: CGFloat) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        button.layer.cornerRadius = size / 2
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor(white: 1, alpha: 0.16).cgColor
        button.backgroundColor = UIColor(white: 1, alpha: 0.08)
        let glas = CAGradientLayer()
        glas.type = .radial
        glas.colors = [UIColor(white: 1, alpha: 0.24).cgColor, UIColor(white: 1, alpha: 0.03).cgColor]
        glas.startPoint = CGPoint(x: 0.3, y: 0.18)
        glas.endPoint = CGPoint(x: 1.2, y: 1.2)
        glas.frame = CGRect(x: 0, y: 0, width: size, height: size)
        glas.cornerRadius = size / 2
        button.layer.insertSublayer(glas, at: 0)
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.45
        button.layer.shadowRadius = 8
        button.layer.shadowOffset = CGSize(width: 0, height: 6)
        button.tintColor = silberHell
    }

    /// Suchfeld als Glas mit Rand rgba(255,255,255,.14) (`.input-group:has(search-conversations)`)
    static func styleSearchField(_ field: UITextField) {
        field.backgroundColor = UIColor(white: 1, alpha: 0.08)
        field.layer.cornerRadius = 12
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.layer.borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        field.clipsToBounds = true
        field.textColor = UIColor(red: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF6 / 255, alpha: 1)
    }

    /// Gewählte Unterhaltung als Glas-Karte: Verlauf 90° rgba(255,255,255,.13) → .04, silberne Kante links 3 pt
    /// (#dfe4e9), feiner Rand .14, Radius 14, 6 pt Abstand zum Rand (`li.conversation-list-cell--active`)
    static func setCard(on view: UIView, visible: Bool) {
        let name = "nova-karte"
        view.layer.sublayers?.filter { $0.name == name }.forEach { $0.removeFromSuperlayer() }
        guard visible else { return }
        let karte = NovaCardLayer()
        karte.name = name
        view.layer.insertSublayer(karte, at: 0)
        karte.frame = view.bounds.insetBy(dx: 6, dy: 2)
    }

    /// In `layoutSubviews` der Zeile aufrufen, damit die Karte die Größe mitnimmt
    static func layoutCard(in view: UIView) {
        view.layer.sublayers?.filter { $0.name == "nova-karte" }.forEach { $0.frame = view.bounds.insetBy(dx: 6, dy: 2) }
    }

    /// Offene Kontaktanfrage: Uhr in einem runden Feld
    static func pendingClockView() -> UIView {
        let kreis = UIView()
        kreis.backgroundColor = UIColor(white: 1, alpha: 0.1)
        kreis.layer.borderWidth = 1
        kreis.layer.borderColor = UIColor(white: 1, alpha: 0.16).cgColor
        let uhr = UIImageView(image: UIImage(systemName: "clock"))
        uhr.tintColor = silberHell
        uhr.contentMode = .scaleAspectFit
        uhr.translatesAutoresizingMaskIntoConstraints = false
        kreis.addSubview(uhr)
        NSLayoutConstraint.activate([
            uhr.centerXAnchor.constraint(equalTo: kreis.centerXAnchor),
            uhr.centerYAnchor.constraint(equalTo: kreis.centerYAnchor),
            uhr.widthAnchor.constraint(equalTo: kreis.widthAnchor, multiplier: 0.5),
            uhr.heightAnchor.constraint(equalTo: kreis.heightAnchor, multiplier: 0.5)
        ])
        kreis.isAccessibilityElement = false
        return NovaRoundView(content: kreis)
    }

}

/// Glas-Karte als Layer, passt sich der Größe der Zeile an
private final class NovaCardLayer: CALayer {

    private let verlauf = CAGradientLayer()
    private let kante = CALayer()

    override init() {
        super.init()
        cornerRadius = 14
        cornerCurve = .continuous
        masksToBounds = true
        borderWidth = 1
        borderColor = UIColor(white: 1, alpha: 0.14).cgColor
        verlauf.startPoint = CGPoint(x: 0, y: 0.5)
        verlauf.endPoint = CGPoint(x: 1, y: 0.5)
        verlauf.colors = [UIColor(white: 1, alpha: 0.13).cgColor, UIColor(white: 1, alpha: 0.04).cgColor]
        addSublayer(verlauf)
        kante.backgroundColor = UIColor(red: 0xDF / 255, green: 0xE4 / 255, blue: 0xE9 / 255, alpha: 1).cgColor
        addSublayer(kante)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        verlauf.frame = bounds
        kante.frame = CGRect(x: 0, y: 0, width: 3, height: bounds.height)
    }

}

/// Hält einen Inhalt immer rund (Kreis über die ganze Fläche)
private final class NovaRoundView: UIView {

    private let content: UIView

    init(content: UIView) {
        self.content = content
        super.init(frame: .zero)
        addSubview(content)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let seite = min(bounds.width, bounds.height)
        content.frame = CGRect(x: (bounds.width - seite) / 2, y: (bounds.height - seite) / 2, width: seite, height: seite)
        content.layer.cornerRadius = seite / 2
    }

}
