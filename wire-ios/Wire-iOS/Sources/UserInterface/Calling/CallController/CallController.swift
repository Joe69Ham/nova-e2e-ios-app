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
    /// Beginn der Sprechzeit (erstes `.established`), für „Anruf beendet · mm:ss“.
    private var novaEstablished = [UUID: Date]()
    /// Ob der Anruf lokal klingelte, die Anruf-UI ihn gezeigt hätte, und ob er angenommen oder abgelehnt wurde.
    private var novaEndTracker = NovaCallEndTracker()
    /// Verpasste Anrufe, die noch nicht gezeigt wurden. Pro Instanz ein Eintrag.
    private var novaMissedQueue = NovaMissedCallQueue()
    private var novaMissedContext: [NovaMissedIdentity: (ZMConversation, UserType)] = [:]
    /// Zustandsende und AVS-`missed` derselben Anrufinstanz.
    private var novaMissedDedup = NovaMissedDedup()
    /// Bei `.mediaStopped` eingeplanter Endbildschirm. `.answeredElsewhere` widerruft ihn.
    private var novaEndScreens = NovaProvisionalEndScreen()
    /// Schon sichtbarer Endbildschirm dieses Tickets. Ein Widerruf schließt genau ihn.
    private weak var novaVisibleEndedScreen: NovaCallEndedViewController?
    /// Ein Präsentationsversuch für „Verpasst“ läuft (einschließlich der Wiederholungen).
    private var novaMissedShowInFlight = false
    /// Verwirft eine verspätete Present-Completion, wenn der Versuch schon als gescheitert gilt.
    private var novaEndPresentToken = 0
    private var novaObservesBecomeActive = false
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
        if let session = userSession as? ZMUserSession {
            observerTokens.append(
                WireCallCenterV3.addMissedCallObserver(observer: self, userSession: session)
            )
        }
    }

    /// Nova E2E (Ergänzung 8): Wartet der Ladebildschirm auf einen Anruf aus der Mitteilung? Nur auf dem Main-Thread
    /// lesen (kein Absturz durch assumeIsolated außerhalb des MainActor, Codex 30.11.).
    private var novaWaitingForCall: Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { NovaLoader.isWaitingForCall }
    }

    private func presentOrMinimizeActiveCall(for conversation: ZMConversation) {
        // Klingeln in 1:1 (In-App) ist das Blatt, auch nach Wegwischen. Laufende Anrufe bleiben minimierbar.
        // Liegt schon das Blatt einer laufenden anderen Unterhaltung, bleibt es. Dieser Anruf klingelt
        // über den Balken (oben schon gezeigt) und über System- oder In-App-Klingeln. Nicht minimieren:
        // das würde das fremde Blatt schließen.
        if router?.novaKeepsForeignSheet(forRinging: conversation) == true {
            WireLogger.calling.info("nova ring: laufendes fremdes Blatt bleibt, Klingeln über Balken")
            return
        }
        switch novaSurface(for: conversation, minimized: conversation == minimizedCall) {
        case .bar:
            minimizeCall()
        case .sheet:
            presentCall(in: conversation)
        }
    }

    /// Blatt oder nur Balken. `waitingForCall` holt auch einen laufenden Anruf nach vorn (Ergänzung 8).
    private func novaSurface(for conversation: ZMConversation, minimized: Bool) -> NovaRingSheetRestore.Surface {
        NovaRingSheetRestore.surface(
            isOneOnOne: conversation.conversationType == .oneOnOne,
            state: conversation.voiceChannel?.state,
            usesCallKit: SessionManager.shared?.callNotificationStyle == .callKit,
            isMinimized: minimized,
            waitingForCall: novaWaitingForCall
        )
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
        let bar = router?.novaTopOverlayIdentity
        hideCallTopOverlay()
        // Schon hier leeren: ein zweites dismiss während eines Übergangs ruft den Abschluss nicht auf.
        minimizedCall = nil
        router?.dismissActiveCall(animated: true, completion: { [weak self] in
            // Nur den Balken dieses Abschlusses. Ein inzwischen gezeigter Balken bleibt.
            self?.router?.novaHideTopOverlay(ifIdentity: bar)
        })
    }

    /// Nach dem Dismiss den aktuellen Prioritätsanruf lesen und Blatt und Balken dazu stellen.
    /// Ein minimierter laufender Anruf behält den Balken. Klingeln in 1:1 (In-App) holt das Blatt zurück.
    func novaReconcileSurfacesAfterDismiss() {
        guard let priority = priorityCallConversation, novaCallIsRunning(priority) else {
            if !novaEndScreens.hasPending {
                novaPresentOldestMissed()
            }
            return
        }
        showCallTopOverlay(for: priority)
        if router?.novaKeepsForeignSheet(forRinging: priority) == true {
            return
        }
        let minimized = minimizedCall?.remoteIdentifier == priority.remoteIdentifier
        guard novaSurface(for: priority, minimized: minimized) == .sheet else { return }
        presentCall(in: priority)
    }

    private func novaCallIsRunning(_ conversation: ZMConversation) -> Bool {
        switch conversation.voiceChannel?.state {
        case .incoming, .outgoing, .answered, .established, .establishedDataChannel:
            true
        default:
            false
        }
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
        if case .incoming(_, true, _) = callState {
            // Auch CallKit-Klingeln, das im Prioritätsanruf fehlt, schließt den sichtbaren Endbildschirm.
            novaVisibleEndedScreen?.novaCloseForIncomingRing()
        }
        novaHandleCallEnd(
            callState: callState,
            conversation: conversation,
            caller: caller,
            previousCallState: previousCallState
        )
        presentSecurityDegradedAlertIfNecessary(for: conversation, callState: callState) { continueCall in
            if continueCall {
                self.updateActiveCallPresentationState()
            }
        }
    }

    /// Nova E2E (Variante D · Halo+Orbit, Joe 01.12.2026): nach einem 1:1-Anruf „Anruf beendet“ (2,5 s) bzw. nach einem
    /// nicht angenommenen eingehenden Anruf „Verpasster Anruf“ (bleibt stehen). Nur bei aktiver App, nie in Gruppen.
    private func novaHandleCallEnd(
        callState: CallState,
        conversation: ZMConversation,
        caller: UserType,
        previousCallState: CallState?
    ) {
        guard let id = conversation.remoteIdentifier else { return }
        novaEndTracker.note(
            state: callState,
            previous: previousCallState,
            conversationID: id,
            accountShowsInAppRing: novaAccountDidRing(for: conversation, caller: caller),
            startedAt: novaCurrentCallStartedAt(for: conversation)
        )
        if let startedAt = novaEndTracker.startedAt(for: id) {
            novaMissedDedup.noteInstance(conversationID: id, startedAt: startedAt)
        }
        switch callState {
        case .answered, .established, .establishedDataChannel:
            // Grok R3 HOCH 1: eigene Startzeit (Wires callStartDate behält den Start des vorigen Gesprächs).
            // Grok R3 MITTEL 4: auch „angenommen, noch verbindend“ zählt als begonnen.
            if novaCallStart[id] == nil { novaCallStart[id] = Date() }
            if case .established = callState, novaEstablished[id] == nil { novaEstablished[id] = Date() }
        default:
            break
        }
        // Nachtest 02.12. (Mitte: 3 s bis „Anruf beendet“): Bei einem angenommenen Anruf ist „Medien gestoppt“ schon das
        // Ende – nicht erst auf „terminating“ warten (kommt erst nach AVS' Aufräumen). Nur einmal (zweite Meldung leer).
        // Ein nicht angenommener Anruf merkt sich das Klingeln und wartet auf `.terminating`
        // (Folge `.incoming → .mediaStopped → .terminating`).
        var reason: CallClosedReason = .normal
        switch callState {
        case .mediaStopped where novaCallStart[id] != nil:
            break
        case let .terminating(closedReason):
            reason = closedReason
            if closedReason == .answeredElsewhere {
                novaEndScreens.revoke(conversationID: id)
                if NovaCallSurfaceGate.shouldCloseVisibleEndScreen(
                    visibleConversationID: novaVisibleEndedScreen?.novaRemoteConversationID,
                    eventConversationID: id,
                    reason: closedReason
                ) {
                    novaVisibleEndedScreen?.novaCloseAnsweredElsewhere()
                }
            }
        case .mediaStopped:
            return
        default:
            return
        }
        // Build 33 beendet hängende, nie verbundene 1:1-Anrufe, wenn ein neuer kommt. Deren Endbildschirm
        // („Verpasst“ / „Anruf beendet“) darf nicht über dem neuen Klingel-Blatt erscheinen. Normale Anrufe
        // stehen nicht in dieser Menge und laufen unverändert weiter.
        if novaStaleEndSuppressed(conversation) {
            let startedAt = novaEndTracker.startedAt(for: id)
            novaNoteCallEndClassified(id)
            novaCallStart[id] = nil
            novaEstablished[id] = nil
            novaEndTracker.clear(id)
            // Nur den Eintrag dieser Instanz. Ein späteres missed derselben Unterhaltung bleibt.
            novaMissedQueue.remove(conversationID: id, startedAt: startedAt, avsTimestamp: nil)
            novaMissedContext = novaMissedContext.filter {
                !($0.key.conversationID == id && $0.key.startedAt == startedAt && $0.key.avsTimestamp == nil)
            }
            WireLogger.calling.info("nova end screen: skipped, stale unconnected call")
            return
        }
        let wasAnswered = novaCallStart.removeValue(forKey: id) != nil
        let talkStart = novaEstablished.removeValue(forKey: id)
        guard conversation.conversationType == .oneOnOne,
              let user = conversation.connectedUser else {
            novaNoteCallEndClassified(id)
            novaEndTracker.clear(id)
            return
        }
        let remoteDeclined = novaRemoteDecline(for: conversation)
        guard UIApplication.shared.applicationState == .active else {
            // Verpasst im Hintergrund merken und beim Zurückkehren zeigen, solange der Eintrag frisch ist.
            // Eine Ablehnung zeigt hier keinen Bildschirm, wie „Keine Antwort“, und legt keinen Verpasst-Eintrag an.
            if !wasAnswered, !remoteDeclined, novaEndTracker.isMissed(conversationID: id, reason: reason) {
                let startedAt = novaEndTracker.startedAt(for: id)
                novaEndTracker.clear(id)
                novaEnqueueMissed(conversation: conversation, user: user, at: Date(), startedAt: startedAt, avsTimestamp: nil)
            } else {
                novaNoteCallEndClassified(id)
                novaEndTracker.clear(id)
            }
            return
        }
        // Anruftest 02.12.: beim Ende kommt `previousCallState` nicht verlässlich als „verbunden“ an (kein Endbildschirm).
        // Wie Wires CallQualityController: verbunden gewesen = Startzeit gemerkt.
        // Die Dauer steht schon bei `.mediaStopped`. Folgt `.answeredElsewhere`, wird der Bildschirm widerrufen.
        // Die Gegenseite hat abgelehnt: das gewinnt vor „Verpasst“ und „Keine Antwort“. Angenommen bleibt „Anruf beendet“.
        let kind: NovaCallEndedViewController.Kind
        switch NovaCallEndTracker.oneToOneEndKind(
            wasAnswered: wasAnswered,
            remoteDeclined: remoteDeclined,
            isMissed: novaEndTracker.isMissed(conversationID: id, reason: reason),
            isNoAnswer: novaEndTracker.isNoAnswer(conversationID: id, reason: reason)
        ) {
        case .ended:
            novaNoteCallEndClassified(id)
            novaEndTracker.clear(id)
            guard reason != .answeredElsewhere else { return }
            kind = .ended(duration: talkStart.map { Date().timeIntervalSince($0) })
        case .missed:
            // Nur wirklich verpasst: es klingelte, die Anruf-UI hätte es gezeigt (nicht stumm; CallKit zählt als Klingeln),
            // nicht selbst abgelehnt, nicht anderswo angenommen. Gilt auch, wenn vorher `.mediaStopped` kam.
            let startedAt = novaEndTracker.startedAt(for: id)
            novaEndTracker.clear(id)
            novaEnqueueMissed(conversation: conversation, user: user, at: Date(), startedAt: startedAt, avsTimestamp: nil)
            return
        case .noAnswer:
            novaNoteCallEndClassified(id)
            novaEndTracker.clear(id)
            kind = .noAnswer
        case .declined:
            novaNoteCallEndClassified(id)
            novaEndTracker.clear(id)
            kind = .declined
        case .none:
            novaNoteCallEndClassified(id)
            novaEndTracker.clear(id)
            WireLogger.calling.info("nova end screen: no start, previous=\(String(describing: previousCallState))")
            return
        }
        let ticket = novaEndScreens.schedule(conversationID: id)
        novaPresentEndScreen(conversation: conversation, user: user, kind: kind, attempt: 0, endTicket: ticket)
    }

    /// Einmalig der Grund „abgelehnt“, gesetzt bevor AVS aufräumt. Das Senden hängt nicht an diesem Blatt.
    private func novaRemoteDecline(for conversation: ZMConversation) -> Bool {
        guard let avsId = conversation.avsIdentifier,
              let callCenter = (userSession as? ZMUserSession)?.callCenter
        else { return false }
        return callCenter.novaConsumeRemoteDecline(for: avsId)
    }

    private func novaCurrentCallStartedAt(for conversation: ZMConversation) -> Date? {
        guard let avsId = conversation.avsIdentifier,
              let callCenter = (userSession as? ZMUserSession)?.callCenter
        else { return nil }
        return callCenter.novaCreatedAt(for: avsId)
    }

    /// Hat dieser Account den Anruf wirklich gemeldet? Nicht stumm. CallKit zählt, außer es überspringt
    /// die Meldung (Unterhaltung muss noch vom Backend, oder der Anrufer ist kein Nutzer). Dieselben
    /// Kriterien wie `CallKitManager`, ohne die Datei zu ändern.
    private func novaAccountDidRing(for conversation: ZMConversation, caller: UserType) -> Bool {
        NovaCallRingEvidence.didRing(
            shouldRing: true,
            callerIsUser: caller is ZMUser,
            isMuted: conversation.mutedMessageTypesIncludingAvailability != .none,
            needsBackendUpdate: conversation.needsToBeUpdatedFromBackend,
            usesCallKit: SessionManager.shared?.callNotificationStyle == .callKit
        )
    }

    /// Automatisch beendete Instanz (Build 33). Mehrere End-Meldungen derselben Startzeit bleiben stumm.
    /// Ein späteres reines `missed` trägt diese Startzeit nicht und wird nicht verschluckt.
    private func novaStaleEndSuppressed(
        _ conversation: ZMConversation,
        missedAVSTimestamp: Date? = nil
    ) -> Bool {
        guard let avsId = conversation.avsIdentifier,
              let id = conversation.remoteIdentifier,
              let callCenter = (userSession as? ZMUserSession)?.callCenter
        else { return false }
        return callCenter.novaShouldSuppressCallEndScreen(
            for: avsId,
            instanceStartedAt: novaEndTracker.startedAt(for: id),
            missedAVSTimestamp: missedAVSTimestamp
        )
    }

    /// Klingelt irgendwo ein Anruf, auch über CallKit (der im Prioritätsanruf fehlt)?
    private func novaHasIncomingRing() -> Bool {
        guard let session = userSession as? ZMUserSession,
              let callCenter = session.callCenter else { return false }
        let ringing = callCenter.nonIdleCallConversations(in: session).contains { conversation in
            if case .incoming(_, true, _) = conversation.voiceChannel?.state { return true }
            return false
        }
        return NovaCallSurfaceGate.endScreenYieldsToIncomingRing(hasIncomingRing: ringing)
    }

    /// Verpasster Anruf, während die App nicht aktiv war → beim nächsten Aktivwerden zeigen.
    private func novaObserveBecomeActive() {
        guard !novaObservesBecomeActive else { return }
        novaObservesBecomeActive = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(novaAppDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func novaAppDidBecomeActive() {
        NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        novaObservesBecomeActive = false
        novaMissedShowInFlight = false
        novaPresentOldestMissed()
    }

    /// Diese Anrufinstanz ist eingeordnet. Ein späteres AVS-`missed` derselben Instanz öffnet keinen zweiten Bildschirm.
    private func novaNoteCallEndClassified(_ id: UUID) {
        novaMissedDedup.cover(conversationID: id, startedAt: novaEndTracker.startedAt(for: id))
    }

    /// Abgelaufene Warteschlangen-Einträge und ihr Kontext, dazu alte Dedup-Daten.
    private func novaForgetExpiredMissed(now: Date = Date()) {
        let dropped = novaMissedQueue.prune(now: now)
        if !dropped.isEmpty {
            novaMissedContext = novaMissedContext.filter { !dropped.contains($0.key.conversationID) }
        }
        novaMissedDedup.prune(now: now)
    }

    private func novaEnqueueMissed(
        conversation: ZMConversation,
        user: UserType,
        at: Date,
        startedAt: Date?,
        avsTimestamp: Date?
    ) {
        novaForgetExpiredMissed()
        guard let id = conversation.remoteIdentifier else { return }
        let identity = NovaMissedIdentity(
            conversationID: id,
            startedAt: startedAt,
            avsTimestamp: avsTimestamp
        )
        guard !novaMissedDedup.isDuplicateAVSMissed(
            conversationID: id,
            avsTimestamp: avsTimestamp ?? at,
            startedAt: startedAt
        ) else { return }
        let alreadyQueued = novaMissedQueue.items.contains { $0.identity == identity }
        novaMissedQueue.enqueue(
            conversationID: id,
            startedAt: startedAt,
            avsTimestamp: avsTimestamp,
            at: at,
            now: Date()
        )
        let queued = novaMissedQueue.items.contains { $0.identity == identity }
        guard queued, !alreadyQueued else { return }
        if startedAt != nil {
            novaMissedDedup.cover(conversationID: id, startedAt: startedAt)
        } else if let avsTimestamp {
            novaMissedDedup.coverAVSMissed(conversationID: id, avsTimestamp: avsTimestamp)
        }
        novaMissedContext[identity] = (conversation, user)
        if UIApplication.shared.applicationState == .active {
            novaPresentOldestMissed()
        } else {
            novaObserveBecomeActive()
        }
    }

    private func novaPresentOldestMissed() {
        novaForgetExpiredMissed()
        guard !novaMissedShowInFlight else { return }
        guard UIApplication.shared.applicationState == .active else {
            novaObserveBecomeActive()
            return
        }
        let now = Date()
        guard let item = novaMissedQueue.peekFresh(now: now) else { return }
        guard let context = novaMissedContext[item.identity] else {
            novaMissedQueue.remove(
                conversationID: item.conversationID,
                startedAt: item.startedAt,
                avsTimestamp: item.avsTimestamp
            )
            novaPresentOldestMissed()
            return
        }
        novaMissedShowInFlight = true
        novaPresentEndScreen(
            conversation: context.0,
            user: context.1,
            kind: .missed(at: item.at),
            attempt: 0,
            missedStartedAt: item.startedAt,
            missedAVSTimestamp: item.avsTimestamp
        )
    }

    /// Eintrag erst entfernen, wenn die Anzeige bestätigt ist. Sonst nur das Ticket freigeben.
    private func novaFinishMissedAttempt(
        showing conversationID: UUID?,
        startedAt: Date?,
        avsTimestamp: Date?,
        continueQueue: Bool
    ) {
        novaMissedShowInFlight = false
        if let conversationID {
            let identity = NovaMissedIdentity(
                conversationID: conversationID,
                startedAt: startedAt,
                avsTimestamp: avsTimestamp
            )
            novaMissedQueue.remove(
                conversationID: conversationID,
                startedAt: startedAt,
                avsTimestamp: avsTimestamp
            )
            novaMissedContext[identity] = nil
        }
        if continueQueue {
            novaPresentOldestMissed()
        }
    }

    /// Abbruch: Ticket loslassen, „Verpasst“-Eintrag behalten, Versuch freigeben.
    private func novaYieldEndScreen(endTicket: NovaProvisionalEndScreen.Ticket?, missedID: UUID?) {
        if let endTicket {
            novaEndScreens.abandon(endTicket)
        }
        if missedID != nil {
            novaMissedShowInFlight = false
        }
    }

    /// Grok HOCH 1: erst zeigen, wenn der Anrufbildschirm wirklich weg ist (sonst verschwindet der Endbildschirm mit ihm);
    /// nicht bei einem neuen Anruf, nicht doppelt, nur bei aktiver App.
    private func novaPresentEndScreen(
        conversation: ZMConversation,
        user: UserType,
        kind: NovaCallEndedViewController.Kind,
        attempt: Int,
        endTicket: NovaProvisionalEndScreen.Ticket? = nil,
        missedStartedAt: Date? = nil,
        missedAVSTimestamp: Date? = nil
    ) {
        // Erster Blick sofort, danach alle 0,05 s. Wartegrenze bleibt ~10 s bzw. ~60 s bei einem Dialog.
        let missedID: UUID? = {
            if case .missed = kind { return conversation.remoteIdentifier }
            return nil
        }()
        if attempt == 0 {
            WireLogger.calling.info("nova end screen: detected t=\(NovaEndScreenSchedule.timestamp())")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + NovaEndScreenSchedule.delay(beforeAttempt: attempt)) { [weak self] in
            guard let self else { return }
            if let endTicket, !novaEndScreens.isStillScheduled(endTicket) {
                novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                WireLogger.calling.info("nova end screen: revoked, answered elsewhere")
                return
            }
            if novaHasIncomingRing() {
                WireLogger.calling.info("nova end screen: skipped, incoming ring")
                novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                return
            }
            // Gerätetest 02.12.: nach eigenem Auflegen bleibt dieselbe Unterhaltung noch eine Weile „Prioritätsanruf“
            // (terminating) – nur ein ANDERER bzw. wieder laufender Anruf verhindert den Endbildschirm.
            if let priority = priorityCallConversation {
                let sameCall = priority.remoteIdentifier == conversation.remoteIdentifier
                var stillActive = true
                if sameCall {
                    if let state = priority.voiceChannel?.state {
                        switch state {
                        case .terminating, .mediaStopped, .none: stillActive = false
                        default: stillActive = true
                        }
                    } else {
                        stillActive = false
                    }
                }
                if !sameCall || stillActive {
                    WireLogger.calling.info("nova end screen: skipped, another/active call")
                    novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                    return
                }
            }
            guard UIApplication.shared.applicationState == .active else {
                // Zwischen Einordnung und Anzeige in den Hintergrund: „Verpasst“ behalten, nicht verwerfen.
                novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                if missedID != nil {
                    novaObserveBecomeActive()
                    WireLogger.calling.info("nova end screen: deferred, app not active")
                } else {
                    WireLogger.calling.info("nova end screen: skipped, app not active")
                }
                return
            }
            guard let top = UIApplication.shared.topmostViewController(onlyFullScreen: false) else {
                switch NovaEndScreenPresentation.whenPresenterMissing(attempt: attempt) {
                case .retry:
                    novaPresentEndScreen(
                        conversation: conversation,
                        user: user,
                        kind: kind,
                        attempt: attempt + 1,
                        endTicket: endTicket,
                        missedStartedAt: missedStartedAt,
                        missedAVSTimestamp: missedAVSTimestamp
                    )
                case .giveUpKeepEntry:
                    WireLogger.calling.info("nova end screen: no presenter")
                    novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                    if missedID != nil {
                        novaObserveBecomeActive()
                    }
                }
                return
            }
            WireLogger.calling.info(
                "nova end screen: present-begin attempt \(attempt) t=\(NovaEndScreenSchedule.timestamp())"
            )
            if top is NovaCallEndedViewController {
                // Der sichtbare Endbildschirm zeigt beim Schließen den nächsten Eintrag. Eintrag bleibt.
                novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                return
            }
            guard !top.containsCallScreen, !top.isBeingDismissed, !top.isBeingPresented,
                  !(top is UIAlertController) else {
                // Grok R3 MITTEL 7: bei offenem Dialog (z. B. Sicherheitswarnung) länger warten (bis ~60 s).
                if NovaEndScreenSchedule.mayRetry(attempt: attempt, waitingForAlert: top is UIAlertController) {
                    novaPresentEndScreen(
                        conversation: conversation,
                        user: user,
                        kind: kind,
                        attempt: attempt + 1,
                        endTicket: endTicket,
                        missedStartedAt: missedStartedAt,
                        missedAVSTimestamp: missedAVSTimestamp
                    )
                } else {
                    WireLogger.calling.info("nova end screen: gave up, top=\(type(of: top))")
                    novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
                    if missedID != nil {
                        novaObserveBecomeActive()
                    }
                }
                return
            }
            let animated = NovaEndScreenSchedule.animatesTransition(
                closesAfterDelay: NovaCallEndedViewController.closesAfterDelay(kind)
            )
            WireLogger.calling.info(
                "nova end screen: present-start attempt \(attempt) animated \(animated) t=\(NovaEndScreenSchedule.timestamp())"
            )
            let screen = NovaCallEndedViewController(
                conversation: conversation,
                user: user,
                kind: kind,
                userSession: userSession
            )
            novaVisibleEndedScreen = screen
            screen.novaOnDismiss = { [weak self, weak screen] in
                guard let self else { return }
                if let screen, novaVisibleEndedScreen === screen {
                    novaVisibleEndedScreen = nil
                }
                novaPresentOldestMissed()
            }
            novaEndPresentToken += 1
            let token = novaEndPresentToken
            top.present(screen, animated: animated) { [weak self, weak screen] in
                guard let self, novaEndPresentToken == token else { return }
                let confirmed = screen?.presentingViewController != nil
                guard NovaEndScreenPresentation.shouldDropQueueEntry(displayConfirmed: confirmed) else {
                    self.novaRetryUnconfirmedEndScreen(
                        conversation: conversation,
                        user: user,
                        kind: kind,
                        attempt: attempt,
                        endTicket: endTicket,
                        missedID: missedID,
                        missedStartedAt: missedStartedAt,
                        missedAVSTimestamp: missedAVSTimestamp,
                        screen: screen
                    )
                    return
                }
                novaEndPresentToken += 1
                novaCommitEndScreen(
                    endTicket: endTicket,
                    missedID: missedID,
                    missedStartedAt: missedStartedAt,
                    missedAVSTimestamp: missedAVSTimestamp
                )
            }
            DispatchQueue.main.async { [weak self, weak top, weak screen] in
                guard let self, novaEndPresentToken == token else { return }
                let attached = top?.presentedViewController === screen || screen?.presentingViewController != nil
                guard !attached else { return }
                novaRetryUnconfirmedEndScreen(
                    conversation: conversation,
                    user: user,
                    kind: kind,
                    attempt: attempt,
                    endTicket: endTicket,
                    missedID: missedID,
                    missedStartedAt: missedStartedAt,
                    missedAVSTimestamp: missedAVSTimestamp,
                    screen: screen
                )
            }
        }
    }

    /// Eintrag weg, erst wenn die Anzeige bestätigt ist. Das Ticket ist dann nicht mehr vorgemerkt.
    private func novaCommitEndScreen(
        endTicket: NovaProvisionalEndScreen.Ticket?,
        missedID: UUID?,
        missedStartedAt: Date?,
        missedAVSTimestamp: Date?
    ) {
        if let endTicket {
            novaEndScreens.abandon(endTicket)
        }
        if missedID != nil {
            novaFinishMissedAttempt(
                showing: missedID,
                startedAt: missedStartedAt,
                avsTimestamp: missedAVSTimestamp,
                continueQueue: false
            )
        }
    }

    private func novaRetryUnconfirmedEndScreen(
        conversation: ZMConversation,
        user: UserType,
        kind: NovaCallEndedViewController.Kind,
        attempt: Int,
        endTicket: NovaProvisionalEndScreen.Ticket?,
        missedID: UUID?,
        missedStartedAt: Date?,
        missedAVSTimestamp: Date?,
        screen: NovaCallEndedViewController?
    ) {
        if let screen, novaVisibleEndedScreen === screen {
            novaVisibleEndedScreen = nil
        }
        novaEndPresentToken += 1
        switch NovaEndScreenPresentation.whenPresenterMissing(attempt: attempt) {
        case .retry:
            novaPresentEndScreen(
                conversation: conversation,
                user: user,
                kind: kind,
                attempt: attempt + 1,
                endTicket: endTicket,
                missedStartedAt: missedStartedAt,
                missedAVSTimestamp: missedAVSTimestamp
            )
        case .giveUpKeepEntry:
            WireLogger.calling.info("nova end screen: present not confirmed")
            novaYieldEndScreen(endTicket: endTicket, missedID: missedID)
            if missedID != nil {
                novaObserveBecomeActive()
            }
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
            // Kein neuer Sicherheitsdialog. Einen schon offenen nicht schließen:
            // die Antwort gilt, bevor eine andere Fläche ihn verdrängt.
            continueCallBlock(true)
        }
    }
}

// MARK: - WireCallCenterMissedCallObserver

extension CallController: WireCallCenterMissedCallObserver {

    func callCenterMissedCall(conversation: ZMConversation, caller: UserType, timestamp: Date, video: Bool) {
        guard let id = conversation.remoteIdentifier else { return }
        novaForgetExpiredMissed()
        let startedAt = novaEndTracker.startedAt(for: id)
        // Dieselbe Instanz oder derselbe AVS-Zeitstempel ist schon eingeordnet.
        guard !novaMissedDedup.isDuplicateAVSMissed(
            conversationID: id,
            avsTimestamp: timestamp,
            startedAt: startedAt
        ) else { return }
        // Klingelt gerade ein Anruf, gehört das Ende der Zustandsmaschine, nicht diesem Echo.
        if case .incoming = conversation.voiceChannel?.state {
            return
        }
        // Nur das AVS-Ereignis, ohne vorherige Zustände: der Tracker hat den Anruf nie gesehen.
        // Klingelte er schon, übernimmt die Zustandsmaschine die Einordnung.
        guard novaEndTracker.allowsMissedEvent(conversationID: id) else { return }
        guard conversation.conversationType == .oneOnOne else { return }
        guard novaAccountDidRing(for: conversation, caller: caller) else { return }
        guard !novaStaleEndSuppressed(conversation, missedAVSTimestamp: timestamp) else { return }
        novaEnqueueMissed(
            conversation: conversation,
            user: caller,
            at: timestamp,
            startedAt: startedAt,
            avsTimestamp: timestamp
        )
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

    func callViewControllerNeedsEstablishedVideoLayout(_ callController: CallViewController) {
        // Der Abschluss liest den Anruf neu. Verbundenes 1:1-Video bekommt dann das untere Blatt.
        router?.dismissActiveCall(animated: false, completion: nil)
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
