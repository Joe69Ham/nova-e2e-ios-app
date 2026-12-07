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
import WireCommonComponents
import WireSyncEngine

enum AlertChoice {
    case cancel
    case confirm
    case alreadyPresented
    case ok
}

// MARK: - ActiveCallRouterProtocol

protocol ActiveCallRouterProtocol: AnyObject {
    func presentActiveCall(for voiceChannel: VoiceChannel, animated: Bool)
    func dismissActiveCall(animated: Bool, completion: Completion?)
    func minimizeCall(animated: Bool, completion: Completion?)
    func showCallTopOverlay(for conversation: ZMConversation)
    func hideCallTopOverlay()
    func presentEndingSecurityDegradedAlert(
        for reason: CallDegradationReason,
        completion: @escaping (AlertChoice) -> Void
    )
    func presentIncomingSecurityDegradedAlert(
        for reason: CallDegradationReason,
        completion: @escaping (AlertChoice) -> Void
    )
    func dismissSecurityDegradedAlertIfNeeded()
    func presentUnsupportedVersionAlert()
    /// Identität des sichtbaren Rückkehrbalkens. Ein Dismiss-Abschluss entfernt nur diesen.
    var novaTopOverlayIdentity: ObjectIdentifier? { get }
    func novaHideTopOverlay(ifIdentity token: ObjectIdentifier?)
    /// Laufendes Blatt einer anderen Unterhaltung. Das Klingeln darf es nicht verdrängen.
    func novaKeepsForeignSheet(forRinging conversation: ZMConversation) -> Bool
}

// MARK: - CallQualityRouterProtocol

// sourcery: AutoMockable
protocol CallQualityRouterProtocol: AnyObject {
    func presentCallQualitySurvey(with callDuration: TimeInterval)
    func dismissCallQualitySurvey(completion: Completion?)
    func presentCallFailureDebugAlert(mainWindow: UIWindow)
    func presentCallQualityRejection(mainWindow: UIWindow)
}

typealias PostCallAction = (@escaping Completion) -> Void

// MARK: - ActiveCallRouter

final class ActiveCallRouter<TopOverlayPresenter>
    where TopOverlayPresenter: TopOverlayPresenting {

    // MARK: - Public Property

    var isActiveCallShown = false {
        didSet {
            if isActiveCallShown {
                isPresentingActiveCall = false
            }
        }
    }

    var isPresentingActiveCall = false

    // MARK: - Private Properties

    private let userSession: UserSession
    private let topOverlayPresenter: TopOverlayPresenter
    private let mainWindow: UIWindow
    private let callController: CallController
    private let callQualityController: CallQualityController
    private var transitioningDelegate: CallQualityAnimator

    private var isCallQualityShown = false
    private var isCallTopOverlayShown = false
    private var novaTopOverlayConversationID: UUID?
    private weak var novaTopOverlayController: UIViewController?
    private(set) var scheduledPostCallAction: PostCallAction?
    private(set) weak var presentedDegradedAlert: UIAlertController?
    private weak var presentedActiveCallViewController: UIViewController?
    /// Verhindert, dass das Ersetzen eines Altanrufs sich selbst noch einmal anstößt.
    private var novaIsReplacingStaleCall = false
    /// Ein UIKit-Dismiss läuft. Ein zweites `dismiss` würde denselben Übergang erneut starten.
    private var novaDismissInFlight = false
    /// Animation des Ersetzens, das auf den laufenden Dismiss wartet. nil: keines.
    private var novaPendingReplaceAnimated: Bool?
    /// Dismiss eines fremden Blatts (Endbildschirm). Mehrere Abschlüsse präsentieren nur einmal.
    private var novaDismissPresent = NovaDismissPresentCoalescer()
    /// Herabgestufter Anruf wartet auf die Sicherheitsabfrage. Bis dahin keine Neuauswahl.
    private var novaSecurityDecisionPending = false

    init(
        mainWindow: UIWindow,
        userSession: UserSession,
        topOverlayPresenter: TopOverlayPresenter
    ) {
        self.mainWindow = mainWindow
        self.userSession = userSession
        self.topOverlayPresenter = topOverlayPresenter

        self.callController = CallController(userSession: userSession)
        callController.callConversationProvider = userSession as? CallConversationProvider

        self.callQualityController = CallQualityController(
            mainWindow: mainWindow,
            userSession: userSession,
            submitCallQualitySurvey: userSession.makeCallQualitySurveyUseCase()
        )
        self.transitioningDelegate = CallQualityAnimator()

        callController.router = self
        callQualityController.router = self
        (userSession as? ZMUserSession)?.novaVisibleCallUI = self
    }

    deinit {
        if let session = userSession as? ZMUserSession, session.novaVisibleCallUI === self {
            session.novaVisibleCallUI = nil
        }
    }

    // MARK: - Public Implementation

    func updateActiveCallPresentationState() {
        callController.updateActiveCallPresentationState()
    }

    func prepareForRootReplacement() {
        // Do not rely on dismiss completion during root swap
        presentedActiveCallViewController?.dismiss(animated: false)
        isPresentingActiveCall = false
        isActiveCallShown = false
        presentedActiveCallViewController = nil
        // Synchron abnehmen, damit Markierung und View-Controller zusammenpassen.
        novaHideCallTopOverlay(animated: false)
    }
}

