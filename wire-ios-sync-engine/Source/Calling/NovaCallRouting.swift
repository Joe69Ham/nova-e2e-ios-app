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
        /// Startzeit dieser Anrufinstanz. Ein späteres Ereignis ohne Zeit löscht sie nicht.
        public var startedAt: Date?

        public init() {}
    }

    public private(set) var factsByConversation: [UUID: Facts] = [:]

    public init() {}

    public static let missedReasons: Set<CallClosedReason> = [.canceled, .timeout, .normal]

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
        switch state {
        case .answered, .established, .establishedDataChannel:
            facts.answered = true
        default:
            break
        }
        factsByConversation[conversationID] = facts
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
public struct NovaMissedDedup: Equatable {

    private var coveredStartedAt: [UUID: Set<Date>] = [:]
    /// Nach der Einordnung, bis eine neuere Instanz anfängt.
    /// Ein AVS-`missed` ohne eigene Startzeit ist dann das Echo, kein zweiter Anruf.
    private var echoOfLatestCover: Set<UUID> = []

    public init() {}

    public mutating func noteInstance(conversationID: UUID, startedAt: Date) {
        let alreadyCovered = coveredStartedAt[conversationID]?.contains(startedAt) == true
        if !alreadyCovered {
            echoOfLatestCover.remove(conversationID)
        }
    }

    public mutating func cover(conversationID: UUID, startedAt: Date?) {
        if let startedAt {
            var dates = coveredStartedAt[conversationID] ?? []
            dates.insert(startedAt)
            coveredStartedAt[conversationID] = dates
        }
        echoOfLatestCover.insert(conversationID)
    }

    public func isDuplicate(conversationID: UUID, startedAt: Date?) -> Bool {
        if let startedAt {
            return coveredStartedAt[conversationID]?.contains(startedAt) == true
        }
        return echoOfLatestCover.contains(conversationID)
    }
}

/// Verpasste Anrufe, die erst beim nächsten freien Zeitpunkt gezeigt werden.
/// Pro Anrufinstanz ein Eintrag. Eine zweite Instanz überschreibt die erste nicht.
/// Zu alte Einträge fallen weg. Ein blockierter Versuch entfernt nichts.
public struct NovaMissedCallQueue: Equatable {

    public struct Item: Equatable {
        public var conversationID: UUID
        public var startedAt: Date?
        public var at: Date

        public init(conversationID: UUID, startedAt: Date?, at: Date) {
            self.conversationID = conversationID
            self.startedAt = startedAt
            self.at = at
        }
    }

    /// Volle „Verpasst“-Anzeige nur, solange der Anruf noch frisch ist.
    public static let maxAge: TimeInterval = 15 * 60

    /// Ein laufender Anruf blockiert die Anzeige. Der Eintrag bleibt bis zum nächsten
    /// freien Zeitpunkt oder bis zum Ablauf.
    public static func keepsEntryWhenBlockedByRunningCall() -> Bool { true }

    public private(set) var items: [Item] = []

    public init() {}

    public mutating func enqueue(conversationID: UUID, startedAt: Date?, at: Date, now: Date) {
        prune(now: now)
        guard now.timeIntervalSince(at) <= Self.maxAge else { return }
        guard !items.contains(where: {
            $0.conversationID == conversationID && $0.startedAt == startedAt
        }) else { return }
        items.append(Item(conversationID: conversationID, startedAt: startedAt, at: at))
    }

    public mutating func prune(now: Date) {
        items.removeAll { now.timeIntervalSince($0.at) > Self.maxAge }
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

    public mutating func remove(conversationID: UUID, startedAt: Date?) {
        items.removeAll { $0.conversationID == conversationID && $0.startedAt == startedAt }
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

/// Banner und Ton nur unterdrücken, wenn das Klingel-Blatt dieser Unterhaltung präsentiert ist,
/// die App im Vordergrund ist und kein Übergang läuft. Der Balken allein reicht nicht.
public enum NovaCallUIVisibility {

    public static func isSheetOnScreen(
        matchesConversation: Bool,
        viewInWindow: Bool,
        isBeingDismissed: Bool
    ) -> Bool {
        matchesConversation && viewInWindow && !isBeingDismissed
    }

    public static func suppressesIncomingNotification(
        ringSheetPresented: Bool,
        appIsForeground: Bool,
        transitionInProgress: Bool
    ) -> Bool {
        ringSheetPresented && appIsForeground && !transitionInProgress
    }
}
