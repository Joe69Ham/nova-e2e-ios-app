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

/// Nova E2E: Quallen-Hintergrund der Chatliste (Joe, Build-10-Feedback): an/aus in den Einstellungen,
/// automatisch aus im Stromsparmodus und bei „Bewegung reduzieren“. Nur auf diesem Gerät gespeichert.
enum NovaChatListJellies {

    static let defaultsKey = "nova.chatList.jellies"
    static let didChange = Notification.Name("NovaChatListJelliesDidChange")

    /// Wahl in den Einstellungen (Standard: an)
    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: didChange, object: nil)
        }
    }

    /// Wird gerade gezeigt: an, kein Stromsparmodus, keine reduzierte Bewegung
    static var shouldShow: Bool {
        isOn && !ProcessInfo.processInfo.isLowPowerModeEnabled && !UIAccessibility.isReduceMotionEnabled
    }
}

/// Nova E2E: Einstellungen → Optionen → Chat-Darstellung: Blasenfarbe und Quallen-Hintergrund.
final class NovaChatAppearanceViewController: UITableViewController {

    private enum Section: CaseIterable {
        case bubbleSwitch
        case bubbles
        case background
    }

    /// Farbauswahl nur, wenn Blasen an sind
    private var sections: [Section] {
        NovaBubbleColor.bubblesOn ? [.bubbleSwitch, .bubbles, .background] : [.bubbleSwitch, .background]
    }

    init() {
        super.init(style: .insetGrouped)
        title = String(localized: "nova.settings.chat_appearance.title", defaultValue: "Chat Appearance")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = SemanticColors.View.backgroundDefault
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: NovaChatAppearanceViewController, _) in
            controller.tableView.reloadData()
        }
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "zelle")
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        sections.count
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .bubbles: NovaBubbleColor.allCases.count
        default: 1
        }
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch sections[section] {
        case .bubbleSwitch:
            String(localized: "nova.settings.chat_appearance.messages", defaultValue: "Messages")
        case .bubbles:
            String(localized: "nova.settings.chat_appearance.bubble_color", defaultValue: "Your bubble color")
        case .background:
            String(localized: "nova.settings.chat_appearance.background", defaultValue: "Background")
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch sections[section] {
        case .bubbleSwitch:
            String(
                localized: "nova.settings.chat_appearance.footer.bubbles",
                defaultValue: "Off: messages without bubbles, like on the web, yours on the right, others on the left. On: messages as light glass bubbles."
            )
        case .bubbles:
            String(
                localized: "nova.settings.chat_appearance.footer.bubble_color",
                defaultValue: "Your messages appear as light glass in this color. Applies only to this device."
            )
        case .background:
            String(
                localized: "nova.settings.chat_appearance.footer.background",
                defaultValue: "In Low Power Mode and when “Reduce Motion” is on, the jellyfish stay off automatically."
            )
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "zelle", for: indexPath)
        var content = cell.defaultContentConfiguration()
        cell.backgroundColor = SemanticColors.View.backgroundUserCell
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .default

        switch sections[indexPath.section] {
        case .bubbleSwitch:
            content.text = String(localized: "nova.settings.chat_appearance.bubbles", defaultValue: "Bubbles")
            let schalter = UISwitch()
            schalter.isOn = NovaBubbleColor.bubblesOn
            schalter.addAction(UIAction { [weak self] action in
                NovaBubbleColor.bubblesOn = (action.sender as? UISwitch)?.isOn ?? false
                self?.tableView.reloadData()
            }, for: .valueChanged)
            cell.accessoryView = schalter
            cell.selectionStyle = .none
        case .bubbles:
            let farbe = NovaBubbleColor.allCases[indexPath.row]
            content.text = Self.colorTitle(farbe)
            content.image = Self.swatch(farbe, traits: tableView.traitCollection)
            cell.accessoryType = farbe == NovaBubbleColor.current ? .checkmark : .none
            cell.accessibilityTraits = farbe == NovaBubbleColor.current ? [.button, .selected] : .button
        case .background:
            content.text = String(localized: "nova.settings.chat_appearance.jellies", defaultValue: "Jellyfish in chat list")
            let schalter = UISwitch()
            schalter.isOn = NovaChatListJellies.isOn
            schalter.addAction(UIAction { action in
                NovaChatListJellies.isOn = (action.sender as? UISwitch)?.isOn ?? true
            }, for: .valueChanged)
            cell.accessoryView = schalter
            cell.selectionStyle = .none
        }
        content.textProperties.color = SemanticColors.Label.textDefault
        cell.contentConfiguration = content
        cell.tintColor = SemanticColors.Label.textDefault
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard sections[indexPath.section] == .bubbles else { return }
        NovaBubbleColor.current = NovaBubbleColor.allCases[indexPath.row]
        tableView.reloadSections(IndexSet(integer: indexPath.section), with: .none)
    }

    private static func colorTitle(_ farbe: NovaBubbleColor) -> String {
        switch farbe {
        case .silber:
            String(localized: "nova.settings.chat_appearance.color.silver", defaultValue: "Silver")
        case .blau:
            String(localized: "nova.settings.chat_appearance.color.blue", defaultValue: "Blue")
        case .tuerkis:
            String(localized: "nova.settings.chat_appearance.color.turquoise", defaultValue: "Turquoise")
        case .violett:
            String(localized: "nova.settings.chat_appearance.color.violet", defaultValue: "Violet")
        case .gruen:
            String(localized: "nova.settings.chat_appearance.color.green", defaultValue: "Green")
        case .rose:
            String(localized: "nova.settings.chat_appearance.color.rose", defaultValue: "Rosé")
        case .gold:
            String(localized: "nova.settings.chat_appearance.color.gold", defaultValue: "Gold")
        }
    }

    /// kleine Glas-Blase in der Farbe als Vorschau
    private static func swatch(_ farbe: NovaBubbleColor, traits: UITraitCollection) -> UIImage {
        let size = CGSize(width: 34, height: 22)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            let pfad = UIBezierPath(roundedRect: rect, cornerRadius: 9)
            UIColor(white: traits.userInterfaceStyle == .dark ? 0.08 : 1, alpha: 1).setFill()
            pfad.fill()
            farbe.swatchFill.setFill()
            pfad.fill()
            farbe.swatchBorder.setStroke()
            pfad.lineWidth = 1
            pfad.stroke()
        }
    }
}
