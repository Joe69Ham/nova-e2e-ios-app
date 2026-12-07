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

import Foundation

/// Merkt pro Anruf, ob er lokal klingelte, die Anruf-UI ihn gezeigt hätte,
/// und ob er angenommen oder abgelehnt wurde.
/// „Verpasst“ bleibt so auch nach `.incoming → .mediaStopped → .terminating` erhalten.
public struct NovaCallEndTracker: Equatable {

    public struct Facts: Equatable {
        public var rang = false
        public var accountShowedRing = false
        public var answered = false
        public var declined = false
        /// Dieser Account hat den Anruf selbst begonnen.
        public var outgoing = false
        /// Startzeit dieser Anrufinstanz. Ein späteres Ereignis ohne Zeit löscht sie nicht.
        public var startedAt: Date?

        public init() {}
    }

    public private(set) var factsByConversation: [UUID: Facts] = [:]

    public init() {}

    public static let missedReasons: Set<CallClosedReason> = [.canceled, .timeout, .normal]

    /// Ausgehend, ohne Annahme: Zeitlimit oder Gegenseite nicht erreichbar.
    /// Selbst auflegen (`.normal`) und „abgelehnt“ gehören nicht dazu.
    public static let noAnswerReasons: Set<CallClosedReason> = [.timeout, .timeoutECONN, .noOneJoined]

    public mutating func note(
        state: CallState,
        previous: CallState?,
        conversationID: UUID,
        accountShowsInAppRing: Bool,
        startedAt: Date? = nil
    ) {
        var facts = factsByConversation[conversationID] ?? Facts()
        if let startedAt {
            facts.startedAt = startedAt
        }
        if case .incoming(_, true, _) = state {
            facts.rang = true
            if accountShowsInAppRing {
                facts.accountShowedRing = true
            }
        }
        if case .incoming(_, true, _) = previous {
            facts.rang = true
        }
        // Ablehnen setzt `shouldRing` auf false, oft ohne eigene Meldung.
        // Die nächste Meldung (Medien gestoppt oder Ende) trägt das dann als Vorzustand.
        if facts.rang {
            if case .incoming(_, false, _) = state {
                facts.declined = true
            }
            if case .incoming(_, false, _) = previous {
                facts.declined = true
            }
        }
        if case .outgoing = state { facts.outgoing = true }
        if case .outgoing = previous { facts.outgoing = true }
        switch state {
        case .answered, .established, .establishedDataChannel:
            facts.answered = true
        default:
            break
        }
        factsByConversation[conversationID] = facts
    }

    /// Eigener ausgehender 1:1-Anruf endete, ohne dass jemand abnahm.
    /// Nicht, wenn ich selbst auflege, und nicht, wenn es geklingelt hat (das ist „verpasst“).
    public func isNoAnswer(conversationID: UUID, reason: CallClosedReason) -> Bool {
        guard let facts = factsByConversation[conversationID] else { return false }
        return facts.outgoing
            && !facts.answered
            && !facts.declined
            && !facts.rang
            && Self.noAnswerReasons.contains(reason)
    }

    public func isMissed(conversationID: UUID, reason: CallClosedReason) -> Bool {
        guard let facts = factsByConversation[conversationID] else { return false }
        return facts.rang
            && facts.accountShowedRing
            && !facts.answered
            && !facts.declined
            && Self.missedReasons.contains(reason)
    }

    public mutating func clear(_ conversationID: UUID) {
        factsByConversation[conversationID] = nil
    }

    public func startedAt(for conversationID: UUID) -> Date? {
        factsByConversation[conversationID]?.startedAt
    }

    /// AVS-`missed` ohne vorherige Zustände darf „Verpasst“ auslösen.
    /// Sahen wir den Anruf schon, gilt das nur, wenn er lokal klingelte und nicht angenommen oder abgelehnt wurde.
    public func allowsMissedEvent(conversationID: UUID) -> Bool {
        guard let facts = factsByConversation[conversationID] else { return true }
        if facts.answered || facts.declined { return false }
        if facts.rang { return facts.accountShowedRing }
        return false
    }
}

/// Nach Kamera-, Mikrofon- oder Sicherheitsdialog nur weitermachen, wenn genau dieser Anruf
/// noch auf Annahme wartet.
public enum NovaAcceptGate {

    public static func isStillWaitingToAccept(
        state: CallState,
        capturedCreatedAt: Date?,
        currentCreatedAt: Date?
    ) -> Bool {
        guard case .incoming(_, let shouldRing, _) = state, shouldRing else { return false }
        if let capturedCreatedAt {
            return currentCreatedAt == capturedCreatedAt
        }
        return true
    }
}