// MARK: - ActiveCallRouterProtocol

extension ActiveCallRouter: ActiveCallRouterProtocol {

    // MARK: - ActiveCall

    private func isCallUIActuallyPresented() -> Bool {
        guard let presentedActiveCallViewController else { return false }
        if mainWindow.rootViewController?.presentedViewController === presentedActiveCallViewController {
            return true
        }
        return presentedActiveCallViewController.presentingViewController != nil
    }

    func presentActiveCall(for voiceChannel: VoiceChannel, animated: Bool) {
        // Die Sicherheitsabfrage bleibt, bis sie beantwortet ist. Eine Neuauswahl verdrängt sie nicht.
        if novaSecurityDecisionPending || presentedDegradedAlert != nil {
            return
        }
        // During account/rootViewController switches, the call screen can be dismissed by UIKit
        // while these flags still say it's shown/presenting. Reconcile with UIKit truth and reset
        // stale state so this presentation attempt is not blocked by outdated bookkeeping.
        if isActiveCallShown, !isCallUIActuallyPresented() {
            isActiveCallShown = false
            isPresentingActiveCall = false
            presentedActiveCallViewController = nil
        }
        // Hängender Altanruf (Build 33) liegt noch als Klingel-Blatt oben. `presentActiveCall` würde sonst
        // abbrechen, weil schon ein Blatt offen ist – der neue Anruf bliebe unsichtbar, das alte Blatt
        // würde ihn verdecken oder beim späteren Schließen mitnehmen. Nur dieser Altanruf wird ersetzt.
        // Laufende und frisch klingelnde Anrufe (nicht in der Menge) bleiben unverändert.
        if !novaIsReplacingStaleCall, novaPresentedCallIsStaleEnded(comparedTo: voiceChannel) {
            novaReplaceStaleCall(animated: animated)
            return
        }
        // Klingelndes 1:1 gegen ein anderes Blatt: laufende Unterhaltung behält ihr Blatt
        // (Balken + Klingeln). Ein nicht laufendes fremdes Blatt wird ersetzt.
        if !novaIsReplacingStaleCall {
            switch novaForeignSheetAction(for: voiceChannel) {
            case .keepAndUseBanner:
                return
            case .replace:
                novaReplaceStaleCall(animated: animated)
                return
            case .present:
                break
            }
        }
        guard
            !isPresentingActiveCall,
            !isActiveCallShown
        else {
            return
        }

        // NOTE: We resign first reponder for the input bar since it will attempt to restore
        // first responder when the call overlay is interactively dismissed but canceled.
        UIResponder.currentFirst?.resignFirstResponder()

        // Den Controller erst bauen, wenn das Blatt wirklich präsentiert wird. Ein schon
        // konstruierter Controller überlebte sonst das Auflegen während des Ausblendens.
        if mainWindow.rootViewController?.presentedViewController != nil {
            novaDismissPresentedThenPresentPriority(animated: animated)
            return
        }
        novaPresentBuiltCall(for: voiceChannel, animated: animated)
    }

