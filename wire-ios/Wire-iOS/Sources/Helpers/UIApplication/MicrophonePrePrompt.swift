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

import AVFoundation
import CallKit
import UIKit
import WireSyncEngine

/// Whether the microphone may still be requested. A denial, a restriction and an existing grant stay quiet.
enum MicrophoneAuthorizationState: Equatable {
    case notDetermined
    case restricted
    case denied
    case granted

    init(captureStatus: AVAuthorizationStatus) {
        switch captureStatus {
        case .notDetermined:
            self = .notDetermined
        case .restricted:
            self = .restricted
        case .denied:
            self = .denied
        case .authorized:
            self = .granted
        @unknown default:
            self = .restricted
        }
    }

    init(recordPermission: AVAudioSession.RecordPermission) {
        switch recordPermission {
        case .undetermined:
            self = .notDetermined
        case .denied:
            self = .denied
        case .granted:
            self = .granted
        @unknown default:
            self = .restricted
        }
    }

    /// `AVAudioSession.recordPermission`: undetermined is the only state that may still be asked.
    static var microphone: MicrophoneAuthorizationState {
        MicrophoneAuthorizationState(recordPermission: AVAudioSession.sharedInstance().recordPermission)
    }
}

/// One short explanation per process launch, after sign-in, while the app is active and no call UI is up.
struct MicrophoneLaunchPrompt: Equatable {
    private(set) var hasOfferedThisLaunch = false

    func shouldOffer(
        state: MicrophoneAuthorizationState,
        isAuthenticated: Bool,
        isApplicationActive: Bool,
        isCallInterfaceVisible: Bool
    ) -> Bool {
        guard isAuthenticated, isApplicationActive, !isCallInterfaceVisible else { return false }
        guard !hasOfferedThisLaunch else { return false }
        return MicrophonePrePrompt.shouldAsk(state)
    }

    mutating func markOffered() {
        hasOfferedThisLaunch = true
    }
}

enum MicrophonePrePrompt {

    /// Ask only while the system has not decided. After a denial the prompt does not return.
    static func shouldAsk(_ state: MicrophoneAuthorizationState) -> Bool {
        state == .notDetermined
    }
}

enum MicrophonePrePromptPresenter {

    /// The pre-prompt currently on screen. Weak, so a prompt that failed to present or was dismissed from outside
    /// (account switch, app lock) no longer counts as presenting and cannot block the offer until the next launch.
    private static weak var presentedAlert: UIAlertController?
    private static var isPresenting: Bool {
        presentedAlert?.presentingViewController != nil
    }

    private static var launchPrompt = MicrophoneLaunchPrompt()
    /// 5 quick retries (0.4 s), then 15 slow ones (2 s).
    private static let maxPresentAttempts = 20
    private static let callKitObserver = CXCallObserver()

    /// Signed-in launch, and a return to the foreground. At most one offer per process;
    /// a call or the CallKit screen postpones it instead of consuming that offer.
    static func offerOnLaunchIfNeeded(isAuthenticated: Bool, isApplicationActive: Bool) {
        guard !ProcessInfo.processInfo.isRunningTests else { return }
        guard launchPrompt.shouldOffer(
            state: .microphone,
            isAuthenticated: isAuthenticated,
            isApplicationActive: isApplicationActive,
            isCallInterfaceVisible: isCallInterfaceVisible()
        ) else { return }

        launchPrompt.markOffered()
        presentIfNeeded()
    }

    static func isCallInterfaceVisible() -> Bool {
        if ZMUserSession.shared()?.isCallOngoing == true {
            return true
        }
        if callKitObserver.calls.contains(where: { !$0.hasEnded }) {
            return true
        }

        var controller = UIApplication.shared.topmostViewController(onlyFullScreen: false)
        while let current = controller {
            if current.containsCallScreen {
                return true
            }
            controller = current.presentingViewController
        }
        return false
    }

    static func presentIfNeeded(attempt: Int = 0) {
        guard !ProcessInfo.processInfo.isRunningTests else { return }
        guard MicrophonePrePrompt.shouldAsk(.microphone) else { return }
        if isCallInterfaceVisible() {
            // The call appeared after the offer was counted. Put the one launch offer back.
            if !isPresenting {
                launchPrompt = MicrophoneLaunchPrompt()
            }
            return
        }
        guard !isPresenting else { return }

        // A retry may run up to ~30 s after the offer: the user may have signed out, locked the app or left it.
        if attempt > 0 {
            guard
                let session = ZMUserSession.shared(),
                !session.isLocked,
                UIApplication.shared.applicationState == .active
            else {
                launchPrompt = MicrophoneLaunchPrompt()
                return
            }
        }

        guard
            let host = UIApplication.shared.topmostViewController(onlyFullScreen: false),
            host.viewIfLoaded?.window != nil,
            !host.isBeingDismissed,
            !host.isBeingPresented,
            !(host is UIAlertController),
            host.presentedViewController == nil
        else {
            // Host busy (another alert, a transition): retry quickly at first, then every 2 s for about half a minute,
            // so a short foreign alert does not push the offer to the next foreground.
            guard attempt < Self.maxPresentAttempts else {
                launchPrompt = MicrophoneLaunchPrompt()
                return
            }
            let delay: TimeInterval = attempt < 5 ? 0.4 : 2
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                presentIfNeeded(attempt: attempt + 1)
            }
            return
        }

        let alert = UIAlertController(
            title: L10n.Localizable.Call.Microphone.Preprompt.title,
            message: L10n.Localizable.Call.Microphone.Preprompt.message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: L10n.Localizable.General.confirm, style: .default) { _ in
            requestSystemPermissionIfStillUndecided()
        })
        presentedAlert = alert
        host.present(alert, animated: true)
    }

    private static func requestSystemPermissionIfStillUndecided() {
        guard MicrophonePrePrompt.shouldAsk(.microphone) else { return }

        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                guard granted else { return }
                NotificationCenter.default.post(name: Notification.Name.UserGrantedAudioPermissions, object: nil)
            }
        }
    }
}

extension UIViewController {

    /// True when this controller is the in-app call screen, or is presenting it.
    var containsCallScreen: Bool {
        if self is CallViewController || self is CallingBottomSheetViewController {
            return true
        }
        if children.contains(where: \.containsCallScreen) {
            return true
        }
        return presentedViewController?.containsCallScreen ?? false
    }
}
