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

import Security
import UIKit
import UserNotifications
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
        // Neues Gerät (z. B. aus einem iCloud-Backup wiederhergestellt): Die Datenbank mit der Vorschau-Einstellung und
        // die App-Einstellungen können mitkommen, das Geräte-Kennzeichen im Schlüsselbund („nur dieses Gerät“) nicht.
        // Fehlt es, gilt alles als neu: Vorschau und „Mit iOS teilen“ wieder AUS (Übergabe Aufgabe 14).
        if NovaDeviceMarker.isNewDevice {
            NovaLocationPrivacy.allowsOpenInMaps = false
            NovaLinkPrivacy.asksBeforeOpening = true
            UserDefaults.standard.removeObject(forKey: callKitResetKey)
            UserDefaults.standard.dictionaryRepresentation().keys
                .filter { $0.hasPrefix(resetKeyPrefix) }
                .forEach { UserDefaults.standard.removeObject(forKey: $0) }
        }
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

/// Nova E2E: Kennzeichen „dieses Gerät“ im Schlüsselbund (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). Solche
/// Einträge gehen bei einer Wiederherstellung auf ein anderes Gerät nicht mit. Fehlt das Kennzeichen beim Start, ist es
/// ein neues Gerät (oder eine Wiederherstellung): Privatsphäre-Einstellungen starten dann AUS.
enum NovaDeviceMarker {

    private static let service = "cloud.novaos.e2e.nova-device-marker"

    /// einmal pro App-Start ermittelt
    static let isNewDevice: Bool = {
        let suche: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: false
        ]
        if SecItemCopyMatching(suche as CFDictionary, nil) == errSecSuccess {
            return false
        }
        let neu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(UUID().uuidString.utf8)
        ]
        SecItemAdd(neu as CFDictionary, nil)
        return true
    }()
}

/// Nova E2E (Joe, 16.11.2026, Build 13): „Standort in Karten öffnen erlauben“ – Standard AUS, nur auf diesem Gerät
/// gespeichert (App-`Library` ist vom Backup ausgenommen, auf einem neuen Gerät setzt `NovaDeviceMarker` zurück).
/// AUS: empfangene Standorte nur als Koordinaten, kein Knopf, nichts geht an Apple oder Google.
/// AN: Knopf „In Karten öffnen“, vor dem Öffnen ein Hinweis mit „Abbrechen“ (Standard) und „Öffnen“.
enum NovaLocationPrivacy {

    private static let key = "nova.location.allowOpenInMaps"

    static var allowsOpenInMaps: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Hinweis vor dem Öffnen in Apple Karten
    static func confirmOpen(from view: UIView, open: @escaping () -> Void) {
        guard var presenter = view.window?.rootViewController else { return }
        while let presented = presenter.presentedViewController {
            presenter = presented
        }
        let alert = UIAlertController(
            title: nil,
            message: String(
                localized: "nova.location.open.warning",
                defaultValue: "This place will be opened in Apple Maps. Apple can then see the place."
            ),
            preferredStyle: .alert
        )
        let abbrechen = UIAlertAction(
            title: String(localized: "nova.preview.warning.cancel", defaultValue: "Cancel"),
            style: .cancel
        )
        alert.addAction(abbrechen)
        alert.addAction(UIAlertAction(
            title: String(localized: "nova.location.open.confirm", defaultValue: "Open"),
            style: .default
        ) { _ in open() })
        alert.preferredAction = abbrechen
        presenter.present(alert, animated: true)
    }
}

/// Nova E2E (Joe, 16.11.2026, Übergabe Aufgabe 16): Hinweis vor dem Öffnen von Links. Zeigt die echte, vollständige
/// Adresse und die Domain in ASCII-Form (Punycode), damit ähnlich aussehende Domains auffallen. Schalter „Vor dem Öffnen
/// von Links fragen“: Standard AN, nur auf diesem Gerät gespeichert. Es gibt weiterhin keine Link-Vorschau.
enum NovaLinkPrivacy {

    private static let key = "nova.links.askBeforeOpening"

    static var asksBeforeOpening: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func isWebLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// Domain in ASCII-Form (IDN als Punycode)
    static func asciiHost(of url: URL) -> String {
        if let komponenten = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let host = komponenten.encodedHost, !host.isEmpty {
            return host
        }
        return url.host ?? url.absoluteString
    }

    static func confirmationAlert(for url: URL, open: @escaping () -> Void) -> UIAlertController {
        let domain = asciiHost(of: url)
        let alert = UIAlertController(
            title: String(localized: "nova.link.warning.title", defaultValue: "Open link?"),
            message: "\(domain)\n\n\(url.absoluteString)",
            preferredStyle: .alert
        )
        let abbrechen = UIAlertAction(
            title: String(localized: "nova.preview.warning.cancel", defaultValue: "Cancel"),
            style: .cancel
        )
        alert.addAction(abbrechen)
        alert.addAction(UIAlertAction(
            title: String(localized: "nova.location.open.confirm", defaultValue: "Open"),
            style: .default
        ) { _ in open() })
        alert.preferredAction = abbrechen
        // Domain allein in der ersten Zeile, darunter die vollständige Adresse (nur öffentliche Schnittstellen)
        return alert
    }
}

/// Nova E2E (Übergabe Push, Aufgabe 3): Stille Ereignisse ohne Filter-Berechtigung zeigt die Erweiterung lautlos an
/// (Gruppe `nova.silent`, siehe `NovaContentFreePush` in WireDomain). Beim Öffnen der App werden sie wieder entfernt.
enum NovaSilentNotifications {

    static let thread = "nova.silent"
    private static var beobachter: NSObjectProtocol?

    static func startCleaning() {
        guard beobachter == nil else { return }
        aufraeumen()
        beobachter = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in aufraeumen() }
    }

    private static func aufraeumen() {
        let zentrale = UNUserNotificationCenter.current()
        zentrale.getDeliveredNotifications { mitteilungen in
            let ids = mitteilungen
                .filter { $0.request.content.threadIdentifier == thread }
                .map(\.request.identifier)
            guard !ids.isEmpty else { return }
            zentrale.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }
}
