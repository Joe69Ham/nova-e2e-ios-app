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

import Foundation
import WireSyncEngine

/// Nova E2E: Privatsphäre-Standard (Joe, 16.11.2026). Die Nachrichtenvorschau in Benachrichtigungen ist aus, die
/// Benachrichtigung zeigt nur „Neue Nachricht“ ohne Absender und Inhalt. Neue Installationen sind ohne Einstellung
/// automatisch aus (Standardwert in `isNotificationContentHidden`); bestehende Installationen werden nach dem Update
/// einmal pro Konto auf AUS zurückgesetzt. Danach gilt, was der Nutzer selbst wählt (Einschalten nur mit Warnung).
enum NovaPrivacyDefaults {

    private static let resetKeyPrefix = "nova.preview.resetV1."

    static func applyOnce(to userSession: UserSession) {
        guard let session = userSession as? ZMUserSession else { return }
        let key = resetKeyPrefix + session.contextProvider.account.userIdentifier.uuidString
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        session.perform {
            session.isNotificationContentHidden = true
        }
        UserDefaults.standard.set(true, forKey: key)
    }
}