/// Ob Auflegen noch dieselbe Anrufinstanz trifft. Ohne gemerkte Zeit (CallKit-Systemfläche) gilt der aktuelle Anruf.
public enum NovaCallInstanceGate {

    public static func mayEnd(capturedCreatedAt: Date?, currentCreatedAt: Date?) -> Bool {
        guard let capturedCreatedAt else { return true }
        return currentCreatedAt == capturedCreatedAt
    }
}

/// Eine neue Anrufinstanz bekommt eine neue Startzeit. Fortlaufende Ereignisse desselben Gesprächs nicht.
public enum NovaCallInstance {

    public static func resetsStartDate(previous: CallState?) -> Bool {
        switch previous {
        case .incoming, .outgoing, .answered, .establishedDataChannel, .established:
            false
        case .none?, .mediaStopped, .terminating, .unknown, nil:
            true
        }
    }
}

/// Zustandsende und AVS-`missed` derselben Anrufinstanz sind ein Anruf.
/// Eine andere Startzeit ist ein eigener Anruf, auch wenn sie kurz danach liegt.
/// Ein reines AVS-`missed` ohne lokale Startzeit zählt nur bei gleichem AVS-Zeitstempel als Echo.
public struct NovaMissedDedup: Equatable {

    /// Einordnungen älter als die Warteschlange werden vergessen.
    public static let retention: TimeInterval = NovaMissedCallQueue.maxAge

    /// AVS-Zeitstempel gilt nur dann als Echo eines eingeordneten Starts,
    /// wenn er nicht davor liegt und höchstens so weit danach, wie ein Klingeln dauert.
    public static let classifiedEchoWindow: TimeInterval = 60

    /// Startzeit → Zeitpunkt der Einordnung.
    private var coveredStartedAt: [UUID: [Date: Date]] = [:]
    /// AVS-Zeitstempel eines reinen `missed` → Zeitpunkt der Einordnung.
    private var coveredAVSMissed: [UUID: [Date: Date]] = [:]

    public init() {}

    public mutating func noteInstance(conversationID _: UUID, startedAt _: Date, now: Date = Date()) {
        prune(now: now)
    }

    public mutating func cover(conversationID: UUID, startedAt: Date?, now: Date = Date()) {
        prune(now: now)
        guard let startedAt else { return }
        var dates = coveredStartedAt[conversationID] ?? [:]
        dates[startedAt] = now
        coveredStartedAt[conversationID] = dates
    }

    public mutating func coverAVSMissed(conversationID: UUID, avsTimestamp: Date, now: Date = Date()) {
        prune(now: now)
        var dates = coveredAVSMissed[conversationID] ?? [:]
        dates[avsTimestamp] = now
        coveredAVSMissed[conversationID] = dates
    }

    public mutating func prune(now: Date) {
        coveredStartedAt = Self.pruned(coveredStartedAt, now: now)
        coveredAVSMissed = Self.pruned(coveredAVSMissed, now: now)
    }

    /// Dieselbe lokale Startzeit ist doppelt. Ohne Startzeit kein pauschales Echo der Unterhaltung.
    public func isDuplicate(conversationID: UUID, startedAt: Date?) -> Bool {
        guard let startedAt else { return false }
        return coveredStartedAt[conversationID]?[startedAt] != nil
    }

    /// Reines oder nachgereichtes AVS-`missed`: Unterhaltung und AVS-Zeitstempel.
    /// Ein schon eingeordnetes Zustandsende trifft nur dieselbe Instanz und nur im Klingelfenster.
    public func isDuplicateAVSMissed(
        conversationID: UUID,
        avsTimestamp: Date,
        startedAt: Date?
    ) -> Bool {
        if coveredAVSMissed[conversationID]?[avsTimestamp] != nil { return true }
        if let startedAt {
            return coveredStartedAt[conversationID]?[startedAt] != nil
        }
        // Ohne lokale Startzeit nur dasselbe Klingelfenster einer schon eingeordneten Instanz.
        guard let starts = coveredStartedAt[conversationID] else { return false }
        return starts.keys.contains { start in
            let delta = avsTimestamp.timeIntervalSince(start)
            return delta >= 0 && delta <= Self.classifiedEchoWindow
        }
    }

    private static func pruned(_ map: [UUID: [Date: Date]], now: Date) -> [UUID: [Date: Date]] {
        var copy = map
        for id in map.keys {
            let kept = map[id]?.filter { now.timeIntervalSince($0.value) <= retention }
            if let kept, !kept.isEmpty {
                copy[id] = kept
            } else {
                copy[id] = nil
            }
        }
        return copy
    }
}

