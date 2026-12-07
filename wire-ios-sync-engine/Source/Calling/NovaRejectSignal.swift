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
import WireRequestStrategy

/// Wire format v1 of the Nova decline signal. No extra fields.
/// `{"type":"NOVA_REJECT","nova_v":1,"sessid":"<sessid of the caller's offer>"}`
struct NovaRejectSignal: Equatable {

    static let wireType = "NOVA_REJECT"
    static let version = 1

    /// How an incoming calling payload is classified before AVS sees it.
    enum Classification: Equatable {
        /// Not our signal. The caller passes it on unchanged.
        case other
        /// `type` is `NOVA_REJECT`. Never forwarded to AVS.
        /// `signal` is set only when `nova_v` is the unquoted number 1 and `sessid` is a string.
        case reject(NovaRejectSignal?)
    }

    let sessid: String

    /// Exact bytes, field order fixed. No newline.
    static func encode(_ sessid: String) -> String {
        "{\"type\":\"NOVA_REJECT\",\"nova_v\":1,\"sessid\":\"\(jsonString(sessid))\"}"
    }

    static func classify(_ data: Data) -> Classification {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type = object["type"] as? String
        else {
            return .other
        }
        guard type == wireType else { return .other }
        guard isUnquotedOne(object["nova_v"]),
              let sessid = object["sessid"] as? String,
              !sessid.isEmpty
        else {
            return .reject(nil)
        }
        return .reject(NovaRejectSignal(sessid: sessid))
    }

    /// `SETUP` (resp missing or JSON false) and `CONFSTART` (same resp rule) carry the offer sessid.
    static func offerSessid(in data: Data) -> String? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type = object["type"] as? String,
            type == "SETUP" || type == "CONFSTART"
        else {
            return nil
        }
        if object["resp"] != nil, !isJSONFalse(object["resp"]) {
            return nil
        }
        guard let sessid = object["sessid"] as? String, !sessid.isEmpty else { return nil }
        return sessid
    }

    /// Normal AVS calling JSON becomes a stored call event and can be replayed into AVS.
    /// `NOVA_REJECT` must not: `CallEventContent` is what sets that flag.
    static func isJournalCallEvent(_ data: Data) -> Bool {
        CallEventContent(from: data) != nil
    }

    private static func jsonString(_ value: String) -> String {
        var escaped = ""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\":
                escaped += "\\\\"
            case "\"":
                escaped += "\\\""
            case "\n":
                escaped += "\\n"
            case "\r":
                escaped += "\\r"
            case "\t":
                escaped += "\\t"
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        return escaped
    }

    /// JSON number 1. A string `"1"`, a boolean, or any other number is rejected.
    private static func isUnquotedOne(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber else { return false }
        guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
        return number.doubleValue == 1
    }

    private static func isJSONFalse(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber else { return false }
        guard CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
        return number.boolValue == false
    }

}

/// Per conversation: the caller's own offer, and the offers the callee heard before AVS.
struct NovaRejectBook {

    struct IncomingOffer: Equatable {
        let conversation: AVSIdentifier
        let user: AVSIdentifier
        let clientId: String
        let second: Int
        let sessid: String
    }

    struct RingBinding: Equatable {
        let user: AVSIdentifier
        let clientId: String
        let second: Int
    }

    enum CallerPhase {
        case idle
        case ringing
        case answered
        case closed
    }

    enum CalleePhase {
        case idle
        case ringing
        case answered
        case declined
    }

    enum CallerDecline: Equatable {
        case won
        case ignored(String)
    }

    enum CalleeDecline: Equatable {
        /// This tap switched INCOMING to declined. `offer` is the single matching offer, if any.
        case claimed(IncomingOffer?)
        case notIncoming
        case answered
    }

    struct Attempt {
        var callerPhase: CallerPhase = .idle
        var currentSessid: String?
        var retired: Set<String> = []
        var remoteDeclinePending = false
        var suppressMissed = false

        var calleePhase: CalleePhase = .idle
        var binding: RingBinding?
        var offers: [IncomingOffer] = []
        var calleeClaimed = false
    }

    private var attempts: [AVSIdentifier: Attempt] = [:]

    mutating func beginOutgoingAttempt(_ conversation: AVSIdentifier) {
        var attempt = attempts[conversation] ?? Attempt()
        if let current = attempt.currentSessid {
            attempt.retired.insert(current)
        }
        attempt.currentSessid = nil
        attempt.callerPhase = .ringing
        attempt.remoteDeclinePending = false
        attempt.suppressMissed = false
        attempt.calleePhase = .idle
        attempt.calleeClaimed = false
        attempt.binding = nil
        attempt.offers = []
        attempts[conversation] = attempt
    }

    /// A sessid that was already retired (replaced, declined, or closed) never becomes current again.
    mutating func noteOutgoingOffer(_ conversation: AVSIdentifier, sessid: String) {
        var attempt = attempts[conversation] ?? Attempt()
        guard !attempt.retired.contains(sessid) else { return }
        if let current = attempt.currentSessid, current != sessid {
            attempt.retired.insert(current)
        }
        attempt.currentSessid = sessid
        attempts[conversation] = attempt
    }