    private func novaPresentBuiltCall(for voiceChannel: VoiceChannel, animated: Bool) {
        // 1:1-Audio und 1:1-Video bis zum Verbinden: Design D. Gruppen und laufendes Video: unteres Blatt.
        let activeCallViewController: UIViewController
        if voiceChannel.usesDesignDCallScreen {
            let callViewController = CallViewController(
                voiceChannel: voiceChannel,
                selfUser: userSession.selfUser,
                isOverlayEnabled: true,
                userSession: userSession
            )
            callViewController.delegate = callController
            activeCallViewController = callViewController
        } else {
            let bottomSheetActiveCallViewController = CallingBottomSheetViewController(
                voiceChannel: voiceChannel,
                userSession: userSession
            )
            bottomSheetActiveCallViewController.delegate = callController
            activeCallViewController = bottomSheetActiveCallViewController
        }

        let modalVC = ModalPresentationViewController(
            viewController: activeCallViewController,
            enableDismissOnPan: !CallingConfiguration.config.paginationEnabled
        )
        presentActiveCall(modalViewController: modalVC, animated: animated)
    }

    func dismissActiveCall(animated: Bool = true, completion: Completion? = nil) {
        // Ein zweites dismiss auf demselben Blatt startet den Übergang erneut.
        // Der laufende Abschluss entscheidet danach, was noch gezeigt wird.
        guard !novaDismissInFlight else { return }
        guard let presented = presentedActiveCallViewController else {
            completion?()
            novaReconcileAfterDismiss()
            return
        }
        // Der Sicherheitsdialog bleibt. Ihn mit dem Blatt zu schließen würde die Abfrage verwerfen.
        if novaModalStackContainsSecurityDialog(presented) {
            completion?()
            return
        }

        novaDismissInFlight = true
        novaDismissModalStack(of: presented, animated: animated, retriesLeft: 3, completion: completion)
    }

    /// Der Presenter nimmt den ganzen Stapel mit (Blatt und Schnellantwort). Der Status wechselt erst,
    /// wenn dieses Blatt nicht mehr hängt. Sonst bleibt der Dialog weg und das Klingel-Blatt liegt tot.
    private func novaDismissModalStack(
        of presented: UIViewController,
        animated: Bool,
        retriesLeft: Int,
        completion: Completion?
    ) {
        let host = presented.presentingViewController ?? presented
        host.dismiss(animated: animated) { [weak self, weak presented] in
            guard let self else {
                completion?()
                return
            }
            let attached = presented?.presentingViewController != nil
            if !NovaModalStackDismiss.didRemove(presentedStillAttached: attached) {
                if retriesLeft > 0, let presented {
                    self.novaDismissModalStack(
                        of: presented,
                        animated: false,
                        retriesLeft: retriesLeft - 1,
                        completion: completion
                    )
                    return
                }
                self.novaDismissInFlight = false
                completion?()
                return
            }
            self.novaDismissInFlight = false
            self.presentedActiveCallViewController = nil
            self.isActiveCallShown = false
            self.isPresentingActiveCall = false
            if let action = self.scheduledPostCallAction {
                action { completion?() }
            } else {
                completion?()
            }
            self.scheduledPostCallAction = nil
            self.novaReconcileAfterDismiss()
        }
    }

    func minimizeCall(animated: Bool = true, completion: Completion? = nil) {
        guard isActiveCallShown else {
            completion?()
            return
        }
        dismissActiveCall(animated: animated, completion: completion)
    }

    // MARK: - CallTopOverlay