/// Verpasste Anrufe, die erst beim nächsten freien Zeitpunkt gezeigt werden.
/// Pro Anrufinstanz ein Eintrag. Eine zweite Instanz überschreibt die erste nicht.
/// Zu alte Einträge fallen weg. Ein blockierter Versuch entfernt nichts.
public struct NovaMissedCallQueue: Equatable {

    public struct Item: Equatable {
        public var conversationID: UUID
        public var startedAt: Date?
        /// AVS-Zeitstempel eines reinen `missed`. Zwei solche Ereignisse derselben Unterhaltung bleiben zwei Einträge.
        public var avsTimestamp: Date?
        public var at: Date

        public init(conversationID: UUID, startedAt: Date?, avsTimestamp: Date? = nil, at: Date) {
            self.conversationID = conversationID
            self.startedAt = startedAt
            self.avsTimestamp = avsTimestamp
            self.at = at
        }

        public var identity: NovaMissedIdentity {
            NovaMissedIdentity(
                conversationID: conversationID,
                startedAt: startedAt,
                avsTimestamp: avsTimestamp
            )
        }
    }

    /// Volle „Verpasst“-Anzeige nur, solange der Anruf noch frisch ist.
    public static let maxAge: TimeInterval = 15 * 60

    /// Ein laufender Anruf blockiert die Anzeige. Der Eintrag bleibt bis zum nächsten
    /// freien Zeitpunkt oder bis zum Ablauf.
    public static func keepsEntryWhenBlockedByRunningCall() -> Bool { true }

    public private(set) var items: [Item] = []

    public init() {}

    public mutating func enqueue(
        conversationID: UUID,
        startedAt: Date?,
        avsTimestamp: Date? = nil,
        at: Date,
        now: Date
    ) {
        prune(now: now)
        guard now.timeIntervalSince(at) <= Self.maxAge else { return }
        let identity = NovaMissedIdentity(
            conversationID: conversationID,
            startedAt: startedAt,
            avsTimestamp: avsTimestamp
        )
        guard !items.contains(where: { $0.identity == identity }) else { return }
        items.append(
            Item(
                conversationID: conversationID,
                startedAt: startedAt,
                avsTimestamp: avsTimestamp,
                at: at
            )
        )
    }

    /// Entfernt abgelaufene Einträge. Zurück kommen Unterhaltungen, die danach keinen Eintrag mehr haben.
    @discardableResult
    public mutating func prune(now: Date) -> Set<UUID> {
        var dropped: Set<UUID> = []
        items.removeAll { item in
            let expired = now.timeIntervalSince(item.at) > Self.maxAge
            if expired { dropped.insert(item.conversationID) }
            return expired
        }
        let remaining = Set(items.map(\.conversationID))
        return dropped.subtracting(remaining)
    }

    public func peekFresh(now: Date) -> Item? {
        items
            .filter { now.timeIntervalSince($0.at) <= Self.maxAge }
            .min { $0.at < $1.at }
    }

    public mutating func popFresh(now: Date) -> Item? {
        prune(now: now)
        guard let item = peekFresh(now: now),
              let index = items.firstIndex(of: item) else { return nil }
        items.remove(at: index)
        return item
    }

    public mutating func remove(conversationID: UUID) {
        items.removeAll { $0.conversationID == conversationID }
    }

    public mutating func remove(conversationID: UUID, startedAt: Date?, avsTimestamp: Date? = nil) {
        let identity = NovaMissedIdentity(
            conversationID: conversationID,
            startedAt: startedAt,
            avsTimestamp: avsTimestamp
        )
        items.removeAll { $0.identity == identity }
    }
}

/// Identität eines verpassten Anrufs: Unterhaltung, lokale Startzeit und AVS-Zeitstempel.
/// Zwei reine AVS-`missed` ohne Startzeit bleiben getrennt, wenn der Zeitstempel verschieden ist.
public struct NovaMissedIdentity: Hashable, Equatable {
    public var conversationID: UUID
    public var startedAt: Date?
    public var avsTimestamp: Date?

    public init(conversationID: UUID, startedAt: Date?, avsTimestamp: Date?) {
        self.conversationID = conversationID
        self.startedAt = startedAt
        self.avsTimestamp = avsTimestamp
    }
}

/// Endbildschirm, der bei `.mediaStopped` eingeplant wurde.
/// `.terminating(.answeredElsewhere)` widerruft ihn, bevor oder während er erscheint.
public struct NovaProvisionalEndScreen: Equatable {

