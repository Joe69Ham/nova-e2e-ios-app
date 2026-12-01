//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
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
import WireLogging
import WireSyncEngine

final class CallController: NSObject {

    // MARK: - Public Implentation

    weak var router: ActiveCallRouterProtocol?
    var callConversationProvider: CallConversationProvider?

    // MARK: - Private Implentation

    private let userSession: UserSession
    private var observerTokens: [Any] = []
    private var minimizedCall: ZMConversation?

    private var priorityCallConversation: ZMConversation? {
        callConversationProvider?.priorityCallConversation
    }

    private var dateOfLastErrorAlertByConversationId = [AVSIdentifier: Date]()
    /// Nova E2E (Variante D): Beginn verbundener Anrufe für „Anruf beendet · mm:ss“.
    private var novaCallStart = [UUID: Date]()
    private var alertDebounceInterval: TimeInterval { 15 * .oneMinute  }

    // MARK: - Init

    init(userSession: UserSession) {
        self.userSession = userSession
        super.init()
        addObservers(userSession: userSession)
    }

    deinit {
        observerTokens.removeAll()
    }

    // MARK: - Public Implementation

    func updateActiveCallPresentationState() {
        guard let priorityCallConversation else {
            dismissCall()
            return
        }
        showCallTopOverlay(for: priorityCallConversation)
        presentOrMinimizeActiveCall(for: priorityCallConversation)
    }

    // MARK: - Private Implementation

    private func addObservers(userSession: UserSession) {
        observerTokens.append(userSession.addConferenceCallStateObserver(self))
        observerTokens.append(userSession.addConferenceCallErrorObserver(self))
    }

    /// Nova E2E (Ergänzung 8): Wartet der Ladebildschirm auf einen Anruf aus der Mitteilung? Nur auf dem Main-Thread
    /// lesen (kein Absturz durch assumeIsolated außerhalb des MainActor, Codex 30.11.).
    private var novaWaitingForCall: Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { NovaLoader.isWaitingForCall }
    }

    private func presentOrMinimizeActiveCall(for conversation: ZMConversation) {
        // Ergänzung 8: Öffnen der Anruf-Mitteilung holt auch einen minimierten Anruf nach vorn.
        if conversation == minimizedCall, !novaWaitingForCall {
            minimizeCall()
        } else {
            presentCall(in: conversation)
        }
    }

    private func minimizeCall() {
        router?.minimizeCall(animated: true, completion: nil)
    }

    private func presentCall(in conversation: ZMConversation) {
        guard let voiceChannel = conversation.voiceChannel else { return }
        if minimizedCall == conversation { minimizedCall = nil }

        // Nova E2E (Ergänzung 8): Über die Anruf-Mitteilung geöffnet → ohne Übergang direkt zum Anrufbildschirm.
        let waitingForCall = novaWaitingForCall
        let animated = waitingForCall ? false : shouldAnimateTransitionForCall(in: conversation)
        guard let router else { return }
        router.presentActiveCall(for: voiceChannel, animated: animated)
        if waitingForCall {
            MainActor.assumeIsolated { NovaLoader.callPresented() }
        }
    }

    private func dismissCall() {
        // Nova E2E (Joe 02.12.): nach Anrufende kein grüner Balken „Zum Anruf zurückkehren / Auflegen…“ –
        // sofort ausblenden statt erst nach dem Wegblenden des Anrufbildschirms.
        hideCallTopOverlay()
        router?.dismissActiveCall(animated: true, completion: { [weak self] in
            self?.hideCallTopOverlay()
            self?.minimizedCall = nil
        })
    }

    private func showCallTopOverlay(for conversation: ZMConversation) {
        router?.showCallTopOverlay(for: conversation)
    }

    private func hideCallTopOverlay() {
        router?.hideCallTopOverlay()
    }

    private func shouldAnimateTransitionForCall(in conversation: ZMConversation) -> Bool {
        guard SessionManager.shared?.callNotificationStyle == .callKit else {
            return true
        }

        switch conversation.voiceChannel?.state {
        case .outgoing?:
            return true
        default:
            return false // We don't want animate when transition from CallKit screen
        }
    }

    private func isClientOutdated(callState: CallState) -> Bool {
        switch callState {
        case let .terminating(reason) where reason == .outdatedClient:
            true
        default:
            false
        }
    }

    private func acceptDegradedCall(conversation: ZMConversation) {
        guard let userSession = userSession as? ZMUserSession else { return }

        userSession.enqueue {
            conversation.voiceChannel?.continueByDecreasingConversationSecurity(userSession: userSession)
        } completionHandler: {
            conversation.joinCall()
        }
    }

    private func cancelCall(conversation: ZMConversation) {
        guard let userSession = userSession as? ZMUserSession else { return }
        conversation.voiceChannel?.leave(userSession: userSession, completion: nil)
    }

}

