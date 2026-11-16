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

import UIKit
import WireLogging
import WireSystem

/// @abstract Generates the cell that displays toggle control

final class SettingsPropertyToggleCellDescriptor: SettingsPropertyCellDescriptorType {

    static let cellType: SettingsTableCellProtocol.Type = SettingsToggleCell.self

    let inverse: Bool
    var title: String {
        settingsProperty.propertyName.settingsPropertyLabelText
    }

    let identifier: String?
    var visible: Bool = true
    weak var group: (any SettingsGroupCellDescriptorType)?
    var settingsProperty: SettingsProperty

    init(settingsProperty: SettingsProperty, inverse: Bool = false, identifier: String? = .none) {
        self.settingsProperty = settingsProperty
        self.inverse = inverse
        self.identifier = identifier
    }

    func featureCell(_ cell: SettingsCellType) {
        cell.titleText = title
        if let toggleCell = cell as? SettingsToggleCell {
            var boolValue = false
            if let value = settingsProperty.value().value() as? NSNumber {
                boolValue = value.boolValue
            } else {
                boolValue = false
            }

            if inverse {
                boolValue = !boolValue
            }

            toggleCell.switchView.isOn = boolValue
            toggleCell.switchView.accessibilityLabel = identifier
            toggleCell.switchView.isEnabled = settingsProperty.enabled
            toggleCell.accessibilityTraits = .toggleButton
        }
    }

    func select(_ value: SettingsPropertyValue, sender: UIView) {
        var valueToSet = false

        if let value = value.value() {
            switch value {
            case let numberValue as NSNumber:
                valueToSet = numberValue.boolValue
            case let intValue as Int:
                valueToSet = intValue > 0
            case let boolValue as Bool:
                valueToSet = boolValue
            default:
                fatal("Unknown type: \(type(of: value))")
            }
        }

        if inverse {
            valueToSet = !valueToSet
        }

        // Nova E2E (Joe, 16.11.2026): Nachrichtenvorschau nur nach bestätigter Warnung einschalten
        if settingsProperty.propertyName == .notificationContentVisible, valueToSet == false {
            confirmNotificationPreview(sender: sender) { [self] confirmed in
                if confirmed {
                    store(valueToSet, sender: sender)
                } else if let toggle = sender as? UISwitch {
                    toggle.setOn(false, animated: true)
                }
            }
            return
        }

        store(valueToSet, sender: sender)
    }

    private func store(_ valueToSet: Bool, sender: UIView) {
        do {
            try settingsProperty.set(newValue: SettingsPropertyValue(valueToSet)) { result in
                if case .failure = result {
                    // Workaround: the toggle needs to be undone because of an async result in the logic code.
                    if let toggleCell = sender as? UISwitch {
                        toggleCell.isOn.toggle()
                    }
                }
            }
        } catch {
            WireLogger.ui.error("Cannot set property: \(error)")
        }
    }

    /// Warnung vor dem Einschalten der Vorschau; „Abbrechen“ ist die Standardtaste
    private func confirmNotificationPreview(sender: UIView, completion: @escaping (Bool) -> Void) {
        guard let presenter = sender.window?.rootViewController.map(Self.topmost) else {
            completion(false)
            return
        }
        let alert = UIAlertController(
            title: String(localized: "nova.preview.warning.title", defaultValue: "Show message previews?"),
            message: String(
                localized: "nova.preview.warning.message",
                defaultValue: "If you turn on previews, sender and message are visible on the lock screen and are stored by the operating system in Notification Center. Anyone holding your device can read them. Nova cannot prevent this."
            ),
            preferredStyle: .alert
        )
        let abbrechen = UIAlertAction(
            title: String(localized: "nova.preview.warning.cancel", defaultValue: "Cancel"),
            style: .cancel
        ) { _ in completion(false) }
        alert.addAction(abbrechen)
        alert.addAction(UIAlertAction(
            title: String(localized: "nova.preview.warning.confirm", defaultValue: "Turn on anyway"),
            style: .destructive
        ) { _ in completion(true) })
        alert.preferredAction = abbrechen
        presenter.present(alert, animated: true)
    }

    private static func topmost(_ controller: UIViewController) -> UIViewController {
        var oben = controller
        while let presented = oben.presentedViewController {
            oben = presented
        }
        return oben
    }
}