    public struct Ticket: Equatable {
        public var conversationID: UUID
        public var generation: Int

        public init(conversationID: UUID, generation: Int) {
            self.conversationID = conversationID
            self.generation = generation
        }
    }

    private var generation: [UUID: Int] = [:]
    private var pending: [UUID: Int] = [:]

    public init() {}

    public var hasPending: Bool { !pending.isEmpty }

    public mutating func schedule(conversationID: UUID) -> Ticket {
        let next = (generation[conversationID] ?? 0) + 1
        generation[conversationID] = next
        pending[conversationID] = next
        return Ticket(conversationID: conversationID, generation: next)
    }

    public mutating func revoke(conversationID: UUID) {
        generation[conversationID] = (generation[conversationID] ?? 0) + 1
        pending.removeValue(forKey: conversationID)
    }

    public mutating func abandon(_ ticket: Ticket) {
        if pending[ticket.conversationID] == ticket.generation {
            pending.removeValue(forKey: ticket.conversationID)
        }
    }

    public func isStillScheduled(_ ticket: Ticket) -> Bool {
        generation[ticket.conversationID] == ticket.generation
    }
}

/// Namensschilder folgen `isCovered`. Die Warnung vor schlechter Verbindung nicht, wenn die Bedienelemente
/// dauerhaft über dem Video liegen und das Raster deshalb bedeckt bleibt.
public enum NovaCallGridVisibility {

    public static func hidesNetworkQuality(
        isCovered: Bool,
        showsNetworkQualityWhenCovered: Bool,
        qualityIsNormal: Bool
    ) -> Bool {
        if qualityIsNormal { return true }
        if showsNetworkQualityWhenCovered { return false }
        return isCovered
    }
}

/// Nach einem Dismiss nur präsentieren, wenn der Prioritätsanruf noch eingehend, ausgehend oder
/// laufend ist und kein anderes Blatt liegt.
public enum NovaCallSurfaceGate {

    public static func mayPresentCallSheet(state: CallState?, anotherSheetIsPresented: Bool) -> Bool {
        guard !anotherSheetIsPresented else { return false }
        switch state {
        case .incoming, .outgoing, .answered, .established, .establishedDataChannel:
            return true
        case .none?, .terminating, .mediaStopped, .unknown, nil:
            return false
        }
    }

    /// Der schon sichtbare Endbildschirm dieser Unterhaltung, wenn der Anruf anderswo angenommen wurde.
    public static func shouldCloseVisibleEndScreen(
        visibleConversationID: UUID?,
        eventConversationID: UUID,
        reason: CallClosedReason
    ) -> Bool {
        reason == .answeredElsewhere && visibleConversationID == eventConversationID
    }
}

/// Klingeln in 1:1 ist das Blatt, auch wenn der Anruf minimiert wurde.
/// Ein laufender (angenommener oder ausgehender) Anruf bleibt minimierbar: nur der Balken.
/// Gruppe bleibt beim bisherigen Verhalten. CallKit zeigt das In-App-Blatt nicht.
public enum NovaRingSheetRestore {

    public enum Surface: Equatable {
        /// Anrufbildschirm (bei 1:1-Klingeln das Klingel-Blatt).
        case sheet
        /// Nur der Rückkehrbalken. Das Blatt bleibt weg.
        case bar
    }

    public static func surface(
        isOneOnOne: Bool,
        state: CallState?,
        usesCallKit: Bool,
        isMinimized: Bool,
        waitingForCall: Bool
    ) -> Surface {
        if waitingForCall { return .sheet }
        if !isMinimized { return .sheet }
        if forcesRingSheet(isOneOnOne: isOneOnOne, state: state, usesCallKit: usesCallKit) {
            return .sheet
        }
        return .bar
    }

    /// Eingehend, klingelt noch, 1:1, In-App (CallKit aus).
    public static func forcesRingSheet(isOneOnOne: Bool, state: CallState?, usesCallKit: Bool) -> Bool {
        guard isOneOnOne, !usesCallKit else { return false }
        if case .incoming(_, true, _) = state { return true }
        return false
    }
}

/// Mehrere Dismiss-Abschlüsse ergeben höchstens eine Präsentation.
public struct NovaDismissPresentCoalescer: Equatable {

    public private(set) var inFlight = false

    public init() {}

    /// `true`, wenn dieser Aufruf den Übergang startet. Weitere Aufrufe, solange er läuft, tun nichts.
    public mutating func begin() -> Bool {
        if inFlight { return false }
        inFlight = true
        return true
    }