    func showCallTopOverlay(for conversation: ZMConversation) {
        novaShowCallTopOverlay(for: conversation, animated: true)
    }

    private func novaShowCallTopOverlay(for conversation: ZMConversation, animated: Bool) {
        if isCallTopOverlayShown {
            if novaTopOverlayConversationID == conversation.remoteIdentifier {
                return
            }
            novaHideCallTopOverlay(animated: false)
        }
        let callTopOverlayController = CallTopOverlayController(conversation: conversation, userSession: userSession)
        callTopOverlayController.delegate = self
        topOverlayPresenter.presentTopOverlay(callTopOverlayController, animated: animated)
        isCallTopOverlayShown = true
        novaTopOverlayConversationID = conversation.remoteIdentifier
        novaTopOverlayController = callTopOverlayController
    }

    func hideCallTopOverlay() {
        novaHideCallTopOverlay(animated: true)
    }

    private func novaHideCallTopOverlay(animated: Bool) {
        topOverlayPresenter.dismissTopOverlay(animated: animated)
        isCallTopOverlayShown = false
        novaTopOverlayConversationID = nil
        novaTopOverlayController = nil
    }

    var novaTopOverlayIdentity: ObjectIdentifier? {
        novaTopOverlayController.map(ObjectIdentifier.init)
    }

    func novaHideTopOverlay(ifIdentity token: ObjectIdentifier?) {
        guard let token, let current = novaTopOverlayController else { return }
        guard ObjectIdentifier(current) == token else { return }
        novaHideCallTopOverlay(animated: true)
    }

    func novaKeepsForeignSheet(forRinging conversation: ZMConversation) -> Bool {
        guard let voiceChannel = conversation.voiceChannel else { return false }
        return novaForeignSheetAction(for: voiceChannel) == .keepAndUseBanner
    }

    /// Nur für ein Klingel-Blatt, das ein anderes sichtbares Blatt vorfindet.
    private func novaForeignSheetAction(for voiceChannel: VoiceChannel) -> NovaRingAgainstForeignSheet.Action {
        let sheetVisible = isActiveCallShown || isPresentingActiveCall
        let visible = sheetVisible ? novaPresentedCallConversation() : nil
        return NovaRingAgainstForeignSheet.action(
            incomingWantsSheet: NovaRingSheetRestore.forcesRingSheet(
                isOneOnOne: voiceChannel.conversation?.conversationType == .oneOnOne,
                state: voiceChannel.state,
                usesCallKit: SessionManager.shared?.callNotificationStyle == .callKit
            ),
            foreignSheetVisible: sheetVisible,
            visibleConversationID: visible?.remoteIdentifier,
            incomingConversationID: voiceChannel.conversation?.remoteIdentifier,
            visibleCallIsOngoing: NovaRingAgainstForeignSheet.callIsOngoing(visible?.voiceChannel?.state)
        )
    }

    // MARK: - Alerts

    func presentEndingSecurityDegradedAlert(
        for reason: CallDegradationReason,
        completion: @escaping (AlertChoice) -> Void
    ) {
        guard novaBeginSecurityAlert(completion: completion) else { return }

        executeOrSchedulePostCallAction { [weak self] postCallActionCompletion in
            let alert = switch reason {
            case let .degradedUser(user: user):
                UIAlertController.makeOutgoingDegradedProteusCall(
                    degradedUser: user?.value,
                    callEnded: true,
                    confirmationBlock: { continueDegradedCall in
                        self?.novaFinishSecurityDecision()
                        completion(continueDegradedCall ? .confirm : .cancel)
                        postCallActionCompletion()
                    }
                )
            case .invalidCertificate:
                UIAlertController.makeEndingDegradedMLSCall(cancelBlock: {
                    self?.novaFinishSecurityDecision()
                    completion(.ok)
                    postCallActionCompletion()
                })
            }

            self?.presentedDegradedAlert = alert

            self?.mainWindow.rootViewController?.present(alert, animated: true)
        }
    }

