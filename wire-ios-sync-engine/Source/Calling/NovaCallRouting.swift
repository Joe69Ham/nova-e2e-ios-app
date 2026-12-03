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