    public mutating func end() {
        inFlight = false
    }
}

/// Text der Schnellantwort nur, wenn die Ablehnung genau diese Anrufinstanz beendet hat.
public enum NovaQuickReplySend {

    public static func didEndThisCall(
        createdAtBefore: Date?,
        createdAtAfter: Date?,
        stillWaitingAfter: Bool
    ) -> Bool {
        guard let createdAtBefore, createdAtBefore == createdAtAfter else { return false }
        return !stillWaitingAfter
    }
}

/// Banner und Ton nur unterdrücken, wenn das oberste sichtbare Element das Klingel-Blatt dieser
/// Unterhaltung im Zustand `.incoming(shouldRing: true)` ist, die App im Vordergrund ist und kein
/// Übergang läuft. Liegt etwas darüber, bleibt die Mitteilung. Der Balken allein reicht nicht.
public enum NovaCallUIVisibility {

    public static func isSheetOnScreen(
        matchesConversation: Bool,
        viewInWindow: Bool,
        isBeingDismissed: Bool
    ) -> Bool {
        matchesConversation && viewInWindow && !isBeingDismissed
    }

    public static func suppressesIncomingNotification(
        matchesConversation: Bool,
        viewInWindow: Bool,
        isBeingDismissed: Bool,
        isIncomingRinging: Bool,
        coveredByModal: Bool,
        appIsForeground: Bool,
        transitionInProgress: Bool
    ) -> Bool {
        let sheetIsTopmost = isSheetOnScreen(
            matchesConversation: matchesConversation,
            viewInWindow: viewInWindow,
            isBeingDismissed: isBeingDismissed
        ) && isIncomingRinging && !coveredByModal
        return sheetIsTopmost && appIsForeground && !transitionInProgress
    }
}

/// Neuauswahl wartet, bis die Sicherheitsabfrage beantwortet ist.
/// Ein Sicherheitsdialog wird nie von einem automatischen Dismiss geschlossen.
public enum NovaSecurityPresentation {

    public static func mayReselect(securityDecisionPending: Bool) -> Bool {
        !securityDecisionPending
    }

    public static func mayAutoDismiss(isSecurityDialog: Bool) -> Bool {
        !isSecurityDialog
    }
}

/// „Verpasst“ nur, wenn dieser Account den Anruf wirklich gemeldet hat.
/// CallKit meldet ihn nicht, wenn die Unterhaltung noch vom Backend aktualisiert werden muss,
/// stumm ist oder der Anrufer kein Nutzerobjekt ist. Dieselben Kriterien, ohne CallKit anzufassen.
/// In der App klingelt es, wenn nicht stumm und CallKit aus ist.
public enum NovaCallRingEvidence {

    public static func didRing(
        shouldRing: Bool,
        callerIsUser: Bool,
        isMuted: Bool,
        needsBackendUpdate: Bool,
        usesCallKit: Bool
    ) -> Bool {
        guard shouldRing, !isMuted else { return false }
        if usesCallKit {
            return callerIsUser && !needsBackendUpdate
        }
        return true
    }
}

/// Ein klingelnder Anruf, auch über CallKit, verdrängt den Endbildschirm.
public extension NovaCallSurfaceGate {

    public static func endScreenYieldsToIncomingRing(hasIncomingRing: Bool) -> Bool {
        hasIncomingRing
    }
}

/// Klingelt ein 1:1, während ein anderes Anrufblatt sichtbar ist.
/// Ein laufender Anruf (ausgehend, angenommen, verbunden) bleibt: der 1:1 bekommt den Balken
/// und klingelt weiter, System oder In-App, wie vor dem Klingel-Blatt-Zwang.
/// Ein fremdes Blatt ohne laufende Unterhaltung wird ersetzt, sonst bleibt das Klingeln ohne Blatt.
public enum NovaRingAgainstForeignSheet {

    public enum Action: Equatable {
        /// Kein fremdes Blatt, oder dasselbe Blatt. Normal präsentieren.
        case present
        /// Laufende Unterhaltung nicht verdrängen.
        case keepAndUseBanner
        /// Fremdes Blatt gehört keinem laufenden Anruf. Weg, dann das Klingel-Blatt.
        case replace
    }