    func presentIncomingSecurityDegradedAlert(
        for reason: CallDegradationReason,
        completion: @escaping (AlertChoice) -> Void
    ) {
        guard novaBeginSecurityAlert(completion: completion) else { return }

        executeOrSchedulePostCallAction { [weak self] postCallActionCompletion in
            let alert = switch reason {
            case let .degradedUser(user: user):
                UIAlertController.makeIncomingDegradedProteusCall(
                    degradedUser: user?.value,
                    callEnded: false,
                    confirmationBlock: { continueDegradedCall in
                        self?.novaFinishSecurityDecision()
                        completion(continueDegradedCall ? .confirm : .cancel)
                        postCallActionCompletion()
                    }
                )
            case .invalidCertificate:
                UIAlertController.makeIncomingDegradedMLSCall(confirmationBlock: { answerDegradedCall in
                    self?.novaFinishSecurityDecision()
                    completion(answerDegradedCall ? .confirm : .cancel)
                    postCallActionCompletion()
                })
            }

            self?.presentedDegradedAlert = alert

            self?.mainWindow.rootViewController?.present(alert, animated: true)
        }
    }

    func dismissSecurityDegradedAlertIfNeeded() {
        // Sicherheitsdialoge schließt nur die Antwort, nie ein Zustandswechsel.
    }

    /// true, wenn diese Abfrage vorgemerkt ist. Sonst ist schon eine offen oder es gibt kein Fenster.
    private func novaBeginSecurityAlert(completion: @escaping (AlertChoice) -> Void) -> Bool {
        guard presentedDegradedAlert == nil, !novaSecurityDecisionPending else {
            completion(.alreadyPresented)
            return false
        }
        guard mainWindow.rootViewController != nil else {
            novaSecurityDecisionPending = false
            completion(.cancel)
            return false
        }
        novaSecurityDecisionPending = true
        return true
    }

    /// Die Antwort steht. Erst danach darf eine andere Fläche gewählt werden.
    private func novaFinishSecurityDecision() {
        novaSecurityDecisionPending = false
        presentedDegradedAlert = nil
        DispatchQueue.main.async { [weak self] in
            self?.novaReconcileAfterDismiss()
        }
    }

    func presentUnsupportedVersionAlert() {
        executeOrSchedulePostCallAction { [weak self] completion in
            let alert = UIAlertController.unsupportedVersionAlert
            self?.mainWindow.rootViewController?.present(alert, animated: true) {
                completion()
            }
        }
    }

    // MARK: - Private Navigation Helpers

    /// Fremdes Blatt (Endbildschirm) weg, danach aus dem aktuellen Prioritätsanruf neu entscheiden.
    /// Liegt schon ein Übergang, kommt kein zweiter Abschluss dazu.
    private func novaDismissPresentedThenPresentPriority(animated: Bool) {
        guard novaDismissPresent.begin() else { return }
        guard let presented = mainWindow.rootViewController?.presentedViewController else {
            novaDismissPresent.end()
            novaPresentPriorityCallIfNothingElseIsPresented(animated: animated)
            return
        }
        if !NovaSecurityPresentation.mayAutoDismiss(
            isSecurityDialog: novaModalStackContainsSecurityDialog(presented)
        ) {
            novaDismissPresent.end()
            return
        }
        let followUp = { [weak self] in
            guard let self else { return }
            self.novaDismissPresent.end()
            self.novaPresentPriorityCallIfNothingElseIsPresented(animated: animated)
        }
        // Der Endbildschirm schließt sich selbst. Timer und dieser Übergang teilen sich den einen Dismiss.
        if let ended = novaFindEndScreen(in: presented) {
            ended.novaCancelFollowUp()
            ended.novaAttachDismiss(followUp)
            ended.novaRequestDismissFromOwner(animated: animated)
            return
        }
        let host = presented.presentingViewController ?? presented
        host.dismiss(animated: animated, completion: followUp)
    }

