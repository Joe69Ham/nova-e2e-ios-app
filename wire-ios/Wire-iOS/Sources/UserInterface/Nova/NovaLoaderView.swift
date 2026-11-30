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

/// Nova E2E: Ladebildschirm der Web-App beim Kaltstart (Joe, Build-10/11-Feedback): Zeichen-Quallen (`AppLoader.tsx`,
/// `#loader`), Nova-E²E-Logo (Schild 52 pt + Wortmarke 190 × 48, 14 pt Abstand), „Hallo, <Name>.“ (20 pt halbfett,
/// #f2f4f7) und der Ladestand (13 pt, #aab5bf), Hintergrund #05070a (`novae2e.less`, `AppLoader.styles.ts`).
/// Die Quallen ziehen hinter dem Logo durch und scheinen durch die Wortmarke (der „Glitch“); die Texte haben den dunklen Schein dahinter.
/// Das Logo steht genau dort, wo es der Startbildschirm des Systems zeigt (`nova-start-logo`), damit es nahtlos ist.
final class NovaLoaderView: UIView {

    private let status: UILabel
    private let gruss: UILabel

    init(name: String?) {
        gruss = Self.label(
            "",
            font: .systemFont(ofSize: 20, weight: .semibold),
            color: UIColor(red: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF7 / 255, alpha: 1)
        )
        status = Self.label(
            NovaLoader.Step.contacts.text,
            font: .systemFont(ofSize: 13),
            color: UIColor(red: 0xAA / 255, green: 0xB5 / 255, blue: 0xBF / 255, alpha: 1)
        )
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 5 / 255, green: 7 / 255, blue: 10 / 255, alpha: 1)
        accessibilityViewIsModal = true
        setName(name)

        let logo = UIImageView(image: UIImage(named: "nova-start-logo"))
        logo.contentMode = .scaleAspectFit
        logo.isAccessibilityElement = true
        logo.accessibilityLabel = "Nova E²E"

        let texte = UIStackView(arrangedSubviews: [gruss, status])
        texte.axis = .vertical
        texte.alignment = .center
        texte.spacing = 10

        [logo, texte].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            addSubview($0)
        }

        // Quallen hinter Logo und Texten (die Seite hat einen eigenen dunklen Hintergrund); durch die Lücken der
        // Wortmarke scheinen die Zeichen durch wie im Web (in Bewegung nur ohne „Bewegung reduzieren“)
        if !UIAccessibility.isReduceMotionEnabled {
            let quallen = NovaWebJelliesView(mode: .loader)
            quallen.translatesAutoresizingMaskIntoConstraints = false
            insertSubview(quallen, at: 0)
            NSLayoutConstraint.activate([
                quallen.topAnchor.constraint(equalTo: topAnchor),
                quallen.bottomAnchor.constraint(equalTo: bottomAnchor),
                quallen.leadingAnchor.constraint(equalTo: leadingAnchor),
                quallen.trailingAnchor.constraint(equalTo: trailingAnchor)
            ])
        }

        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: 256),
            logo.heightAnchor.constraint(equalToConstant: 52),
            logo.centerXAnchor.constraint(equalTo: centerXAnchor),
            logo.centerYAnchor.constraint(equalTo: centerYAnchor),
            // Web: Marke 28 px Abstand nach unten, Gruß 12 px darüber
            texte.topAnchor.constraint(equalTo: logo.bottomAnchor, constant: 28 + 12),
            texte.centerXAnchor.constraint(equalTo: centerXAnchor),
            texte.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            texte.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setName(_ name: String?) {
        gruss.text = name.flatMap { $0.isEmpty ? nil : "Hallo, \($0)." }
        gruss.isHidden = gruss.text == nil
    }

    func show(_ step: NovaLoader.Step) {
        guard status.text != step.text else { return }
        UIView.transition(with: status, duration: 0.2, options: .transitionCrossDissolve) {
            self.status.text = step.text
        }
        UIAccessibility.post(notification: .announcement, argument: step.text)
    }

    /// Text mit dem dunklen Schein dahinter (Web: text-shadow bis 34 px in #05070a)
    private static func label(_ text: String, font: UIFont, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = color
        label.textAlignment = .center
        label.numberOfLines = 0
        label.layer.shadowColor = UIColor(red: 5 / 255, green: 7 / 255, blue: 10 / 255, alpha: 1).cgColor
        label.layer.shadowOpacity = 1
        label.layer.shadowRadius = 10
        label.layer.shadowOffset = .zero
        return label
    }
}

