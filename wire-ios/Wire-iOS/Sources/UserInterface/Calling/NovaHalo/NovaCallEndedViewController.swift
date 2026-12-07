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
import WireDataModel
import WireLogging
import WireSyncEngine

/// Nova E2E (Variante D · Halo+Orbit, Joe 01.12.2026): „Anruf beendet“ (schließt nach 2,5 s selbst) und
/// „Verpasster Anruf“ (bleibt, bis Zurückrufen, Nachricht oder Schließen getippt wird). Kreis 40 %, gedämpft.
final class NovaCallEndedViewController: UIViewController {

    enum Kind {
        case ended(duration: TimeInterval?)
        case missed(at: Date)
        /// Eigener ausgehender 1:1-Anruf, niemand nahm ab.
        case noAnswer
        /// Gegenseite hat abgelehnt. Fall und Text stehen, ausgelöst wird er noch nicht.
        case declined
    }

    private let conversation: ZMConversation
    private let user: UserType
    private let kind: Kind
    private let userSession: UserSession?
    private let halo = NovaHaloView()
    private let avatar = UserImageView(size: .big)
    private var closeTimer: Timer?
    private var isClosing = false
    private var novaDismissFinished = false
    private var novaDismissHandlers: [() -> Void] = []
    /// Restzeit der 2,5 s. Inaktiv pausiert, die Rückkehr läuft mit der Restzeit weiter.
    private var novaHold = NovaEndScreenSchedule.Hold(remaining: 0, running: false)
    private var novaHoldArmedAt: TimeInterval?
    private var novaHoldPaused = false
    private var novaActivityTokens: [NSObjectProtocol] = []
    /// Nach dem Schließen, z. B. um den nächsten verpassten Anruf zu zeigen.
    var novaOnDismiss: (() -> Void)?

    var novaRemoteConversationID: UUID? { conversation.remoteIdentifier }

    /// Der Router übernimmt das Schließen. Timer und Folgeaktion entfallen, das Blatt bleibt schließbar.
    func novaCancelFollowUp() {
        novaEndHoldTracking()
        novaOnDismiss = nil
    }

    deinit {
        closeTimer?.invalidate()
        novaRemoveActivityObservers()
    }

    /// Läuft, sobald dieses Blatt wirklich weg ist. Ist es das schon, sofort.
    func novaAttachDismiss(_ handler: @escaping () -> Void) {
        if novaDismissFinished {
            handler()
            return
        }
        novaDismissHandlers.append(handler)
    }

    /// Einziger Dismiss. Timer und Router hängen sich daran, statt selbst zu schließen.
    func novaRequestDismissFromOwner(animated: Bool = true) {
        close(reason: "router", animated: animated)
    }

    /// Ein neuer Anruf klingelt, auch über CallKit. Dieses Blatt geht sofort zu.
    func novaCloseForIncomingRing() {
        close(reason: "incomingRing")
    }

    /// Anderswo angenommen: genau diesen schon sichtbaren Endbildschirm schließen.
    func novaCloseAnsweredElsewhere() {
        close(reason: "answeredElsewhere")
    }

    init(conversation: ZMConversation, user: UserType, kind: Kind, userSession: UserSession?) {
        self.conversation = conversation
        self.user = user
        self.kind = kind
        self.userSession = userSession
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 10 / 255, green: 12 / 255, blue: 15 / 255, alpha: 1)

        let isPad = traitCollection.horizontalSizeClass == .regular
        let screen = UIScreen.main.bounds
        let diameter = isPad
            ? min(screen.width * UserImageViewContainer.novaPadHeroFraction, UserImageViewContainer.novaPadMaxSize)
            : UserImageViewContainer.novaPhoneHeroSize

        avatar.user = user
        avatar.userSession = userSession
        avatar.alpha = 0.55
        avatar.isAccessibilityElement = false
        halo.mode = .dimmed

        let name = UILabel()
        name.text = user.name
        name.font = .systemFont(ofSize: isPad ? 34 : 28, weight: .bold)
        name.textColor = .white
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.6

        let accent = UIView()
        accent.backgroundColor = IconLabelButton.novaTurquoise
        accent.layer.cornerRadius = 1

        let status = UILabel()
        status.font = .systemFont(ofSize: 14, weight: .medium)
        status.textAlignment = .center
        status.accessibilityIdentifier = "nova.end.status"
        let line = Self.statusLine(for: kind)
        status.text = line.text
        status.textColor = line.alert ? IconLabelButton.novaRed : UIColor(white: 1, alpha: 0.6)