    /// Im Abschluss den Prioritätsanruf neu lesen. Nur zeigen, wenn er noch eingehend, ausgehend
    /// oder laufend ist und kein anderes Blatt präsentiert wird.
    private func novaPresentPriorityCallIfNothingElseIsPresented(animated: Bool) {
        guard !isPresentingActiveCall, !isActiveCallShown else { return }
        guard let conversation = (userSession as? CallConversationProvider)?.priorityCallConversation,
              let channel = conversation.voiceChannel else {
            callController.novaReconcileSurfacesAfterDismiss()
            return
        }
        let anotherSheet = mainWindow.rootViewController?.presentedViewController != nil
        guard NovaCallSurfaceGate.mayPresentCallSheet(
            state: channel.state,
            anotherSheetIsPresented: anotherSheet
        ) else {
            // Kein laufender Anruf mehr: der abgebrochene Endbildschirm zeigt sonst keinen Nachfolger.
            if !anotherSheet {
                callController.novaReconcileSurfacesAfterDismiss()
            }
            return
        }
        novaShowCallTopOverlay(for: conversation, animated: false)
        mainWindow.layoutIfNeeded()
        novaPresentBuiltCall(for: channel, animated: animated)
    }

    /// Sichtbares Blatt gehört zu einem Anruf, den Build 33 gerade als hängend beendet hat, und nicht zum
    /// Anruf, der jetzt gezeigt werden soll. Die Markierung hängt an der beendeten Instanz, nicht an der
    /// Unterhaltung: das Blatt hat nach dem Aufräumen keine Startzeit mehr, die Menge allein reicht.
    private func novaPresentedCallIsStaleEnded(comparedTo voiceChannel: VoiceChannel) -> Bool {
        guard isActiveCallShown || isPresentingActiveCall else { return false }
        guard let shownId = novaPresentedCallConversation()?.avsIdentifier,
              shownId != voiceChannel.conversation?.avsIdentifier,
              let callCenter = (userSession as? ZMUserSession)?.callCenter,
              callCenter.novaHasStaleEndedCall(shownId)
        else { return false }
        return true
    }

    private func novaFindEndScreen(in controller: UIViewController) -> NovaCallEndedViewController? {
        if let ended = controller as? NovaCallEndedViewController {
            return ended
        }
        for child in controller.children {
            if let found = novaFindEndScreen(in: child) {
                return found
            }
        }
        return nil
    }

    private func novaModalStackContainsSecurityDialog(_ controller: UIViewController) -> Bool {
        guard let alert = presentedDegradedAlert else { return false }
        if controller === alert { return true }
        var current: UIViewController? = controller
        while let presented = current?.presentedViewController {
            if presented === alert { return true }
            current = presented
        }
        return false
    }

    private func novaPresentedCallConversation() -> ZMConversation? {
        guard let presented = presentedActiveCallViewController else { return nil }
        func find(in controller: UIViewController) -> ZMConversation? {
            if let call = controller as? CallViewController {
                return call.conversation
            }
            for child in controller.children {
                if let found = find(in: child) {
                    return found
                }
            }
            return nil
        }
        return find(in: presented)
    }

    /// Altes Blatt weg, danach den Anruf, der dann noch Priorität hat und läuft.
    /// Blatt und Balken ohne Animation, damit das Ausblenden des alten Balkens den neuen nicht wieder entfernt
    /// und die Banner-Unterdrückung nicht auf einen noch fehlenden Balken zeigt.
    private func novaReplaceStaleCall(animated: Bool) {
        guard novaPendingReplaceAnimated == nil, !novaIsReplacingStaleCall else { return }
        novaIsReplacingStaleCall = true
        novaPendingReplaceAnimated = animated
        novaHideCallTopOverlay(animated: false)
        dismissActiveCall(animated: false) { [weak self] in
            self?.novaFinishReplace()
        }
    }