/// Nova E2E: steuert den Ladebildschirm. Nur beim Kaltstart (App war ganz geschlossen), nicht beim Zurückkehren aus
/// dem Hintergrund. Er steht mindestens `minimumDuration` und bis die Sitzung fertig ist: angemeldet, verbunden und
/// die erste Synchronisierung (Kontakte, Unterhaltungen, neue Nachrichten) abgeschlossen. Dann blendet er sanft aus.
/// Ohne Netz bleibt er höchstens `offlineLimit` stehen und zeigt das an, dann geht es in die App (sonst käme man
/// ohne Verbindung nicht an seine Nachrichten).
@MainActor
enum NovaLoader {

    static let isEnabled = true
    static let minimumDuration: TimeInterval = 2
    static let offlineLimit: TimeInterval = 30

    enum Step {
        case contacts
        case messages
        case almostDone
        case offline
        case call

        // Texte wie in der Web-App (de-DE.json: initValidatedClient, initReceivedUserData, initUpdatedFromNotifications)
        var text: String {
            switch self {
            case .contacts: "Lade deine Kontakte und Unterhaltungen"
            case .messages: "Suche nach neuen Nachrichten"
            case .almostDone: "Fast fertig - viel Erfolg mit Nova E²E"
            case .offline: "Keine Verbindung – warte auf das Netz"
            case .call: "Anruf wird verbunden …"
            }
        }
    }

    private static var window: UIWindow?
    private static var view: NovaLoaderView?
    private static var startedAt = Date()
    private static var token: Any?
    private static var observer: Observer?
    private static var isClosing = false
    private static var didShowOnce = false
    /// Nova E2E (Ergänzung 8, 30.11.): App über die Mitteilung eines eingehenden Anrufs geöffnet – statt der Startseite
    /// direkt zum Anrufbildschirm. Der Ladebildschirm bleibt mit „Anruf wird verbunden …“ stehen, bis der Anruf gezeigt
    /// wird, endet oder `callWaitLimit` abläuft.
    private(set) static var isWaitingForCall = false
    static let callWaitLimit: TimeInterval = 10
    static let incomingCallOpenedNotification = Notification.Name("NovaIncomingCallNotificationOpened")
    private static var callObserver: Any?
    private static weak var appWindow: UIWindow?
    private static var callWaitID = 0

    /// Einmal beim Start: auf das Öffnen einer Anruf-Mitteilung hören.
    /// Ergänzung 8 ist für Build 31 abgeschaltet (Prüfung Grok/Codex: Reihenfolge Mitteilung ↔ Anrufanzeige nicht sicher;
    /// erst mit TestFlight-Build und echten Mitteilungen testbar). Ohne Beobachter bleibt alles beim bisherigen Verhalten.
    static let isCallLaunchEnabled = false

    static func installCallObserver() {
        guard isCallLaunchEnabled, callObserver == nil else { return }
        callObserver = NotificationCenter.default.addObserver(
            forName: incomingCallOpenedNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated { expectCall() }
        }
    }

