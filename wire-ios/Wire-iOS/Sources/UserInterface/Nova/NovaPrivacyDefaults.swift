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
import WireCommonComponents
import WireSyncEngine

/// Nova E2E: Privatsphäre-Standard (Joe, 16.11.2026). Die Nachrichtenvorschau in Benachrichtigungen ist aus, die
/// Benachrichtigung zeigt nur „Neue Nachricht“ ohne Absender und Inhalt. Neue Installationen sind ohne Einstellung
/// automatisch aus (Standardwert in `isNotificationContentHidden`); bestehende Installationen werden nach dem Update
/// einmal pro Konto auf AUS zurückgesetzt. Danach gilt, was der Nutzer selbst wählt (Einschalten nur mit Warnung).
/// Ebenso „Mit iOS teilen“ (CallKit): Standard AUS, nach dem Update einmal auf AUS (gilt für das Gerät, nicht pro Konto).
enum NovaPrivacyDefaults {

    private static let resetKeyPrefix = "nova.preview.resetV1."
    private static let callKitResetKey = "nova.callkit.resetV1"

    static func applyOnce(to userSession: UserSession) {
        if !UserDefaults.standard.bool(forKey: callKitResetKey) {
            Settings.shared[.disableCallKit] = true
            SessionManager.shared?.updateCallNotificationStyleFromSettings()
            UserDefaults.standard.set(true, forKey: callKitResetKey)
        }
        guard let session = userSession as? ZMUserSession else { return }
        let key = resetKeyPrefix + session.contextProvider.account.userIdentifier.uuidString
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        session.perform {
            session.isNotificationContentHidden = true
        }
        UserDefaults.standard.set(true, forKey: key)
    }
}

/// Nova E2E: Warnung mit Bestätigung, bevor eine Privatsphäre-Einstellung eingeschaltet wird. „Abbrechen“ ist die
/// Standardtaste (hervorgehoben, Enter/Escape), nur die zweite Taste schaltet ein. Texte von Joe, auf allen Plattformen gleich.
enum NovaPrivacyWarning {

    /// Nachrichtenvorschau in Benachrichtigungen (Übergabe NovaOS, Aufgabe 11)
    case notificationPreview
    /// Anrufe mit iOS teilen (CallKit, Anrufliste von iOS)
    case callKit

    init?(property: SettingsPropertyName) {
        switch property {
        case .notificationContentVisible: self = .notificationPreview
        case .disableCallKit: self = .callKit
        default: return nil
        }
    }

    private var title: String? {
        switch self {
        case .notificationPreview:
            String(localized: "nova.preview.warning.title", defaultValue: "Show message previews?")
        case .callKit:
            nil
        }
    }

    private var message: String {
        switch self {
        case .notificationPreview:
            String(
                localized: "nova.preview.warning.message",
                defaultValue: "Sender and message will then be visible on the lock screen and stored by the operating system in Notification Center. Anyone who has your device in their hands can read them. The content is decrypted only on your device and never passes through Apple or Google."
            )
        case .callKit:
            String(
                localized: "nova.callkit.warning.message",
                defaultValue: "Calls will then appear in the iOS call history. If iCloud is on, this history is shared with Apple."
            )
        }
    }

    private var confirmTitle: String {
        switch self {
        case .notificationPreview:
            String(localized: "nova.preview.warning.confirm", defaultValue: "Show previews")
        case .callKit:
            String(localized: "nova.callkit.warning.confirm", defaultValue: "Turn on anyway")
        }
    }

    func confirm(sender: UIView, completion: @escaping (Bool) -> Void) {
        guard var presenter = sender.window?.rootViewController else {
            completion(false)
            return
        }
        while let presented = presenter.presentedViewController {
            presenter = presented
        }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        let abbrechen = UIAlertAction(
            title: String(localized: "nova.preview.warning.cancel", defaultValue: "Cancel"),
            style: .cancel
        ) { _ in completion(false) }
        alert.addAction(abbrechen)
        alert.addAction(UIAlertAction(title: confirmTitle, style: .destructive) { _ in completion(true) })
        alert.preferredAction = abbrechen
        presenter.present(alert, animated: true)
    }
}