    /// Im Abschluss den Prioritätsanruf neu lesen. Legt er während des Übergangs auf oder ist ein anderer
    /// Anruf vorgerückt, wird nur dieser gezeigt — und nur, solange er noch läuft und kein Blatt liegt.
    private func novaFinishReplace() {
        guard novaIsReplacingStaleCall || novaPendingReplaceAnimated != nil else { return }
        novaIsReplacingStaleCall = false
        let animated = novaPendingReplaceAnimated ?? true
        novaPendingReplaceAnimated = nil
        novaPresentPriorityCallIfNothingElseIsPresented(animated: animated)
    }

    private func novaRunPendingReplaceIfNeeded() {
        guard novaIsReplacingStaleCall else { return }
        novaFinishReplace()
    }

    /// Nach jedem Dismiss den Prioritätsanruf neu lesen. Blatt und Balken folgen ihm.
    /// Solange die Sicherheitsabfrage offen ist, bleibt diese Wahl aus.
    private func novaReconcileAfterDismiss() {
        guard NovaSecurityPresentation.mayReselect(securityDecisionPending: novaSecurityDecisionPending) else { return }
        novaRunPendingReplaceIfNeeded()
        callController.novaReconcileSurfacesAfterDismiss()
    }

    private func presentActiveCall(modalViewController: ModalPresentationViewController, animated: Bool) {
        isPresentingActiveCall = true
        presentedActiveCallViewController = modalViewController
        mainWindow.rootViewController?.present(modalViewController, animated: animated) { [weak self] in
            self?.isActiveCallShown = true
        }
    }

    // MARK: - Helpers

    func executeOrSchedulePostCallAction(_ action: @escaping PostCallAction) {
        if !isActiveCallShown {
            action {}
        } else {
            scheduledPostCallAction = action
        }
    }
}

// MARK: - NovaVisibleCallUISource

extension ActiveCallRouter: NovaVisibleCallUISource {

    func novaIsCallUIVisible(forConversation remoteIdentifier: UUID) -> Bool {
        let presented = presentedActiveCallViewController
        let transition = novaDismissInFlight
            || novaDismissPresent.inFlight
            || isPresentingActiveCall
            || presented?.isBeingPresented == true
            || presented?.isBeingDismissed == true
        return NovaCallUIVisibility.suppressesIncomingNotification(
            matchesConversation: isCallUIActuallyPresented()
                && novaPresentedCallConversation()?.remoteIdentifier == remoteIdentifier,
            viewInWindow: presented?.viewIfLoaded?.window != nil,
            isBeingDismissed: presented?.isBeingDismissed == true,
            isIncomingRinging: novaPresentedCallIsIncomingRinging(),
            coveredByModal: presented.map(novaControllerHasPresentedContent) ?? false,
            appIsForeground: UIApplication.shared.applicationState == .active,
            transitionInProgress: transition
        )
    }

    private func novaPresentedCallIsIncomingRinging() -> Bool {
        guard let state = novaPresentedCallConversation()?.voiceChannel?.state else { return false }
        if case .incoming(_, true, _) = state { return true }
        return false
    }

    private func novaControllerHasPresentedContent(_ controller: UIViewController) -> Bool {
        if controller.presentedViewController != nil { return true }
        return controller.children.contains(where: novaControllerHasPresentedContent)
    }

}

// MARK: - CallQualityRouterProtocol

extension ActiveCallRouter: CallQualityRouterProtocol {

    func presentCallQualitySurvey(with callDuration: TimeInterval) {
        let qualityController = buildCallQualitySurvey(with: callDuration)

        executeOrSchedulePostCallAction { [weak self] completion in
            self?.mainWindow.rootViewController?.present(qualityController, animated: true) { [weak self] in
                self?.isCallQualityShown = true
                completion()
            }
        }
    }

    func dismissCallQualitySurvey(completion: Completion? = nil) {
        guard isCallQualityShown else { return }
        mainWindow.rootViewController?.dismiss(animated: true) { [weak self] in
            self?.isCallQualityShown = false
            completion?()
        }
    }

