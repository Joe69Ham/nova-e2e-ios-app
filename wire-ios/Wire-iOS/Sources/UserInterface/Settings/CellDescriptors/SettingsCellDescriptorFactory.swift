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

import avs
import Foundation
import SafariServices
import WireMainNavigationUI
import WireSettingsUI
import WireSyncEngine

struct SettingsCellDescriptorFactory {

    static let settingsDevicesCellIdentifier: String = "devices"

    var settingsPropertyFactory: SettingsPropertyFactory
    var userRightInterfaceType: UserRightInterface.Type
    var settingsCoordinator: AnySettingsCoordinator
    let localDomain: String?
    let isFederationEnabled: Bool
    let userSession: UserSession

    func rootGroup(userSession: UserSession) -> any SettingsControllerGeneratorType &
        SettingsInternalGroupCellDescriptorType {
        var rootElements: [any SettingsCellDescriptorType] = []

        #if !MULTIPLE_ACCOUNTS_DISABLED
            rootElements.append(addAccountOrTeamCell())
        #endif

        if ZMUser.selfUser()?.canManageTeam == true {
            rootElements.append(manageTeamCell())
        }

        let topSection = SettingsSectionDescriptor(cellDescriptors: rootElements)
        return SettingsGroupCellDescriptor(
            items: [topSection],
            title: L10n.Localizable.Self.profile,
            style: .plain,
            accessibilityBackButtonText: L10n.Accessibility.Settings.BackButton.description,
            settingsTopLevelMenuItem: nil,
            settingsCoordinator: settingsCoordinator,
            userSession: userSession
        )
    }

