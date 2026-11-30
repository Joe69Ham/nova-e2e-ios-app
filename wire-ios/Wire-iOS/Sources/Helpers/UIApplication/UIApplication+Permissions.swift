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

import Photos
import UIKit
import WireCommonComponents

extension UIApplication: ApplicationProtocol {

    class func wr_requestOrWarnAboutMicrophoneAccess(_ grantedHandler: @escaping (_ granted: Bool) -> Void) {
        let audioPermissionsWereNotDetermined = AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined

        AVAudioSession.sharedInstance().requestRecordPermission { granted in

            DispatchQueue.main.async {
                if audioPermissionsWereNotDetermined, granted {
                    NotificationCenter.default.post(name: Notification.Name.UserGrantedAudioPermissions, object: nil)
                }
                grantedHandler(granted)
                // After the handler. Accepting a call leaves it when the microphone
                // stays denied, and that dismissal drops an alert presented on the
                // call screen. The hint waits until a stable controller can show it.
                if !granted {
                    self.wr_presentMicrophoneSettingsHint()
                }
            }
        }
    }

    class func wr_requestOrWarnAboutVideoAccess(_ grantedHandler: @escaping (_ granted: Bool) -> Void) {
        UIApplication.wr_requestVideoAccess { granted in
            DispatchQueue.main.async {
                // Nova E2E (Fehler 7, 30.11.): Ergebnis sofort und genau einmal melden, unabhängig vom Hinweis.
                // Vorher kam „abgelehnt“ erst über den Knopf des Hinweises; konnte der Hinweis nicht erscheinen
                // (z. B. über dem Anrufbildschirm), wartete der Aufrufer ewig.
                grantedHandler(granted)
                if !granted {
                    self.wr_warnAboutCameraPermission(withCompletion: nil)
                }
            }
        }
    }