    func presentCallFailureDebugAlert(mainWindow: UIWindow) {
        let presentingViewController = mainWindow.rootViewController!

        let logsMessage =
            "The call failed. Sending the debug logs can help us troubleshoot the issue and improve the overall app experience."
        let popoverPresentationConfiguration = PopoverPresentationControllerConfiguration.sourceView(
            sourceView: presentingViewController.view,
            sourceRect: .init(
                origin: presentingViewController.view.safeAreaLayoutGuide.layoutFrame.origin,
                size: .zero
            )
        )
        executeOrSchedulePostCallAction { completion in
            DebugAlert.showSendLogsMessage(
                message: logsMessage,
                presentingViewController: presentingViewController,
                fallbackActivityPopoverConfiguration: popoverPresentationConfiguration
            )
            completion()
        }
    }

    func presentCallQualityRejection(mainWindow: UIWindow) {
        let presentingViewController = mainWindow.rootViewController!

        let logsMessage =
            "Sending the debug logs can help us improve the quality of calls and the overall app experience."
        let popoverPresentationConfiguration = PopoverPresentationControllerConfiguration.sourceView(
            sourceView: presentingViewController.view,
            sourceRect: .init(
                origin: presentingViewController.view.safeAreaLayoutGuide.layoutFrame.origin,
                size: .zero
            )
        )
        executeOrSchedulePostCallAction { completion in
            DebugAlert.showSendLogsMessage(
                message: logsMessage,
                presentingViewController: presentingViewController,
                fallbackActivityPopoverConfiguration: popoverPresentationConfiguration
            )
            completion()
        }
    }

    private func buildCallQualitySurvey(with callDuration: TimeInterval) -> CallQualityViewController {
        let questionLabelText = L10n.Localizable.Calling.QualitySurvey.question
        let qualityController = CallQualityViewController(
            questionLabelText: questionLabelText,
            callDuration: callDuration
        )
        qualityController.delegate = callQualityController

        qualityController.modalPresentationCapturesStatusBarAppearance = true
        qualityController.modalPresentationStyle = .overFullScreen
        qualityController.transitioningDelegate = transitioningDelegate
        return qualityController
    }
}

// MARK: - CallTopOverlayControllerDelegate

extension ActiveCallRouter: CallTopOverlayControllerDelegate {
    func voiceChannelTopOverlayWantsToRestoreCall(voiceChannel: VoiceChannel?) {
        guard let voiceChannel else { return }
        // Die Sicherheitsabfrage bleibt. Der angeforderte Kanal wartet auf ihre Antwort.
        if novaSecurityDecisionPending || presentedDegradedAlert != nil {
            return
        }
        let capturedID = voiceChannel.conversation?.remoteIdentifier
        let presentIfStillValid = { [weak self] in
            guard let self else { return }
            guard NovaRequestedCallRestore.stillValid(
                capturedConversationID: capturedID,
                currentConversationID: voiceChannel.conversation?.remoteIdentifier,
                state: voiceChannel.state
            ) else { return }
            self.isActiveCallShown = false
            self.presentActiveCall(for: voiceChannel, animated: true)
        }
        guard let presented = mainWindow.rootViewController?.presentedViewController else {
            presentIfStillValid()
            return
        }
        if !NovaSecurityPresentation.mayAutoDismiss(
            isSecurityDialog: novaModalStackContainsSecurityDialog(presented)
        ) {
            return
        }
        // Nicht den Prioritätsanruf nehmen: auf CallKit fehlt das Klingeln dort, und der Balken
        // hat genau diesen Kanal verlangt. Nach dem Dismiss muss er noch derselbe laufende Anruf sein.
        if let ended = novaFindEndScreen(in: presented) {
            ended.novaCancelFollowUp()
            ended.novaAttachDismiss(presentIfStillValid)
            ended.novaRequestDismissFromOwner(animated: true)
            return
        }
        let host = presented.presentingViewController ?? presented
        host.dismiss(animated: true, completion: presentIfStillValid)
    }
}
