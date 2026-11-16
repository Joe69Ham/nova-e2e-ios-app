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
import NeedleFoundation
import UserNotifications
import WireDataModel
import WireFoundation
import WireLogging
import WireNetwork

/// The flow for processing notification requests received
/// in the notification service extension.

final class NSEFlow: BootstrapComponent {

    enum Failure: Error {

        case accountNotFound(UUID)
    }

    public let currentBuildNumber: String
    public let appContainerURL: URL
    public let accountDataURL: URL
    public let accountManager: AccountManager
    public let backendStore: BackendEnvironmentStore
    public let sharedUserDefaults: UserDefaults
    public let cookieEncryptionKey: Data
    public let minTLSVersion: WireNetwork.TLSVersion
    public let preferredAPIVersion: WireNetwork.APIVersion?

    // TODO: [WPB-19778] use to check app version migration
    private let currentAppVersion: String
    private var scopesByAccount = [Account: NSEUserScope]()
    private let backgroundTaskExecuter = PassthroughTaskExecuter()

    init(
        currentAppVersion: String,
        currentBuildNumber: String,
        appContainerURL: URL,
        sharedUserDefaults: UserDefaults,
        cookieEncryptionKey: Data,
        minTLSVersion: String?,
        preferredAPIVersion: UInt?
    ) throws {
        self.currentAppVersion = currentAppVersion
        self.currentBuildNumber = currentBuildNumber
        self.appContainerURL = appContainerURL
        self.sharedUserDefaults = sharedUserDefaults
        self.cookieEncryptionKey = cookieEncryptionKey
        self.minTLSVersion = WireNetwork.TLSVersion.minVersionFrom(minTLSVersion)
        self.preferredAPIVersion = preferredAPIVersion.flatMap {
            WireNetwork.APIVersion(rawValue: $0)
        }

        let accountURLs = AccountURLs(root: appContainerURL)
        self.accountDataURL = accountURLs.accountData
        self.accountManager = try AccountManager(
            currentAppVersion: currentAppVersion,
            directory: accountURLs.accounts
        )
        self.backendStore = try BackendEnvironmentStore(directory: accountDataURL)
    }

    func start(
        request: UNNotificationRequest,
        contentHandler: @escaping (UNNotificationContent) -> Void
    ) async throws {
        // Get account.
        let payload: NotificationPayload
        do {
            payload = try ProcessNotificationRequestUseCase().invoke(request: request)
        } catch {
            // Nova E2E (Übergabe Push, Aufgabe 3): inhaltsloser Push `{"v":1}` ohne Nutzer und Ereignis-ID –
            // für alle Konten auf dem Gerät die neuen Ereignisse abholen und lokal entschlüsseln.
            guard NovaContentFreePush.matches(request) else { throw error }
            try await processAllAccounts(contentHandler: contentHandler)
            return
        }

        guard let account = accountManager.account(with: payload.userID) else {
            throw Failure.accountNotFound(payload.userID)
        }

        // Continue with user.
        let userScope = userScope(for: account)
        try await userScope.processPayload(
            eventID: payload.eventID,
            contentHandler: contentHandler
        )
    }

    // MARK: - Nova E2E: inhaltsloser Push

    /// Verarbeitet nacheinander alle Konten. Angezeigt wird die erste echte Mitteilung; gibt es keine (nur stille
    /// Ereignisse wie Lesebestätigungen), eine lautlose Mitteilung, die die App beim Öffnen wieder entfernt.
    /// Ohne Filter-Berechtigung muss die Erweiterung immer etwas anzeigen.
    private func processAllAccounts(
        contentHandler: @escaping (UNNotificationContent) -> Void
    ) async throws {
        let sammler = NovaContentFreePush.Collector()
        for account in accountManager.accounts {
            let scope = NSEUserScope(
                parent: self,
                account: account,
                backgroundTaskExecuter: backgroundTaskExecuter
            )
            do {
                try await scope.processPayload(eventID: UUID()) { inhalt in
                    sammler.offer(inhalt)
                }
            } catch {
                WireLogger.notifications.warn(
                    "content-free push: account failed: \(String(describing: error))",
                    attributes: .newNSE, .safePublic
                )
            }
        }
        contentHandler(sammler.result ?? NovaContentFreePush.passiveContent())
    }

    // MARK: - Children

    private func userScope(for account: Account) -> NSEUserScope {
        shared {
            NSEUserScope(
                parent: self,
                account: account,
                backgroundTaskExecuter: backgroundTaskExecuter
            )
        }
    }

}

/// Nova E2E: inhaltsloser Push der Nova-Push-Brücke (`{"aps":{…,"mutable-content":1},"v":1}`, ohne Nutzer, ohne ID).
enum NovaContentFreePush {

    /// Gruppe der lautlosen Mitteilungen; die App entfernt sie beim Öffnen
    static let silentThread = "nova.silent"

    static func matches(_ request: UNNotificationRequest) -> Bool {
        let info = request.content.userInfo
        return info["v"] != nil && info["data"] == nil
    }

    /// Lautlos und ohne Inhalt: für stille Ereignisse (Lesebestätigung, Reaktion, Schlüsselwechsel)
    static func passiveContent() -> UNNotificationContent {
        let inhalt = UNMutableNotificationContent()
        inhalt.body = "Nova E²E"
        inhalt.sound = nil
        inhalt.interruptionLevel = .passive
        inhalt.threadIdentifier = silentThread
        return inhalt
    }

    /// Nimmt die erste Mitteilung mit Text an
    final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var erste: UNNotificationContent?

        func offer(_ inhalt: UNNotificationContent) {
            lock.lock()
            defer { lock.unlock() }
            guard erste == nil, !(inhalt.title.isEmpty && inhalt.body.isEmpty) else { return }
            erste = inhalt
        }

        var result: UNNotificationContent? {
            lock.lock()
            defer { lock.unlock() }
            return erste
        }
    }
}

