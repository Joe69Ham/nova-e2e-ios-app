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

import UIKit
import WireDesign

/// Nova E2E: Einstellungen → Optionen → Datenschutz. Schalter, die nur auf diesem Gerät gelten.
final class NovaPrivacySettingsViewController: UITableViewController {

    init() {
        super.init(style: .insetGrouped)
        title = String(localized: "nova.privacy.title", defaultValue: "Privacy")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = SemanticColors.View.backgroundDefault
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "zelle")
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0
            ? String(localized: "nova.privacy.links.header", defaultValue: "Links")
            : String(localized: "nova.privacy.location.header", defaultValue: "Location")
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 0
            ? String(
                localized: "nova.privacy.links.footer",
                defaultValue: "Before a link opens, Nova shows the full address and the real domain. Applies only to this device."
            )
            : String(
                localized: "nova.privacy.location.footer",
                defaultValue: "Off: received locations are shown only as coordinates, nothing is sent to Apple or Google. On: a button opens the location in Apple Maps after a confirmation. Applies only to this device."
            )
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "zelle", for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = indexPath.section == 0
            ? String(localized: "nova.links.ask", defaultValue: "Ask before opening links")
            : String(localized: "nova.location.allow_maps", defaultValue: "Allow opening locations in Maps")
        content.textProperties.color = SemanticColors.Label.textDefault
        content.textProperties.numberOfLines = 0
        cell.contentConfiguration = content
        cell.backgroundColor = SemanticColors.View.backgroundUserCell
        cell.selectionStyle = .none
        let schalter = UISwitch()
        let istLinks = indexPath.section == 0
        schalter.isOn = istLinks ? NovaLinkPrivacy.asksBeforeOpening : NovaLocationPrivacy.allowsOpenInMaps
        schalter.accessibilityLabel = content.text
        schalter.addAction(UIAction { action in
            let an = (action.sender as? UISwitch)?.isOn ?? false
            if istLinks {
                NovaLinkPrivacy.asksBeforeOpening = an
            } else {
                NovaLocationPrivacy.allowsOpenInMaps = an
            }
        }, for: .valueChanged)
        cell.accessoryView = schalter
        return cell
    }
}