    public static func action(
        incomingWantsSheet: Bool,
        foreignSheetVisible: Bool,
        visibleConversationID: UUID?,
        incomingConversationID: UUID?,
        visibleCallIsOngoing: Bool
    ) -> Action {
        guard incomingWantsSheet, foreignSheetVisible else { return .present }
        if let visibleConversationID, visibleConversationID == incomingConversationID {
            return .present
        }
        // Nicht zuordenbares Blatt nicht wegwerfen. Laufendes schon gar nicht.
        if visibleCallIsOngoing || visibleConversationID == nil {
            return .keepAndUseBanner
        }
        return .replace
    }

    public static func callIsOngoing(_ state: CallState?) -> Bool {
        switch state {
        case .outgoing, .answered, .established, .establishedDataChannel:
            return true
        case .incoming, .none?, .terminating, .mediaStopped, .unknown, nil:
            return false
        }
    }
}

/// Präsentation des Endbildschirms: Ticket auf Abbruchpfaden loslassen,
/// den Warteschlangen-Eintrag erst nach bestätigter Anzeige entfernen,
/// ohne Presenter nur begrenzt erneut versuchen.
public enum NovaEndScreenPresentation {

    /// 25 Versuche: der erste wartet 0, jeder weitere 0,05 s. Aufgegeben wird nach 24 × 0,05 s = 1,2 s.
    /// Vor dem schnelleren Takt deckten 8 Versuche 0,1 s + 7 × 0,15 s = 1,15 s ab. Nicht darunter fallen.
    public static let presenterRetryLimit = 25

    public enum Decision: Equatable {
        case retry
        case giveUpKeepEntry
    }

    public static func whenPresenterMissing(attempt: Int) -> Decision {
        if attempt + 1 < presenterRetryLimit {
            return .retry
        }
        return .giveUpKeepEntry
    }

    /// Summe der Wartezeiten bis der letzte Versuch aufgibt.
    public static func missingPresenterWindow(
        attemptLimit: Int = presenterRetryLimit,
        firstDelay: TimeInterval? = nil,
        laterDelay: TimeInterval = NovaEndScreenSchedule.retrySpacing
    ) -> TimeInterval {
        guard attemptLimit > 0 else { return 0 }
        let first = firstDelay ?? NovaEndScreenSchedule.delay(beforeAttempt: 0)
        return first + TimeInterval(attemptLimit - 1) * laterDelay
    }

    public static func shouldDropQueueEntry(displayConfirmed: Bool) -> Bool {
        displayConfirmed
    }
}

/// Sichtbar 2,5 s ab `viewDidAppear`. Ein- und Ausblenden dauern 0,35 s.
/// Der erste Blick ist sofort, danach alle 0,05 s. Die Wartezeit auf ein noch liegendes Blatt
/// bleibt ~10 s, ein Dialog ~60 s.
public enum NovaEndScreenSchedule {

    public static let visibleHold: TimeInterval = 2.5
    public static let retrySpacing: TimeInterval = 0.05
    public static let sheetWaitBudget: TimeInterval = 10
    public static let alertWaitBudget: TimeInterval = 60
    /// UIKit-Überblendung beim Präsentieren und Schließen.
    public static let animatedTransition: TimeInterval = 0.35

    public static func delay(beforeAttempt attempt: Int) -> TimeInterval {
        attempt == 0 ? 0 : retrySpacing
    }

    /// Weiter versuchen, solange die bisher verstrichene Wartezeit unter dem Budget liegt.
    public static func mayRetry(attempt: Int, waitingForAlert: Bool) -> Bool {
        let budget = waitingForAlert ? alertWaitBudget : sheetWaitBudget
        return TimeInterval(max(attempt, 0)) * retrySpacing < budget
    }

    /// Präsentieren und Schließen sind animiert, auch wenn der Bildschirm von selbst zugeht.
    public static func animatesTransition(closesAfterDelay _: Bool) -> Bool {
        true
    }

    public static func timestamp() -> String {
        String(format: "%.3f", ProcessInfo.processInfo.systemUptime)
    }

    /// Sichtbare Haltedauer. Inaktiv zählt nicht: beim Pausieren bleibt die Restzeit, die Lücke danach nicht.
    public struct Hold: Equatable {
        public var remaining: TimeInterval
        public var running: Bool

        public init(remaining: TimeInterval, running: Bool) {
            self.remaining = remaining
            self.running = running
        }

        public static func start(hold: TimeInterval = visibleHold) -> Self {
            Self(remaining: hold, running: true)
        }

        /// `elapsed` ist nur die aktive Zeit seit dem letzten Start. Ein zweites Pausieren ändert nichts.
        public func pause(elapsed: TimeInterval) -> Self {
            guard running else { return self }
            let spent = min(max(0, elapsed), remaining)
            return Self(remaining: remaining - spent, running: false)
        }

