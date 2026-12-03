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

        public init() {}
    }

    public private(set) var factsByConversation: [UUID: Facts] = [:]

    public init() {}

    public static let missedReasons: Set<CallClosedReason> = [.canceled, .timeout, .normal]

    public mutating func note(
        state: CallState,
        previous: CallState?,
        conversationID: UUID,
        accountShowsInAppRing: Bool
    ) {
        var facts = factsByConversation[conversationID] ?? Facts()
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

/// Verpasste Anrufe, die erst beim nächsten Aktivwerden gezeigt werden. Pro Unterhaltung ein Eintrag,
/// damit ein zweiter Anruf den ersten nicht überschreibt. Zu alte Einträge fallen weg.
public struct NovaMissedCallQueue: Equatable {

    public struct Item: Equatable {
        public var conversationID: UUID
        public var at: Date

        public init(conversationID: UUID, at: Date) {
            self.conversationID = conversationID
            self.at = at
        }
    }

    /// Volle „Verpasst“-Anzeige nur, solange der Anruf noch frisch ist.
    public static let maxAge: TimeInterval = 15 * 60

    /// Zustands-Ende und AVS-`missed` desselben Anrufs. Ein späteres Ereignis liegt dahinter.
    public static let sameCallSlack: TimeInterval = 5

    /// `coveredUntil` ist der Zeitpunkt, zu dem diese Unterhaltung zuletzt eingeordnet wurde.
    /// Ein Ereignis davor oder knapp danach ist derselbe Anruf, kein zweiter Bildschirm.
    public static func belongsToCoveredCall(timestamp: Date, coveredUntil: Date?) -> Bool {
        guard let coveredUntil else { return false }
        return timestamp.timeIntervalSince(coveredUntil) <= sameCallSlack
    }

    public private(set) var items: [Item] = []

    public init() {}

    public mutating func enqueue(conversationID: UUID, at: Date, now: Date) {
        prune(now: now)
        guard now.timeIntervalSince(at) <= Self.maxAge else { return }
        // Dieselbe Unterhaltung wartet schon: der erste Eintrag bleibt (nicht überschreiben).
        guard !items.contains(where: { $0.conversationID == conversationID }) else { return }
        items.append(Item(conversationID: conversationID, at: at))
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

/// Banner und Ton erst unterdrücken, wenn Blatt oder Balken dieses Anrufs wirklich im Fenster liegen.
public enum NovaCallUIVisibility {

    public static func isSheetOnScreen(
        matchesConversation: Bool,
        viewInWindow: Bool,
        isBeingDismissed: Bool
    ) -> Bool {
        matchesConversation && viewInWindow && !isBeingDismissed
    }

    public static func isBarOnScreen(
        matchesConversation: Bool,
        viewInWindow: Bool,
        height: Double,
        isBeingDismissed: Bool
    ) -> Bool {
        matchesConversation && viewInWindow && height > 1 && !isBeingDismissed
    }
}