    /// Synchronous marker so a decline cannot overtake an answer that AVS already reported.
    /// `false` only while this exact outgoing attempt is still the one that closed.
    /// A new incoming ring or `beginOutgoingAttempt` clears that booking first.
    @discardableResult
    mutating func noteRemoteAnswered(_ conversation: AVSIdentifier) -> Bool {
        var attempt = attempts[conversation] ?? Attempt()
        guard attempt.callerPhase != .closed else { return false }
        attempt.callerPhase = .answered
        attempts[conversation] = attempt
        return true
    }

    /// Local end or AVS close of a still-ringing outgoing attempt. Does not clear a decline already won.
    mutating func noteCallerFinished(_ conversation: AVSIdentifier) {
        var attempt = attempts[conversation] ?? Attempt()
        guard attempt.callerPhase == .ringing else {
            attempts[conversation] = attempt
            return
        }
        if let current = attempt.currentSessid {
            attempt.retired.insert(current)
        }
        attempt.currentSessid = nil
        attempt.callerPhase = .closed
        attempts[conversation] = attempt
    }

    mutating func claimCallerDecline(
        conversation: AVSIdentifier,
        sessid: String,
        senderMatches: Bool
    ) -> CallerDecline {
        guard senderMatches else { return .ignored("sender") }
        var attempt = attempts[conversation] ?? Attempt()
        switch attempt.callerPhase {
        case .answered:
            return .ignored("answered")
        case .closed:
            return .ignored("duplicate")
        case .idle:
            return .ignored("not ringing")
        case .ringing:
            guard attempt.currentSessid == sessid else { return .ignored("sessid") }
            if let current = attempt.currentSessid {
                attempt.retired.insert(current)
            }
            attempt.currentSessid = nil
            attempt.callerPhase = .closed
            attempt.remoteDeclinePending = true
            attempt.suppressMissed = true
            attempts[conversation] = attempt
            return .won
        }
    }

    mutating func consumeRemoteDecline(_ conversation: AVSIdentifier) -> Bool {
        guard var attempt = attempts[conversation], attempt.remoteDeclinePending else { return false }
        attempt.remoteDeclinePending = false
        attempts[conversation] = attempt
        return true
    }

    func suppressesMissed(_ conversation: AVSIdentifier) -> Bool {
        attempts[conversation]?.suppressMissed ?? false
    }

    mutating func rememberIncomingOffer(_ offer: IncomingOffer) {
        var attempt = attempts[offer.conversation] ?? Attempt()
        let duplicate = attempt.offers.contains {
            $0.user == offer.user
                && $0.clientId == offer.clientId
                && $0.second == offer.second
                && $0.sessid == offer.sessid
        }
        guard !duplicate else { return }
        attempt.offers.append(offer)
        attempts[offer.conversation] = attempt
    }

    /// A new incoming call is a new attempt. The closed outgoing booking must not
    /// swallow its answered/established callbacks, and `suppressMissed` belongs
    /// only to the rejected outgoing attempt.
    mutating func bindIncomingRing(_ conversation: AVSIdentifier, binding: RingBinding) {
        var attempt = attempts[conversation] ?? Attempt()
        if attempt.callerPhase == .closed {
            attempt.callerPhase = .idle
        }
        attempt.suppressMissed = false
        attempt.calleePhase = .ringing
        attempt.calleeClaimed = false
        attempt.binding = binding
        attempts[conversation] = attempt
    }

    /// `nil` when there is no tracked incoming call, so a plain answer still proceeds.
    mutating func claimCalleeAnswer(_ conversation: AVSIdentifier) -> Bool? {
        var attempt = attempts[conversation] ?? Attempt()
        switch attempt.calleePhase {
        case .idle, .answered:
            return nil
        case .ringing where !attempt.calleeClaimed:
            attempt.calleePhase = .answered
            attempt.calleeClaimed = true
            attempts[conversation] = attempt
            return true
        case .declined, .ringing:
            return false
        }
    }

    mutating func claimCalleeDecline(_ conversation: AVSIdentifier, explicit: Bool) -> CalleeDecline {
        var attempt = attempts[conversation] ?? Attempt()
        switch attempt.calleePhase {
        case .answered:
            return .answered
        case .idle, .declined:
            return .notIncoming
        case .ringing where attempt.calleeClaimed:
            return .notIncoming
        case .ringing:
            attempt.calleePhase = .declined
            attempt.calleeClaimed = true
            let offer = explicit ? singleOffer(in: attempt) : nil
            attempts[conversation] = attempt
            return .claimed(offer)
        }
    }

    private func singleOffer(in attempt: Attempt) -> IncomingOffer? {
        guard let binding = attempt.binding else { return nil }
        let matches = attempt.offers.filter {
            $0.user == binding.user && $0.clientId == binding.clientId && $0.second == binding.second
        }
        guard matches.count == 1 else { return nil }
        return matches[0]
    }

}

extension NovaCallEndTracker {

    /// Which 1:1 end screen follows a terminating state. Remote decline wins over missed and no-answer.
    /// An already answered call stays „Anruf beendet“.
    public enum OneToOneEndKind: Equatable {
        case ended
        case missed
        case noAnswer
        case declined
        case none
    }

    public static func oneToOneEndKind(
        wasAnswered: Bool,
        remoteDeclined: Bool,
        isMissed: Bool,
        isNoAnswer: Bool
    ) -> OneToOneEndKind {
        if wasAnswered { return .ended }
        if remoteDeclined { return .declined }
        if isMissed { return .missed }
        if isNoAnswer { return .noAnswer }
        return .none
    }

}