        public func resume() -> Self {
            guard !running else { return self }
            return Self(remaining: remaining, running: true)
        }
    }

    public struct Mark: Equatable {
        public enum Step: Equatable {
            case detected
            case presentBegin
            case shown
            case timer
            case close
            case dismissFinished
        }

        public var step: Step
        public var time: TimeInterval

        public init(step: Step, time: TimeInterval) {
            self.step = step
            self.time = time
        }
    }

    /// Ablauf ab „Ende erkannt“. `sheetClearsAt` ist der Moment, in dem das Anrufblatt weg ist.
    /// `transition` ist die Dauer von Ein- und Ausblendung (Produktion: 0,35 s).
    public static func replay(
        closesAfterDelay: Bool,
        sheetClearsAt: TimeInterval,
        transition: TimeInterval,
        firstDelay: TimeInterval = 0,
        laterDelay: TimeInterval = retrySpacing
    ) -> [Mark] {
        func milliseconds(_ value: TimeInterval) -> Int { Int((value * 1000).rounded()) }
        let clear = milliseconds(sheetClearsAt)
        let first = milliseconds(firstDelay)
        let step = milliseconds(laterDelay)
        let fade = milliseconds(transition)
        let hold = milliseconds(visibleHold)
        let budget = milliseconds(sheetWaitBudget) + first
        var marks = [Mark(step: .detected, time: 0)]
        var attempt = 0
        var present = first
        while present < clear {
            marks.append(Mark(step: .presentBegin, time: TimeInterval(present) / 1000))
            attempt += 1
            let elapsed = first + step * attempt
            if elapsed > budget { return marks }
            present = elapsed
        }
        marks.append(Mark(step: .presentBegin, time: TimeInterval(present) / 1000))
        let shown = present + fade
        marks.append(Mark(step: .shown, time: TimeInterval(shown) / 1000))
        guard closesAfterDelay else { return marks }
        let close = shown + hold
        marks.append(Mark(step: .timer, time: TimeInterval(close) / 1000))
        marks.append(Mark(step: .close, time: TimeInterval(close) / 1000))
        let done = close + fade
        marks.append(Mark(step: .dismissFinished, time: TimeInterval(done) / 1000))
        return marks
    }
}

/// Router-Status erst zurücksetzen, wenn das Blatt wirklich nicht mehr hängt.
public enum NovaModalStackDismiss {

    public static func didRemove(presentedStillAttached: Bool) -> Bool {
        !presentedStillAttached
    }
}

/// Der Rückkehrbalken zeigt den angeforderten Kanal, nicht den Prioritätsanruf.
/// Nach dem Dismiss muss es noch derselbe laufende Anruf sein.
public enum NovaRequestedCallRestore {

    public static func stillValid(capturedConversationID: UUID?, currentConversationID: UUID?, state: CallState?) -> Bool {
        guard let capturedConversationID, capturedConversationID == currentConversationID else { return false }
        switch state {
        case .incoming, .outgoing, .answered, .established, .establishedDataChannel:
            return true
        case .none?, .terminating, .mediaStopped, .unknown, nil:
            return false
        }
    }
}

/// Altanruf-Markierung gilt für die beendete Instanz.
/// Ein späteres reines `missed` ohne diese Startzeit bleibt. Aufräumen löscht nur den passenden Eintrag.
public enum NovaStaleEndSuppression {

    public static func suppresses(
        markedStartedAt: Date?,
        instanceStartedAt: Date?,
        missedAVSTimestamp: Date? = nil,
        echoWindow: TimeInterval = NovaMissedDedup.classifiedEchoWindow
    ) -> Bool {
        guard let markedStartedAt else { return false }
        if let instanceStartedAt {
            return instanceStartedAt == markedStartedAt
        }
        guard let missedAVSTimestamp else { return false }
        let delta = missedAVSTimestamp.timeIntervalSince(markedStartedAt)
        return delta >= 0 && delta <= echoWindow
    }

    /// `nil`, wenn der aufgeräumte Start genau der gespeicherte ist. Sonst bleibt der Eintrag.
    public static func remainingMark(stored: Date?, cleanup: Date?) -> Date? {
        guard let stored else { return nil }
        guard let cleanup, stored == cleanup else { return stored }
        return nil
    }
}

/// Fünf Knöpfe auf schmalen Breiten: bevorzugte Größe bleibt, solange die Fläche mindestens 375 pt hat.
/// Darunter wird der Abstand und dann die Breite verkleinert, bis die Reihe hineinpasst.
public enum NovaCallButtonRow {