// MARK: - WireCallCenterCallStateObserver

extension CallController: WireCallCenterCallStateObserver {

    func callCenterDidChange(
        callState: CallState,
        conversation: ZMConversation,
        caller: UserType,
        timestamp: Date?,
        previousCallState: CallState?
    ) {

        presentUnsupportedVersionAlertIfNecessary(callState: callState)
        novaHandleCallEnd(callState: callState, conversation: conversation, previousCallState: previousCallState)
        presentSecurityDegradedAlertIfNecessary(for: conversation, callState: callState) { continueCall in
            if continueCall {
                self.updateActiveCallPresentationState()
            }
        }
    }

    /// Nova E2E (Variante D · Halo+Orbit, Joe 01.12.2026): nach einem 1:1-Anruf „Anruf beendet“ (2,5 s) bzw. nach einem
    /// nicht angenommenen eingehenden Anruf „Verpasster Anruf“ (bleibt stehen). Nur bei aktiver App, nie in Gruppen.
    private func novaHandleCallEnd(callState: CallState, conversation: ZMConversation, previousCallState: CallState?) {
        guard let id = conversation.remoteIdentifier else { return }
        switch callState {
        case .established, .establishedDataChannel:
            if novaCallStart[id] == nil {
                novaCallStart[id] = conversation.voiceChannel?.callStartDate ?? Date()
            }
        default:
            break
        }
        guard case let .terminating(reason) = callState else { return }
        let start = novaCallStart.removeValue(forKey: id)
        guard conversation.conversationType == .oneOnOne,
              let user = conversation.connectedUser,
              UIApplication.shared.applicationState == .active else { return }
        // Anruftest 02.12.: beim Ende kommt `previousCallState` nicht verlässlich als „verbunden“ an (kein Endbildschirm).
        // Wie Wires CallQualityController: verbunden gewesen = Startzeit gemerkt.
        let kind: NovaCallEndedViewController.Kind
        if let start {
            guard reason != .answeredElsewhere else { return }
            kind = .ended(duration: Date().timeIntervalSince(start))
        } else if case let .incoming(_, shouldRing, _)? = previousCallState {
            // Grok MITTEL 5: nur wirklich verpasst – es klingelte noch (nicht selbst abgelehnt/ignoriert),
            // keine Antwort bzw. Anrufer hat aufgelegt; nicht anderswo angenommen/abgelehnt.
            guard shouldRing, [.canceled, .timeout, .normal].contains(reason) else { return }
            kind = .missed(at: Date())
        } else {
            WireLogger.calling.info("nova end screen: no start, previous=\(String(describing: previousCallState))")
            return
        }
        novaPresentEndScreen(conversation: conversation, user: user, kind: kind, attempt: 0)
    }

