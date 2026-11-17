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
import WireCommonComponents
import WireSyncEngine

/// Handles the notification informing the user that backups are ready to be imported.

final class AuthenticationBackupReadyEventHandler: AuthenticationEventHandler {

    weak var statusProvider: AuthenticationStatusProvider?

    func handleEvent(
        currentStep: AuthenticationFlowStep,
        context: Bool
    ) -> [AuthenticationCoordinatorAction]? {
        let existingAccount = context

        // Automatically complete the backup for @fastLogin automation
        guard AutomationHelper.sharedHelper.automationEmailCredentials == nil else {
            return [.showLoadingView, .configureNotifications, .completeBackupStep(didSucceed: nil)]
        }

        // Get the signed-in user credentials
        let authenticationCredentials: UserCredentials?

        switch currentStep {
        case let .authenticateEmailCredentials(credentials):
            authenticationCredentials = credentials
        case .companyLogin:
            authenticationCredentials = nil
        case .noHistory:
            return [.hideLoadingView]
        default:
            return nil
        }

        // Nova E2E (Joe, 17.11.2026): das Gerät sofort registrieren (wie die Web-App), nicht erst nach „OK“ auf dem
        // Hinweis. Sonst gibt es während des Hinweises noch keinen Empfänger auf diesem Gerät, und Nachrichten aus dieser
        // Zeit kommen hier nie an. Der Hinweis erscheint danach einmal als Information in der Chatliste.
        _ = authenticationCredentials
        NovaNoHistoryHint.schedule(existingAccount ? .loggedOut : .newDevice)
        return [.showLoadingView, .configureNotifications, .completeBackupStep(didSucceed: nil)]
    }

}