    /// App über eine Anruf-Mitteilung geöffnet.
    static func expectCall() {
        isWaitingForCall = true
        callWaitID += 1
        let id = callWaitID
        // Warmstart: Ladebildschirm ist schon weg – kurz wieder zeigen, damit nicht erst die Startseite erscheint.
        // Nicht, wenn schon ein Bildschirm (z. B. der Anruf) darüber liegt – sonst verdeckt der Loader ihn bis zur Grenze.
        if window == nil, appWindow != nil, appWindow?.rootViewController?.presentedViewController == nil {
            present(name: nil)
        }
        view?.show(.call)
        // Grenze erst ab hier; ein späterer Aufruf (zweite Mitteilung) startet sie neu.
        DispatchQueue.main.asyncAfter(deadline: .now() + callWaitLimit) {
            guard isWaitingForCall, callWaitID == id else { return }
            isWaitingForCall = false
            close()
        }
    }

    /// Der Anrufbildschirm ist da (oder der Anruf ist vorbei): Ladebildschirm sofort weg.
    static func callPresented() {
        guard isWaitingForCall else { return }
        isWaitingForCall = false
        close(animated: false)
    }

    /// Beim Start der App, wenn ein Konto angemeldet ist
    static func showAtLaunch(in appWindow: UIWindow, name: String?) {
        guard isEnabled, !didShowOnce, appWindow.windowScene != nil else { return }
        didShowOnce = true
        Self.appWindow = appWindow
        present(name: name)
    }

    private static func present(name: String?) {
        guard let scene = appWindow?.windowScene else { return }
        let fenster = UIWindow(windowScene: scene)
        fenster.windowLevel = .alert + 1
        fenster.backgroundColor = .clear
        let inhalt = UIViewController()
        let loader = NovaLoaderView(name: name)
        inhalt.view = loader
        fenster.rootViewController = inhalt
        fenster.isHidden = false
        window = fenster
        view = loader
        startedAt = Date()
        UIAccessibility.post(notification: .screenChanged, argument: loader)

        DispatchQueue.main.asyncAfter(deadline: .now() + offlineLimit) {
            guard window != nil, !isWaitingForCall else { return }
            close()
        }
    }

    /// Die Sitzung ist da: auf die erste Synchronisierung warten
    static func sessionReady(_ userSession: UserSession, appWindow: UIWindow) {
        guard isEnabled, window != nil, !isClosing else { return }
        view?.setName(userSession.selfUser.name)
        guard let session = userSession as? ZMUserSession else {
            close()
            return
        }
        let beobachter = Observer()
        observer = beobachter
        token = ZMNetworkAvailabilityChangeNotification.addNetworkAvailabilityObserver(
            beobachter,
            notificationContext: session.managedObjectContext.notificationContext
        )
        update(session.networkState)
    }

    fileprivate static func update(_ state: NetworkState) {
        switch state {
        case .onlineSynchronizing:
            view?.show(isWaitingForCall ? .call : .messages)
        case .offline:
            view?.show(.offline)
        case .online:
            // Ergänzung 8: Bei geöffneter Anruf-Mitteilung nicht zur Startseite – auf den Anrufbildschirm warten.
            guard !isWaitingForCall else { return }
            view?.show(.almostDone)
            let rest = max(0.6, minimumDuration - Date().timeIntervalSince(startedAt))
            DispatchQueue.main.asyncAfter(deadline: .now() + rest) {
                guard !isWaitingForCall else { return }
                close()
            }
        }
    }

    /// Sofort weg, z. B. wenn statt der App die Anmeldung oder die App-Sperre kommt
    static func dismissNow() {
        isWaitingForCall = false // Ergänzung 8: Sperre/Anmeldung – alte Anrufabsicht verwerfen
        guard window != nil else { return }
        close(animated: false)
    }

    private static func close(animated: Bool = true) {
        guard let fenster = window, !isClosing else { return }
        isClosing = true
        token = nil
        observer = nil
        UIView.animate(withDuration: animated ? 0.45 : 0, delay: 0, options: .curveEaseInOut) {
            fenster.alpha = 0
        } completion: { _ in
            fenster.isHidden = true
            window = nil
            view = nil
            isClosing = false
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private final class Observer: ZMNetworkAvailabilityObserver {
        func didChangeAvailability(newState: NetworkState) {
            DispatchQueue.main.async { NovaLoader.update(newState) }
        }
    }
}