    static func wr_requestOrWarnAboutPhotoLibraryAccess(_ grantedHandler: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                switch status {
                case .restricted:
                    self.wr_warnAboutPhotoLibraryRestricted()
                    grantedHandler(false)
                case .denied,
                     .notDetermined:
                    self.wr_warnAboutPhotoLibaryDenied()
                    grantedHandler(false)
                case .authorized:
                    grantedHandler(true)
                case .limited:
                    fallthrough
                @unknown default:
                    break
                }
            }
        }
    }

    class func wr_requestVideoAccess(_ grantedHandler: @escaping (_ granted: Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                grantedHandler(granted)
            }
        }
    }

    private class func wr_warnAboutCameraPermission(withCompletion completion: ((UIAlertAction) -> Void)?) {
        let currentResponder = UIResponder.currentFirst
        (currentResponder as? UIView)?.endEditing(true)

        let alert = UIAlertController.cameraPermissionAlert(completion: completion)

        if let appDelegate = UIApplication.shared.delegate as? AppDelegate,
           var presenter = appDelegate.mainWindow?.rootViewController {
            // Nova E2E: über dem obersten gezeigten Bildschirm (z. B. Anrufbildschirm) zeigen, sonst verwirft
            // UIKit den Hinweis, weil der Wurzel-Controller schon etwas zeigt.
            while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
                presenter = presented
            }
            if !(presenter is UIAlertController) {
                presenter.present(alert, animated: true)
            }
        }
    }

    class func wr_isMicrophoneAccessDenied() -> Bool {
        AVAudioSession.sharedInstance().recordPermission == .denied
    }

    /// Settings hint for a microphone the user already denied.
    ///
    /// The existing alert (`Later` / Open Settings) opens `UIApplication.openSettingsURLString`.
    /// Presenting it on the window root fails while the call modal is up, which is the
    /// silent failure on accept. Wait until the app is active and the host can present.
    /// In-app accept dismisses the call screen first; CallKit keeps it, so that path
    /// passes `allowOverCallScreen` and shows the hint on the call as soon as the app is active.
    class func wr_presentMicrophoneSettingsHint(allowOverCallScreen: Bool = false, attempt: Int = 0) {
        guard !ProcessInfo.processInfo.isRunningTests else { return }
        guard AVAudioSession.sharedInstance().recordPermission == .denied else { return }

        func retryOrGiveUp() {
            if attempt < 8 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    UIApplication.wr_presentMicrophoneSettingsHint(
                        allowOverCallScreen: allowOverCallScreen,
                        attempt: attempt + 1
                    )
                }
                return
            }
            guard !allowOverCallScreen else {
                // Nova E2E: do not drop the hint after ~6 s (e.g. UI still busy after accepting a call):
                // show it the next time the app becomes active instead.
                wr_presentMicrophoneSettingsHintWhenNextActive()
                return
            }
            UIApplication.wr_presentMicrophoneSettingsHint(allowOverCallScreen: true, attempt: 0)
        }

        guard UIApplication.shared.applicationState == .active else {
            retryOrGiveUp()
            return
        }

        guard
            let host = UIApplication.shared.topmostViewController(onlyFullScreen: false),
            host.viewIfLoaded?.window != nil,
            !host.isBeingDismissed,
            !host.isBeingPresented,
            !(host is UIAlertController),
            host.presentedViewController == nil
        else {
            retryOrGiveUp()
            return
        }

        if host.containsCallScreen, !allowOverCallScreen {
            retryOrGiveUp()
            return
        }

        cancelMicrophoneSettingsHintRetry()
        host.present(UIAlertController.microphonePermissionAlert, animated: true)
    }

    /// One pending retry of the microphone settings hint (at most one observer at a time).
    private static var microphoneSettingsHintRetryToken: NSObjectProtocol?
    /// The hint is only caught up shortly after the event that needed it (e.g. accepting a call), not days later.
    private static var microphoneSettingsHintRetryUntil: Date?
    private static let microphoneSettingsHintRetryWindow: TimeInterval = 10 * 60

    private class func wr_presentMicrophoneSettingsHintWhenNextActive() {
        let now = Date()
        if microphoneSettingsHintRetryUntil == nil {
            microphoneSettingsHintRetryUntil = now.addingTimeInterval(microphoneSettingsHintRetryWindow)
        }
        guard let until = microphoneSettingsHintRetryUntil, now <= until else {
            // Window over: give up completely (no observer left behind); a later denial opens a new window.
            cancelMicrophoneSettingsHintRetry()
            return
        }
        if UIApplication.shared.applicationState == .active {
            // Already active: there will be no didBecomeActive. Try again as soon as the host is free (every 2 s,
            // bounded by the window); each try goes straight to the over-call-screen attempt.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                UIApplication.wr_presentMicrophoneSettingsHint(allowOverCallScreen: true, attempt: 8)
            }
            return
        }
        guard microphoneSettingsHintRetryToken == nil else { return }
        microphoneSettingsHintRetryToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            if let token = microphoneSettingsHintRetryToken {
                NotificationCenter.default.removeObserver(token)
                microphoneSettingsHintRetryToken = nil
            }
            UIApplication.wr_presentMicrophoneSettingsHint()
        }
    }

    private class func cancelMicrophoneSettingsHintRetry() {
        microphoneSettingsHintRetryUntil = nil
        if let token = microphoneSettingsHintRetryToken {
            NotificationCenter.default.removeObserver(token)
            microphoneSettingsHintRetryToken = nil
        }
    }

    private class func wr_warnAboutPhotoLibraryRestricted() {
        let alert = UIAlertController(
            title: L10n.Localizable.Library.Alert.PermissionWarning.title,
            message: L10n.Localizable.Library.Alert.PermissionWarning.Restrictions.explaination,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(
            title: L10n.Localizable.General.ok,
            style: .cancel
        ))

        if let appDelegate = UIApplication.shared.delegate as? AppDelegate,
           let rootViewController = appDelegate.mainWindow?.rootViewController {
            rootViewController.present(alert, animated: true)
        }
    }

    private class func wr_warnAboutPhotoLibaryDenied() {
        let alert = UIAlertController.photoLibraryPermissionAlert

        if let appDelegate = UIApplication.shared.delegate as? AppDelegate,
           let rootViewController = appDelegate.mainWindow?.rootViewController {
            rootViewController.present(alert, animated: true)
        }
    }
}
