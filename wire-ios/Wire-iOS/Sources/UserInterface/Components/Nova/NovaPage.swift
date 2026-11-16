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
import WireSyncEngine

/// Nova E2E (N3/N4): gemeinsame Bausteine der Seiten „Anrufe“ und „Kontakte“ – Kopfzeile in EINER Zeile wie die
/// Chatliste (Profilbild-Perle links, Titel fett mittig 20 pt #f3f5f7), dunkler Hintergrund, Symbole in Wunschgröße.
enum NovaPage {

    static let titleColor = UIColor(red: 0xF3 / 255, green: 0xF5 / 255, blue: 0xF7 / 255, alpha: 1)
    static let nameColor = UIColor(red: 0xEE / 255, green: 0xF1 / 255, blue: 0xF4 / 255, alpha: 1)
    static let hintColor = UIColor(red: 222 / 255, green: 228 / 255, blue: 234 / 255, alpha: 0.62)

    /// Kopfzeile direkt am Eintrag der Seite: gilt auch, wenn die Seite über die Chatliste gelegt wird und
    /// `viewWillAppear` nicht kommt (Joe, Build 11: Titel sprang zwischen fett/normal)
    static func applyHeaderAppearance(to item: UINavigationItem) {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundColor = ColorTheme.Backgrounds.surface
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 20, weight: .bold),
            .foregroundColor: titleColor
        ]
        item.standardAppearance = appearance
        item.scrollEdgeAppearance = appearance
        item.compactAppearance = appearance
    }

    /// Navigationsleiste wie `ConversationListViewController.configureNavigationBarAppearance` (Nova-Zweig)
    static func applyHeaderAppearance(to navigationController: UINavigationController?) {
        guard let navigationBar = navigationController?.navigationBar else { return }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.backgroundColor = ColorTheme.Backgrounds.surface
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 20, weight: .bold),
            .foregroundColor: titleColor
        ]
        navigationBar.prefersLargeTitles = false
        navigationBar.standardAppearance = appearance
        navigationBar.scrollEdgeAppearance = appearance
        navigationBar.compactAppearance = appearance
    }

    /// Profilbild oben links auf den Startseiten (Chats, Anrufe, Kontakte, Einstellungen). Joe, Build-11-Feedback:
    /// entfernt, weil doppelt – unten rechts bei „Einstellungen“ reicht (abgeschaltet, nicht gelöscht).
    static let showsProfilePearl = false

    /// Eigenes Profilbild als Perle mit silbernem Ring (36 pt, `.nova-list-top__me`); Tippen öffnet das Profil
    static func makeProfilePearl(userSession: UserSession, action: @escaping () -> Void) -> UIBarButtonItem {
        let ring = UIControl()
        ring.translatesAutoresizingMaskIntoConstraints = false
        ring.widthAnchor.constraint(equalToConstant: 36).isActive = true
        ring.heightAnchor.constraint(equalToConstant: 36).isActive = true
        ring.layer.cornerRadius = 18
        ring.layer.borderWidth = 1.5
        ring.layer.borderColor = UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 0.5).cgColor
        ring.clipsToBounds = true

        let avatar = UserImageView(size: .small)
        avatar.userSession = userSession
        avatar.user = userSession.selfUser
        avatar.isUserInteractionEnabled = false
        avatar.translatesAutoresizingMaskIntoConstraints = false
        ring.addSubview(avatar)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: ring.leadingAnchor, constant: 1.5),
            avatar.trailingAnchor.constraint(equalTo: ring.trailingAnchor, constant: -1.5),
            avatar.topAnchor.constraint(equalTo: ring.topAnchor, constant: 1.5),
            avatar.bottomAnchor.constraint(equalTo: ring.bottomAnchor, constant: -1.5)
        ])

        ring.isAccessibilityElement = true
        ring.accessibilityTraits = .button
        ring.accessibilityLabel = userSession.selfUser.name
        ring.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return UIBarButtonItem(customView: ring)
    }

    /// Strich-Symbol (Vektor) in der gewünschten Größe, als Vorlage (Farbe über `tintColor`)
    static func icon(_ icon: NovaIcon, size: CGFloat) -> UIImage? {
        guard let image = icon.image else { return nil }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        }.withRenderingMode(.alwaysTemplate)
    }

}
