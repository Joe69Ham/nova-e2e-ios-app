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
import WireLogging

/// Nova E2E: Wechselt den Anrufmodus (CallKit ↔ Push-Benachrichtigungen) nicht mitten in einem Anruf.
///
/// Der Moduswechsel schaltet `uiStartsAudio` von AVS und CallKit um. Mitten im Anruf hieße das: CallKit kennt den
/// laufenden Anruf nicht bzw. AVS wartet plötzlich auf eine Audio-Aktivierung, die nie kommt. Deshalb wird ein
/// gewünschter Wechsel vorgemerkt und erst angewendet, wenn kein Anruf mehr läuft.
final class CallNotificationStyleChangeGate {

    private static let logger = WireLogger.calling

    /// The style that was requested during a call and is applied once no call is in progress anymore.
    private(set) var pendingStyle: CallNotificationStyle?

    private var callStateObserverToken: AnyObject?

    private let currentStyle: () -> CallNotificationStyle
    private let isCallInProgress: () -> Bool
    private let apply: (CallNotificationStyle) -> Void
    private let observeCallStateChanges: (@escaping () -> Void) -> AnyObject

    /// - Parameters:
    ///   - currentStyle: The style that is currently applied.
    ///   - isCallInProgress: Whether a call is in progress that must not see a style change.
    ///   - apply: Applies a style (sets `SessionManager.callNotificationStyle`).
    ///   - observeCallStateChanges: Starts observing call state changes; the returned token keeps the observation alive.
    init(
        currentStyle: @escaping () -> CallNotificationStyle,
        isCallInProgress: @escaping () -> Bool,
        apply: @escaping (CallNotificationStyle) -> Void,
        observeCallStateChanges: @escaping (@escaping () -> Void) -> AnyObject
    ) {
        self.currentStyle = currentStyle
        self.isCallInProgress = isCallInProgress
        self.apply = apply
        self.observeCallStateChanges = observeCallStateChanges
    }

    /// Applies the style now, or once no call is in progress anymore if it would change the style during a call.
    func request(_ style: CallNotificationStyle) {
        if isCallInProgress() {
            if style == currentStyle() {
                // Nothing to switch. Do not re-apply during the call (it would reset the AVS audio start mode);
                // just drop a change that was deferred earlier (e.g. toggled on and back off during the call).
                pendingStyle = nil
                callStateObserverToken = nil
                return
            }
            pendingStyle = style
            if callStateObserverToken == nil {
                callStateObserverToken = observeCallStateChanges { [weak self] in
                    self?.callStateDidChange()
                }
            }
            Self.logger.info("call notification style change deferred until call ends", attributes: .safePublic)
            return
        }

        pendingStyle = nil
        callStateObserverToken = nil
        apply(style)
    }

    /// Applies a pending style once no call is in progress anymore.
    func callStateDidChange() {
        guard let pendingStyle, !isCallInProgress() else { return }

        self.pendingStyle = nil
        callStateObserverToken = nil
        Self.logger.info("applying deferred call notification style", attributes: .safePublic)
        apply(pendingStyle)
    }
}

/// Forwards every call state change in all user sessions to a closure.
///
/// Observes the raw call state notification instead of `addGlobalCallStateObserver`: that observer only fires when
/// caller and conversation can still be fetched, so the final `.terminating` of a call in a deleted or left
/// conversation would be lost and a deferred style change would never be applied.
final class CallStateChangeForwarder {

    private let onChange: () -> Void
    private var token: AnyObject?

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
        // Delivered on the main queue: the gate (and CallKit/AVS switching it triggers) is main-thread only,
        // and not every call state notification is guaranteed to be posted from the main thread.
        token = NotificationInContext.addUnboundedObserver(
            name: WireCallCenterCallStateNotification.notificationName,
            context: nil,
            queue: .main
        ) { [weak self] _ in
            self?.onChange()
        }
    }
}

extension CallState {

    /// Nova E2E: Whether a call in this state uses audio or the system call UI, so that switching between CallKit and
    /// push notifications has to wait until it ends.
    var blocksCallNotificationStyleChange: Bool {
        switch self {
        case .outgoing, .answered, .established, .establishedDataChannel, .mediaStopped:
            true
        case let .incoming(isVideo: _, shouldRing: shouldRing, degraded: _):
            shouldRing
        case .none, .terminating, .unknown:
            false
        }
    }
}