        let callBack = NovaRoundCallButton(
            title: String(localized: "nova.call.callback", defaultValue: "Call back"),
            image: NovaCallGlyph.annehmen.image(pointSize: 22),
            style: .primary
        )
        let message = NovaRoundCallButton(
            title: String(localized: "nova.call.message", defaultValue: "Message"),
            image: NovaCallGlyph.nachricht.image(pointSize: 22),
            style: .normal
        )
        let close = NovaRoundCallButton(
            title: String(localized: "nova.call.close", defaultValue: "Close"),
            image: NovaCallGlyph.schliessen.image(pointSize: 22),
            style: .normal
        )
        callBack.addAction(UIAction { [weak self] _ in self?.callBack() }, for: .touchUpInside)
        message.addAction(UIAction { [weak self] _ in self?.openChat() }, for: .touchUpInside)
        close.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [callBack, message, close])
        buttons.axis = .horizontal
        buttons.distribution = .equalSpacing
        buttons.alignment = .top

        let card = UIView()
        card.backgroundColor = UIColor(white: 1, alpha: 0.06)
        card.layer.cornerRadius = 28
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor(white: 1, alpha: 0.10).cgColor
        let encryption = UILabel()
        encryption.text = "🔒 " + L10n.Localizable.Call.Status.endToEndEncrypted
        encryption.font = .systemFont(ofSize: 12, weight: .medium)
        encryption.textColor = UIColor(white: 1, alpha: 0.7)
        encryption.textAlignment = .center
        // Grok NIEDRIG 11: VoiceOver liest den Text, nicht das Schloss-Emoji.
        encryption.accessibilityLabel = L10n.Localizable.Call.Status.endToEndEncrypted

        [halo, avatar, name, accent, status, card, encryption, buttons].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        view.sendSubviewToBack(halo)

        // iPad: Kreis, Name und Knöpfe als Block senkrecht mittig; iPhone: Kreis oben, Karte unten.
        let block = UILayoutGuide()
        view.addLayoutGuide(block)
        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: diameter),
            avatar.heightAnchor.constraint(equalToConstant: diameter),
            avatar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            halo.centerXAnchor.constraint(equalTo: avatar.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: avatar.centerYAnchor),
            halo.widthAnchor.constraint(equalTo: avatar.widthAnchor, multiplier: 1.7),
            halo.heightAnchor.constraint(equalTo: avatar.heightAnchor, multiplier: 1.7),
            name.topAnchor.constraint(equalTo: avatar.bottomAnchor, constant: 36),
            name.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            name.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            accent.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 8),
            accent.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            accent.widthAnchor.constraint(equalToConstant: 36),
            accent.heightAnchor.constraint(equalToConstant: 2),
            status.topAnchor.constraint(equalTo: accent.bottomAnchor, constant: 10),
            status.leadingAnchor.constraint(equalTo: name.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: name.trailingAnchor),
            // Grok MITTEL 8: Kanten als Grenzen, Breite höchstens 560 pt (iPad/Querformat lösbar).
            card.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            card.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32).withPriority(.defaultHigh),
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            encryption.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            encryption.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            buttons.topAnchor.constraint(equalTo: encryption.bottomAnchor, constant: 14),
            buttons.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            buttons.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            buttons.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            block.topAnchor.constraint(equalTo: avatar.topAnchor),
            block.bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])
        if isPad {
            NSLayoutConstraint.activate([
                card.topAnchor.constraint(equalTo: status.bottomAnchor, constant: 48),
                block.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor)
            ])
        } else {
            NSLayoutConstraint.activate([
                card.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
                avatar.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor, constant: -110)
            ])
        }

    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 2,5 s ab Sichtbarkeit, nicht ab dem Laden. Der Timer startet erst hier.
        // Wird die App inaktiv, pausiert die Restzeit und läuft bei der Rückkehr weiter.
        WireLogger.calling.info("nova end screen: shown \(kindName) t=\(NovaEndScreenSchedule.timestamp())")
        novaArmHoldIfNeeded()
    }

    private func novaArmHoldIfNeeded() {
        guard Self.closesAfterDelay(kind), !isClosing else { return }
        if novaHoldPaused {
            novaResumeHold()
            return
        }
        guard closeTimer == nil, novaHoldArmedAt == nil else { return }
        novaHold = .start()
        novaScheduleHoldTimer()
        novaObserveActivityIfNeeded()
    }

    private func novaScheduleHoldTimer() {
        closeTimer?.invalidate()
        closeTimer = nil
        guard novaHold.running else { return }
        guard novaHold.remaining > 0 else {
            let animated = NovaEndScreenSchedule.animatesTransition(closesAfterDelay: true)
            close(reason: "timer", animated: animated)
            return
        }
        novaHoldArmedAt = ProcessInfo.processInfo.systemUptime
        let interval = novaHold.remaining
        closeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            WireLogger.calling.info("nova end screen: timer t=\(NovaEndScreenSchedule.timestamp())")
            guard let self else { return }
            let animated = NovaEndScreenSchedule.animatesTransition(
                closesAfterDelay: Self.closesAfterDelay(self.kind)
            )
            self.close(reason: "timer", animated: animated)
        }
    }

    private func novaObserveActivityIfNeeded() {
        guard novaActivityTokens.isEmpty else { return }
        let center = NotificationCenter.default
        novaActivityTokens.append(center.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.novaPauseHold()
        })
        novaActivityTokens.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.novaResumeHold()
        })
    }

    private func novaPauseHold() {
        guard !isClosing, novaHold.running, let armed = novaHoldArmedAt else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - armed
        novaHold = novaHold.pause(elapsed: elapsed)
        novaHoldArmedAt = nil
        novaHoldPaused = true
        closeTimer?.invalidate()
        closeTimer = nil
        WireLogger.calling.info(
            "nova end screen: hold paused remaining \(String(format: "%.3f", novaHold.remaining))"
        )
    }

    private func novaResumeHold() {
        guard novaHoldPaused, !isClosing else { return }
        novaHoldPaused = false
        novaHold = novaHold.resume()
        novaScheduleHoldTimer()
        WireLogger.calling.info(
            "nova end screen: hold resumed remaining \(String(format: "%.3f", novaHold.remaining))"
        )
    }

    private func novaEndHoldTracking() {
        closeTimer?.invalidate()
        closeTimer = nil
        novaHoldArmedAt = nil
        novaHoldPaused = false
        novaHold = NovaEndScreenSchedule.Hold(remaining: 0, running: false)
        novaRemoveActivityObservers()
    }

    private func novaRemoveActivityObservers() {
        novaActivityTokens.forEach { NotificationCenter.default.removeObserver($0) }
        novaActivityTokens.removeAll()
    }

    /// Titelzeile. „Keine Antwort“ und „Anruf abgelehnt“ ohne Dauer. Nur „Verpasst“ ist rot.
    static func statusLine(for kind: Kind) -> (text: String, alert: Bool) {
        switch kind {
        case let .ended(duration):
            let ended = String(localized: "nova.call.ended", defaultValue: "Call ended")
            let text = duration.map { "\(ended) · \(format($0))" } ?? ended
            return (text, false)
        case let .missed(date):
            let missed = String(localized: "nova.call.missed", defaultValue: "Missed call")
            let time = DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short)
            return ("\(missed) · \(time)", true)
        case .noAnswer:
            return (String(localized: "nova.call.no_answer", defaultValue: "No answer"), false)
        case .declined:
            return (String(localized: "nova.call.declined", defaultValue: "Call declined"), false)
        }
    }

    /// „Verpasst“ bleibt stehen. Die anderen drei schließen nach 2,5 s ab Sichtbarkeit.
    static func closesAfterDelay(_ kind: Kind) -> Bool {
        switch kind {
        case .ended, .noAnswer, .declined:
            return true
        case .missed:
            return false
        }
    }

    private var kindName: String {
        switch kind {
        case .missed: return "missed"
        case .ended: return "ended"
        case .noAnswer: return "noAnswer"
        case .declined: return "declined"
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        halo.circleDiameter = avatar.bounds.width
    }

    private static func format(_ duration: TimeInterval) -> String {
        let seconds = Int(duration.rounded())
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func close(reason: String = "button", animated: Bool = true, completion: (() -> Void)? = nil) {
        // Timer, Knopf und Router schließen nur einmal. Ein zweiter Aufruf hängt sich an denselben Abschluss.
        if isClosing {
            if let completion {
                novaAttachDismiss(completion)
            }
            return
        }
        isClosing = true
        novaEndHoldTracking()
        WireLogger.calling.info("nova end screen: close \(kindName) by \(reason) t=\(NovaEndScreenSchedule.timestamp())")
        let notify = novaOnDismiss
        novaOnDismiss = nil
        let finish = { [weak self] in
            WireLogger.calling.info("nova end screen: dismiss-finished t=\(NovaEndScreenSchedule.timestamp())")
            completion?()
            notify?()
            self?.novaFinishDismissHandlers()
        }
        guard presentingViewController != nil else {
            finish()
            return
        }
        dismiss(animated: animated, completion: finish)
    }

    private func novaFinishDismissHandlers() {
        novaDismissFinished = true
        let handlers = novaDismissHandlers
        novaDismissHandlers.removeAll()
        handlers.forEach { $0() }
    }

    private func callBack() {
        let conversation = conversation
        close {
            // Codex R7 HOCH (links 03.12.): Läuft oder klingelt inzwischen ein anderer Anruf (z. B. B über CallKit,
            // der im Prioritätsanruf bewusst fehlt), würde ein Rückruf ihn über CallKit beenden. Dann nicht
            // zurückrufen, sondern nur den Chat öffnen.
            if NovaCallEndedViewController.novaAnotherCallIsActive(besides: conversation) {
                WireLogger.calling.info("nova end screen: call back skipped, another call active")
                ZClientViewController.shared?.showConversation(conversation, at: nil)
                return
            }
            conversation.startAudioCall()
        }
    }

    /// Wahr, wenn irgendein Anruf läuft oder klingelt, auch ein neuer in derselben Unterhaltung
    /// (Codex R8: sonst nähme „Zurückrufen“ über CallKit einen neuen eingehenden Anruf an).
    static func novaAnotherCallIsActive(besides conversation: ZMConversation) -> Bool {
        guard let callCenter = ZMUserSession.shared()?.callCenter else { return false }
        return callCenter.nonIdleCalls.contains { _, state in
            switch state {
            case .none, .unknown, .terminating, .mediaStopped: return false
            default: return true
            }
        }
    }

    private func openChat() {
        let conversation = conversation
        close { ZClientViewController.shared?.showConversation(conversation, at: nil) }
    }
}
