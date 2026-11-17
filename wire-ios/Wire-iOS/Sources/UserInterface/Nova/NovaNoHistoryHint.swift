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

/// Nova E2E (Joe, 17.11.2026): Hinweis „Sie nutzen Nova E²E zum ersten Mal auf diesem Gerät …“ nur noch als Information.
/// Die Anmeldung läuft sofort weiter (Gerät wird registriert); der Hinweis erscheint einmal, sobald die Chatliste da ist.
enum NovaNoHistoryHint {

    private static let key = "nova.noHistoryHint.pending"

    static func schedule(_ context: NoHistoryContext, defaults: UserDefaults = .standard) {
        defaults.set(context == .loggedOut ? "loggedOut" : "newDevice", forKey: key)
    }

    /// Zeigt den Hinweis einmal (falls vorgemerkt) und vergisst ihn danach
    static func presentIfPending(from viewController: UIViewController, defaults: UserDefaults = .standard) {
        guard let wert = defaults.string(forKey: key), viewController.presentedViewController == nil else { return }
        defaults.removeObject(forKey: key)
        let ausgeloggt = wert == "loggedOut"
        typealias Strings = L10n.Localizable.Registration.NoHistory
        let titel = ausgeloggt ? Strings.LoggedOut.hero : Strings.hero
        let text = NSAttributedString.markdown(
            from: ausgeloggt ? Strings.LoggedOut.subtitle : Strings.subtitle,
            style: .login
        ).string
        let alert = UIAlertController(title: titel, message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: Strings.gotIt, style: .default))
        viewController.present(alert, animated: true)
    }
}