    public static let normalPhoneWidth: CGFloat = 375
    public static let minimumButtonWidth: CGFloat = 48
    public static let minimumSpacing: CGFloat = 4

    public struct Fit: Equatable {
        public var width: CGFloat
        public var spacing: CGFloat

        public init(width: CGFloat, spacing: CGFloat) {
            self.width = width
            self.spacing = spacing
        }
    }

    public static func resolved(
        visibleCount: Int,
        preferredWidth: CGFloat,
        preferredSpacing: CGFloat,
        containerWidth: CGFloat,
        horizontalInset: CGFloat
    ) -> Fit {
        let preferred = Fit(width: preferredWidth, spacing: preferredSpacing)
        guard containerWidth > 0, containerWidth < normalPhoneWidth, visibleCount > 0 else {
            return preferred
        }
        return fitted(
            visibleCount: visibleCount,
            preferredWidth: preferredWidth,
            preferredSpacing: preferredSpacing,
            availableWidth: max(0, containerWidth - horizontalInset)
        )
    }

    /// Passt die Reihe in eine konkrete Innenbreite, auch über 375 pt.
    /// Die Karte des Anrufbildschirms ist schmaler als das Gerät; fünf Knöpfe dürfen sie nicht überragen.
    public static func fitted(
        visibleCount: Int,
        preferredWidth: CGFloat,
        preferredSpacing: CGFloat,
        availableWidth: CGFloat
    ) -> Fit {
        let preferred = Fit(width: preferredWidth, spacing: preferredSpacing)
        guard availableWidth > 0, visibleCount > 0 else { return preferred }
        let gaps = CGFloat(max(visibleCount - 1, 0))
        let needed = CGFloat(visibleCount) * preferredWidth + gaps * preferredSpacing
        guard needed > availableWidth else { return preferred }

        let spacingRoom = availableWidth - CGFloat(visibleCount) * preferredWidth
        if gaps > 0, spacingRoom / gaps >= minimumSpacing {
            return Fit(width: preferredWidth, spacing: spacingRoom / gaps)
        }
        let spacing = gaps > 0 ? minimumSpacing : 0
        let rawWidth = gaps > 0
            ? (availableWidth - gaps * spacing) / CGFloat(visibleCount)
            : availableWidth
        let width = min(preferredWidth, max(minimumButtonWidth, floor(rawWidth)))
        return Fit(width: width, spacing: spacing)
    }
}

/// Eingehende Video- und Gruppenknöpfe: Kreis plus Abstand plus Beschriftung.
/// Die Leiste darf nicht flacher sein als dieser Inhalt.
public enum NovaCallingBarLayout {

    public static let designedBarHeight: CGFloat = 85
    public static let labelGap: CGFloat = 8
    public static let labelHeight: CGFloat = 16

    public static func contentHeight(buttonWidth: CGFloat) -> CGFloat {
        buttonWidth + labelGap + labelHeight
    }

    public static func incomingBarIsTallerThanDesign(buttonWidth: CGFloat) -> Bool {
        contentHeight(buttonWidth: buttonWidth) > designedBarHeight
    }
}

/// Kamera-Vorschau als Hintergrund des Design-D-Anrufbildschirms.
/// Nur beim ausgehenden 1:1-Videoanruf vor dem Verbinden, und nur wenn die lokale Kamera an ist.
/// Der Snapshot eines eingehenden Anrufs ist oft schon `.started`, ohne dass der Nutzer die Kamera eingeschaltet hat.
public enum NovaCallCameraPreview {

    public enum Phase: Equatable {
        /// Ausgehend, noch nicht verbunden (wählt oder verbindet).
        case outgoingBeforeConnect
        /// Eingehend, klingelt.
        case incomingRinging
        /// Eingehend angenommen oder verbindet. Gilt für die App und für CallKit.
        case incomingAnswered
        /// Laufend oder vorbei. Das Vollbild startet die Kamera über den bestehenden Pfad.
        case established
    }

    /// `snapshotVideoState` ist der AVS-Snapshot. Er schaltet die Vorschau nie ein.
    public static func showsPreview(
        phase: Phase,
        isOneToOne: Bool,
        localCameraOn: Bool,
        snapshotVideoState: VideoState
    ) -> Bool {
        let snapshotIsKnown: Bool = switch snapshotVideoState {
        case .stopped, .started, .badConnection, .paused, .screenSharing:
            true
        }
        guard snapshotIsKnown, isOneToOne, localCameraOn else { return false }
        return phase == .outgoingBeforeConnect
    }
}