    /// Grok HOCH 1: erst zeigen, wenn der Anrufbildschirm wirklich weg ist (sonst verschwindet der Endbildschirm mit ihm);
    /// nicht bei einem neuen Anruf, nicht doppelt, nur bei aktiver App.
    private func novaPresentEndScreen(
        conversation: ZMConversation,
        user: UserType,
        kind: NovaCallEndedViewController.Kind,
        attempt: Int
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            // Gerätetest 02.12.: nach eigenem Auflegen bleibt dieselbe Unterhaltung noch eine Weile „Prioritätsanruf“
            // (terminating) – nur ein ANDERER bzw. wieder laufender Anruf verhindert den Endbildschirm.
            if let priority = priorityCallConversation {
                let sameCall = priority.remoteIdentifier == conversation.remoteIdentifier
                var stillActive = true
                if sameCall {
                    if let state = priority.voiceChannel?.state {
                        switch state {
                        case .terminating, .none: stillActive = false
                        default: stillActive = true
                        }
                    } else {
                        stillActive = false
                    }
                }
                if !sameCall || stillActive {
                    WireLogger.calling.info("nova end screen: skipped, another/active call")
                    return
                }
            }
            guard UIApplication.shared.applicationState == .active else {
                WireLogger.calling.info("nova end screen: skipped, app not active")
                return
            }
            guard let top = UIApplication.shared.topmostViewController(onlyFullScreen: false),
                  !(top is NovaCallEndedViewController) else { return }
            guard !top.containsCallScreen, !top.isBeingDismissed, !top.isBeingPresented,
                  !(top is UIAlertController) else {
                if attempt < 25 {
                    novaPresentEndScreen(conversation: conversation, user: user, kind: kind, attempt: attempt + 1)
                } else {
                    WireLogger.calling.info("nova end screen: gave up, top=\(type(of: top))")
                }
                return
            }
            WireLogger.calling.info("nova end screen: present on \(type(of: top)) attempt \(attempt)")
            top.present(
                NovaCallEndedViewController(conversation: conversation, user: user, kind: kind, userSession: userSession),
                animated: true
            )
        }
    }

    private func presentUnsupportedVersionAlertIfNecessary(callState: CallState) {
        guard isClientOutdated(callState: callState) else { return }
        router?.presentUnsupportedVersionAlert()
    }

    /// Present warning about incoming call on unverified conversation
    /// - Parameters:
    ///   - conversation: unverified conversation
    ///   - callState: state of the incoming call
    ///   - continueCallBlock: block to execute if no alert is shown or after user confirm or cancel choice on alert
    private func presentSecurityDegradedAlertIfNecessary(
        for conversation: ZMConversation,
        callState: CallState,
        continueCallBlock: @escaping (Bool) -> Void
    ) {
        guard let voiceChannel = conversation.voiceChannel else {
            // no alert to show, continue
            continueCallBlock(true)
            return
        }

        let degradationState = voiceChannel.degradationState

        let alertCompletion: (AlertChoice) -> Void = { [weak self] choice in
            switch choice {
            case .cancel:
                self?.cancelCall(conversation: conversation)
                continueCallBlock(false)
            case .confirm:
                self?.acceptDegradedCall(conversation: conversation)
                continueCallBlock(true)
            case .ok:
                continueCallBlock(true)
            case .alreadyPresented:
                // do nothing
                break
            }
        }

        switch (degradationState, callState) {
        case (
            .incoming(reason: let degradationReason),
            .incoming(isVideo: _, shouldRing: true, degraded: true)
        ):
            router?.presentIncomingSecurityDegradedAlert(
                for: degradationReason,
                completion: alertCompletion
            )

        case (_, .terminating(reason: .securityDegraded)):
            if let reason = voiceChannel.degradationReason {
                router?.presentEndingSecurityDegradedAlert(
                    for: reason,
                    completion: alertCompletion
                )
            }

        default:
            // no alert to show, continue
            continueCallBlock(true)
            // dismiss alert that would be there
            router?.dismissSecurityDegradedAlertIfNeeded()
        }
    }
}

// MARK: - ActiveCallViewControllerDelegate

extension CallController: ActiveCallViewControllerDelegate {
    func activeCallViewControllerDidDisappear(
        _ activeCallViewController: UIViewController,
        for conversation: ZMConversation?
    ) {
        router?.dismissActiveCall(animated: true, completion: nil)
        minimizedCall = conversation
    }
}

extension CallController: CallViewControllerDelegate {
    func callViewControllerDidDisappear(
        _ callController: CallViewController,
        for conversation: ZMConversation?
    ) {
        activeCallViewControllerDidDisappear(callController, for: conversation)
    }
}

// MARK: - WireCallCenterCallErrorObserver

extension CallController: WireCallCenterCallErrorObserver {
    func callCenterDidReceiveCallError(_ error: CallError, conversationId: AVSIdentifier) {
        guard
            error == .unknownProtocol,
            shouldDisplayErrorAlert(for: conversationId)
        else {
            return
        }

        dateOfLastErrorAlertByConversationId[conversationId] = Date()
        router?.presentUnsupportedVersionAlert()
    }

    private func shouldDisplayErrorAlert(for conversation: AVSIdentifier) -> Bool {
        guard let dateOfLastErrorAlert = dateOfLastErrorAlertByConversationId[conversation] else {
            return true
        }

        let elapsedTimeIntervalSinceLastAlert = -dateOfLastErrorAlert.timeIntervalSinceNow
        return elapsedTimeIntervalSinceLastAlert > alertDebounceInterval
    }
}

extension CallController {
    // NOTA BENE: THIS MUST BE USED JUST FOR TESTING PURPOSE
    func testHelper_setMinimizedCall(_ conversation: ZMConversation?) {
        minimizedCall = conversation
    }
}
