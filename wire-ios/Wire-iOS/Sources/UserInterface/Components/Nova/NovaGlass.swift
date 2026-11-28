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

/// Nova E2E: Glas-Bausteine der Chatliste wie in der Web-Vorschau (novae2e.less, Joe 16.11.2026).
/// Schalter: `useListCards`, `usePendingClock` (false = Wire-Darstellung, abgeschaltet, nicht gelöscht).
enum NovaGlass {

    static let useListCards = true
    static let usePendingClock = true

    private static let silberHell = NovaWebColors.foreground

    /// `.nova-pearl`: rund, Rand rgba(255,255,255,.16), Glas (Verlauf .24 → .03), Schatten 0 6 16 / .45
    static func stylePearl(_ button: UIButton, size: CGFloat) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        button.layer.cornerRadius = size / 2
        button.layer.borderWidth = 1
        button.backgroundColor = NovaWebColors.glass(alpha: 0.08)
        let glas = CAGradientLayer()
        glas.type = .radial
        button.updateNovaLayerColors { [weak button] traits in
            button?.layer.borderColor = NovaWebColors.glass(alpha: 0.16).resolvedColor(with: traits).cgColor
            glas.colors = [0.24, 0.03].map {
                NovaWebColors.glass(alpha: $0).resolvedColor(with: traits).cgColor
            }
        }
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
        field.backgroundColor = NovaWebColors.glass(alpha: 0.08)
        field.layer.cornerRadius = 12
        field.layer.cornerCurve = .continuous
        field.layer.borderWidth = 1
        field.updateNovaLayerColors { [weak field] traits in
            field?.layer.borderColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
        }
        field.clipsToBounds = true
        field.textColor = NovaWebColors.adaptive(light: 0x24292E, dark: 0xF2F4F6)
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
        karte.updateColors(with: view.traitCollection)
    }

    /// In `layoutSubviews` der Zeile aufrufen, damit die Karte die Größe mitnimmt
    static func layoutCard(in view: UIView) {
        view.layer.sublayers?.compactMap { $0 as? NovaCardLayer }.forEach {
            $0.frame = view.bounds.insetBy(dx: 6, dy: 2)
            $0.updateColors(with: view.traitCollection)
        }
    }

    /// Offene Kontaktanfrage: Uhr in einem runden Feld
    /// Offene Kontaktanfrage wie in der Vorschau: Silber-Perle (radial #f8fafb → #c4cbd2 → #7a7f85), mit 56 % Schwarz
    /// abgedunkelt, darauf eine weiße Uhr (Web: conversation-list-cell-left, gemessen 16.11.2026)
    static func pendingClockView() -> UIView {
        let perle = NovaPendingPearlView()
        perle.isAccessibilityElement = false
        return NovaRoundView(content: perle)
    }

    /// Trennlinie der Chatliste wie Vorschau (.conversation-list-cell::after): 1 pt, Weiß 6 %, bis 8 pt vor rechts.
    /// Beginnt unter dem Namen (Web: 74 pt bei 40-pt-Bild; mit den größeren Zeilen 16 + 48 + 16 = 80 pt)
    static let useListSeparator = true
    static var listSeparatorLeading: CGFloat { ConversationListItemView.useLargeRows ? 80 : 74 }

    static func addListSeparator(to view: UIView) {
        let linie = UIView()
        linie.backgroundColor = NovaWebColors.glass(alpha: 0.06)
        linie.isUserInteractionEnabled = false
        linie.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(linie)
        NSLayoutConstraint.activate([
            linie.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: listSeparatorLeading),
            linie.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            linie.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            linie.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    /// Kennzeichen rechts in der Zeile (Web: .conversation-list-cell-badge – 26 × 24, Radius 6, Rand #1a1d22)
    static let badgeSize = CGSize(width: 26, height: 24)
    static let badgeCornerRadius: CGFloat = 6
    static let badgeBorderColor = UIColor(red: 26 / 255, green: 29 / 255, blue: 34 / 255, alpha: 1)

}

/// Perle mit Uhr für offene Kontaktanfragen
private final class NovaPendingPearlView: UIView {

    private let verlauf = CAGradientLayer()
    private let schatten = CALayer()
    private let uhr = UIImageView(image: UIImage(systemName: "clock.fill"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        verlauf.type = .radial
        verlauf.colors = [
            UIColor(red: 248 / 255, green: 250 / 255, blue: 251 / 255, alpha: 1).cgColor,
            UIColor(red: 196 / 255, green: 203 / 255, blue: 210 / 255, alpha: 1).cgColor,
            UIColor(red: 122 / 255, green: 127 / 255, blue: 133 / 255, alpha: 1).cgColor
        ]
        verlauf.locations = [0, 0.5, 1]
        // radial-gradient(120% 120% at 30% 25%, …)
        verlauf.startPoint = CGPoint(x: 0.3, y: 0.25)
        verlauf.endPoint = CGPoint(x: 1.5, y: 1.45)
        layer.addSublayer(verlauf)
        schatten.backgroundColor = UIColor(white: 0, alpha: 0.56).cgColor
        layer.addSublayer(schatten)
        uhr.tintColor = .white
        uhr.contentMode = .scaleAspectFit
        addSubview(uhr)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        verlauf.frame = bounds
        schatten.frame = bounds
        let seite = round(bounds.width * 0.5)
        uhr.frame = CGRect(x: (bounds.width - seite) / 2, y: (bounds.height - seite) / 2, width: seite, height: seite)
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
        verlauf.startPoint = CGPoint(x: 0, y: 0.5)
        verlauf.endPoint = CGPoint(x: 1, y: 0.5)
        addSublayer(verlauf)
        addSublayer(kante)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateColors(with traits: UITraitCollection) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        borderColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
        verlauf.colors = [0.13, 0.04].map {
            NovaWebColors.glass(alpha: $0).resolvedColor(with: traits).cgColor
        }
        kante.backgroundColor = NovaWebColors.adaptive(light: 0x424A52, dark: 0xDFE4E9)
            .resolvedColor(with: traits).cgColor
        CATransaction.commit()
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