    func manageTeamCell() -> SettingsCellDescriptorType {
        SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.Settings.ManageTeam.title,
            isDestructive: false,
            presentationStyle: .modal,
            identifier: nil,
            presentationAction: { () -> (UIViewController?) in
                URL.manageTeam(source: .settings).browserControllerOrOpenExternally()
            },
            previewGenerator: nil,
            icon: .team,
            accessoryView: .externalLink,
            copiableText: nil,
            settingsTopLevelMenuItem: nil
        )
    }

    func addAccountOrTeamCell() -> any SettingsCellDescriptorType {

        let sessionManager = SessionManager.shared

        let presentationAction: () -> UIViewController? = {
            if
                let count = sessionManager?.accountManager.numberOfAccounts,
                let maxNumberAccounts = sessionManager?.maxNumberAccounts,
                count < maxNumberAccounts {
                sessionManager?.addAccount()
            } else {
                if let controller = UIApplication.shared.topmostViewController(onlyFullScreen: false) {
                    let maxNumberAccounts = sessionManager?.maxNumberAccounts ?? SessionManager.defaultMaxNumberAccounts

                    let alert = UIAlertController(
                        title: AccountLimitAlertLocalization.title(maxNumberAccounts: maxNumberAccounts),
                        message: AccountLimitAlertLocalization.message(maxNumberAccounts: maxNumberAccounts),
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(
                        title: L10n.Localizable.General.ok,
                        style: .cancel
                    ))

                    controller.present(alert, animated: true, completion: nil)
                }
            }

            return nil
        }

        return SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.Settings.AddAccountOrTeam.title,
            isDestructive: false,
            presentationStyle: .modal,
            identifier: nil,
            presentationAction: presentationAction,
            previewGenerator: nil,
            icon: .plus,
            accessoryView: .none,
            copiableText: nil,
            settingsTopLevelMenuItem: nil
        )
    }

    @MainActor
    func settingsGroup(
        isAnalyticsTrackingAvailable: Bool,
        userSession: UserSession,
        useTypeIntrinsicSizeTableView: Bool,
        mainCoordinator: some MainCoordinatorProtocol
    ) -> any SettingsControllerGeneratorType & SettingsInternalGroupCellDescriptorType {
        var topLevelElements = [
            accountGroup(
                isAnalyticsTrackingAvailable: isAnalyticsTrackingAvailable,
                userSession: userSession,
                useTypeIntrinsicSizeTableView: useTypeIntrinsicSizeTableView
            ),
            devicesCell(),
            optionsGroup,
            advancedGroup(userSession: userSession, mainCoordinator: mainCoordinator),
            helpSection(),
            aboutSection()
        ]

        if Self.novaSettingsLayout {
            // Nova E2E (Joe, 16.11.2026): Einträge wie die Web-Vorschau – Benutzerkonto, Geräte, Optionen,
            // Über Nova E²E, Support ↗. „Erweitert“ und „Hilfe“ (Wire) sind abgeschaltet, nicht gelöscht.
            // „Audio / Video“ der Vorschau hat auf dem iPhone keine Entsprechung (Mikrofon/Kamera wählt iOS).
            topLevelElements = [
                accountGroup(
                    isAnalyticsTrackingAvailable: isAnalyticsTrackingAvailable,
                    userSession: userSession,
                    useTypeIntrinsicSizeTableView: useTypeIntrinsicSizeTableView
                ),
                devicesCell(),
                optionsGroup,
                aboutSection(),
                novaSupportLink,
                novaReportAbuseLink
            ]
        }

        if userSession.selfUser.canManageTeam {
            topLevelElements.append(manageTeamLink)
        }

        if Bundle.developerModeEnabled {
            topLevelElements.append(developerGroup)
        }

        let topSection = SettingsSectionDescriptor(cellDescriptors: topLevelElements)

        return SettingsGroupCellDescriptor(
            items: [topSection],
            title: L10n.Localizable.Self.settings,
            style: .plain,
            previewGenerator: .none,
            icon: .gear,
            accessibilityBackButtonText: L10n.Accessibility.Settings.BackButton.description,
            settingsTopLevelMenuItem: nil,
            settingsCoordinator: settingsCoordinator,
            userSession: userSession
        )
    }

    func devicesCell() -> SettingsCellDescriptorType {
        SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.Settings.PrivacyAnalyticsMenu.Devices.title,
            isDestructive: false,
            presentationStyle: .navigation,
            identifier: type(of: self).settingsDevicesCellIdentifier,
            presentationAction: { [weak userSession] () -> (UIViewController?) in
                guard let userSession else { return nil }
                return ClientListViewController(
                    clientsList: .none,
                    selfClient: userSession.selfUserClient,
                    userSession: userSession,
                    contextProvider: userSession.contextProvider,
                    detailedView: true
                )
            },
            previewGenerator: { _ -> SettingsCellPreview in
                return SettingsCellPreview.badge(ZMUser.selfUser()?.clients.count ?? 0)
            },
            icon: .devices,
            copiableText: nil,
            settingsTopLevelMenuItem: .devices
        )
    }

    func soundGroupForSetting(
        _ settingsProperty: SettingsProperty,
        title: String,
        customSounds: [ZMSound],
        defaultSound: ZMSound
    ) -> any SettingsCellDescriptorType {
        let items: [ZMSound] = [ZMSound.None, defaultSound] + customSounds
        let previewPlayer = SoundPreviewPlayer(mediaManager: AVSMediaManager.sharedInstance())

        let cells: [SettingsPropertySelectValueCellDescriptor] = items.map { item in
            let playSoundAction: SettingsPropertySelectValueCellDescriptor.SelectActionType = { _ in

                switch settingsProperty.propertyName {
                case .callSoundName:
                    previewPlayer.playPreview(.ringingFromThemSound)
                case .pingSoundName:
                    previewPlayer.playPreview(.incomingKnockSound)
                case .messageSoundName:
                    previewPlayer.playPreview(.messageReceivedSound)
                default:
                    break
                }
            }

            let propertyValue = item == defaultSound ? SettingsPropertyValue.none : SettingsPropertyValue
                .string(value: item.rawValue)
            return SettingsPropertySelectValueCellDescriptor(
                settingsProperty: settingsProperty,
                value: propertyValue,
                title: item.descriptionLocalizationKey.localized,
                identifier: .none,
                selectAction: playSoundAction
            )
        }

        let section = SettingsSectionDescriptor(
            cellDescriptors: cells.map { $0 as any SettingsCellDescriptorType },
            header: L10n.Localizable.Self.Settings.SoundMenu.Ringtones.title
        )

        let previewGenerator: PreviewGeneratorType = { _ in
            let value = settingsProperty.value()

            if let stringValue = value.value() as? String,
               let enumValue = ZMSound(rawValue: stringValue) {
                return .text(enumValue.descriptionLocalizationKey.localized)
            } else {
                return .text(defaultSound.descriptionLocalizationKey.localized)
            }
        }

        return SettingsGroupCellDescriptor(
            items: [section],
            title: title,
            identifier: .none,
            previewGenerator: previewGenerator,
            accessibilityBackButtonText: L10n.Accessibility.OptionsSettings.BackButton.description,
            settingsTopLevelMenuItem: nil,
            settingsCoordinator: settingsCoordinator,
            userSession: userSession
        )
    }

    func helpSection() -> any SettingsCellDescriptorType {
        let supportButton = SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.HelpCenter.supportWebsite,
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                WireURLs.shared.support.browserControllerOrOpenExternally()
            },
            previewGenerator: .none
        )

        let contactButton = SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.HelpCenter.contactSupport,
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                WireURLs.shared.askSupportArticle.browserControllerOrOpenExternally()
            },
            previewGenerator: .none
        )

        let helpSection = SettingsSectionDescriptor(cellDescriptors: [supportButton, contactButton])

        let reportButton = SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.reportAbuse,
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                WireURLs.shared.reportAbuse.browserControllerOrOpenExternally()
            },
            previewGenerator: .none
        )

        let reportSection = SettingsSectionDescriptor(cellDescriptors: [reportButton])

        return SettingsGroupCellDescriptor(
            items: [helpSection, reportSection],
            title: L10n.Localizable.Self.helpCenter,
            style: .grouped, identifier: .none,
            previewGenerator: .none,
            icon: .settingsSupport,
            accessibilityBackButtonText: L10n.Accessibility.SupportSettings.BackButton.description,
            settingsTopLevelMenuItem: .support,
            settingsCoordinator: settingsCoordinator,
            userSession: userSession
        )
    }

    func aboutSection() -> any SettingsCellDescriptorType {

        let legalButton = SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.About.Legal.title,
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                WireURLs.shared.legal.browserControllerOrOpenExternally()
            },
            previewGenerator: .none,
            accessibilityTraits: .link
        )

        let shortVersion = Bundle.main.shortVersionString ?? "Unknown"
        let buildNumber = Bundle.main.infoDictionary?[kCFBundleVersionKey as String] as? String ?? "Unknown"

        var currentYear = NSCalendar.current.component(.year, from: Date())
        if currentYear < 2014 {
            currentYear = 2014
        }

        let version = String(format: "Version %@ (%@)", shortVersion, buildNumber)
        let copyrightInfo = String(format: L10n.Localizable.About.Copyright.title, currentYear)

        let linksSection = SettingsSectionDescriptor(
            cellDescriptors: [legalButton],
            header: nil,
            footer: "\n" + version + "\n" + copyrightInfo
        )
        let websiteButton = SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.About.Website.title,
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                WireURLs.shared.website.browserControllerOrOpenExternally()
            },
            previewGenerator: .none,
            accessibilityTraits: .link
        )

        let websiteSection = SettingsSectionDescriptor(cellDescriptors: [websiteButton])

        // Nova E2E (Joe, 15.11.2026): Aufbau wie die Web-Vorschau – Support, Nova E²E (Nutzungsbedingungen,
        // Datenschutzrichtlinie, Webseite), ganz unten „Open-Source-Lizenzen“; darunter nur Version und
        // „© 2026 AVEGANDO AI LABS LLC“. Wire-Copyright und GPL-3.0 stehen auf der Unterseite. Wire-Aufbau bleibt (Schalter).
        let items: [any SettingsSectionDescriptorType] = Self.novaAboutLayout
            ? novaAboutSections(version: version)
            : [websiteSection, linksSection]

        return SettingsGroupCellDescriptor(
            items: items,
            title: L10n.Localizable.Self.about,
            style: .grouped,
            identifier: .none,
            previewGenerator: .none,
            icon: .about,
            accessibilityBackButtonText: L10n.Accessibility.AboutSettings.BackButton.description,
            settingsTopLevelMenuItem: .about,
            settingsCoordinator: settingsCoordinator,
            userSession: userSession
        )
    }

    static let novaAboutLayout = true
    static let novaSettingsLayout = true

    /// „Support ↗“ wie in der Vorschau: öffnet die Support-Webseite direkt
    private var novaSupportLink: some SettingsCellDescriptorType {
        SettingsExternalScreenCellDescriptor(
            title: String(localized: "nova.settings.support", defaultValue: "Support"),
            isDestructive: false,
            presentationStyle: .modal,
            identifier: nil,
            presentationAction: { WireURLs.shared.support.browserControllerOrOpenExternally() },
            previewGenerator: nil,
            icon: .settingsSupport,
            accessoryView: .externalLink,
            copiableText: nil,
            settingsTopLevelMenuItem: .support
        )
    }

    /// Nova E2E (Joe, 01.12.2026): „Missbrauch melden“ direkt unter „Support“ (Apple-Richtlinie 1.2). Öffnet eine Mail an
    /// die Support-Adresse (WireURLs.reportAbuse = mailto:e2e@novaos.cloud).
    private var novaReportAbuseLink: some SettingsCellDescriptorType {
        SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.reportAbuse,
            isDestructive: false,
            presentationStyle: .modal,
            identifier: nil,
            presentationAction: { WireURLs.shared.reportAbuse.browserControllerOrOpenExternally() },
            previewGenerator: nil,
            icon: .flag,
            accessoryView: .externalLink,
            copiableText: nil,
            settingsTopLevelMenuItem: nil
        )
    }

    private func novaAboutSections(version: String) -> [any SettingsSectionDescriptorType] {
        let link = { (title: String, url: @escaping () -> URL) in
            SettingsExternalScreenCellDescriptor(
                title: title,
                isDestructive: false,
                presentationStyle: .modal,
                presentationAction: { url().browserControllerOrOpenExternally() },
                previewGenerator: .none,
                accessibilityTraits: .link
            )
        }
        let contact = SettingsExternalScreenCellDescriptor(
            title: String(localized: "nova.about.support.contact", defaultValue: "Contact support"),
            isDestructive: false,
            presentationStyle: .modal,
            presentationAction: {
                if let mail = URL(string: "mailto:\(WireEmail.shared.supportEmail)") {
                    UIApplication.shared.open(mail)
                }
                return nil
            },
            previewGenerator: .none,
            accessibilityTraits: .link
        )
        let support = SettingsSectionDescriptor(
            cellDescriptors: [
                link(String(localized: "nova.about.support.website", defaultValue: "Support website")) { WireURLs.shared.support },
                contact
            ],
            header: String(localized: "nova.about.support.title", defaultValue: "Support")
        )
        let nova = SettingsSectionDescriptor(
            cellDescriptors: [
                link(L10n.Localizable.About.Tos.title) { WireURLs.shared.legal },
                link(L10n.Localizable.About.Privacy.title) { WireURLs.shared.privacyPolicy },
                link(L10n.Localizable.About.Website.title) { WireURLs.shared.website }
            ],
            header: "Nova E²E"
        )
        let licenses = SettingsExternalScreenCellDescriptor(
            title: String(localized: "nova.licenses.title", defaultValue: "Open-source licenses"),
            isDestructive: false,
            presentationStyle: .navigation,
            presentationAction: { NovaLicensesViewController() },
            previewGenerator: .none
        )
        let licensesSection = SettingsSectionDescriptor(
            cellDescriptors: [licenses],
            header: nil,
            footer: "\n" + version + "\n" + String(localized: "nova.about.copyright", defaultValue: "© 2026 AVEGANDO AI LABS LLC")
        )
        return [support, nova, licensesSection]
    }

    private var manageTeamLink: some SettingsCellDescriptorType {
        SettingsExternalScreenCellDescriptor(
            title: L10n.Localizable.Self.Settings.ManageTeam.title,
            isDestructive: false,
            presentationStyle: .modal,
            identifier: nil,
            presentationAction: { () -> (UIViewController?) in
                BrowserViewController(url: URL.manageTeam(source: .settings))
            },
            previewGenerator: nil,
            icon: .team,
            accessoryView: .externalLink,
            copiableText: nil,
            settingsTopLevelMenuItem: nil
        )
    }

}
