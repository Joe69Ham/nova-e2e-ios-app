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

import CoreData
import UIKit
import WireDataModel
import WireDesign
import WireSyncEngine

/// Nova E2E (N4, Joe 16.11.2026): Seite „Kontakte“ wie die Vorschau (06-kontakte.png): eine Kopfzeile, Suchfeld
/// „Personen suchen“ (filtert die Liste hier auf dem Gerät nach Name und Benutzername), Abschnitt „Kontakte“ mit den
/// verbundenen Personen (Bild, Name, @Benutzername). Antippen öffnet den 1:1-Chat. Kein Netzwerk, keine Server-Suche.
final class NovaContactsViewController: UIViewController {

    private let userSession: UserSession
    private let viewContext: NSManagedObjectContext
    private let onOpenConversation: (ZMConversation) -> Void
    private let onProfile: () -> Void

    private let searchField = UITextField()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private var contacts: [ZMUser] = []
    private var shown: [ZMUser] = []

    init(
        userSession: UserSession,
        viewContext: NSManagedObjectContext,
        onOpenConversation: @escaping (ZMConversation) -> Void,
        onProfile: @escaping () -> Void
    ) {
        self.userSession = userSession
        self.viewContext = viewContext
        self.onOpenConversation = onOpenConversation
        self.onProfile = onProfile
        super.init(nibName: nil, bundle: nil)
        navigationItem.title = String(localized: "nova.contacts.title", defaultValue: "Contacts")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NovaPageBackground.install(in: view)
        NovaPage.applyHeaderAppearance(to: navigationItem)
        if NovaPage.showsProfilePearl {
            navigationItem.leftBarButtonItem = NovaPage.makeProfilePearl(userSession: userSession) { [weak self] in
                self?.onProfile()
            }
        }

        // Suchfeld als Glas (wie die Chatliste), Lupe links, „Personen suchen“
        let placeholder = String(localized: "nova.contacts.search", defaultValue: "Search people")
        searchField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: NovaPage.hintColor]
        )
        searchField.font = .systemFont(ofSize: 17)
        searchField.returnKeyType = .search
        searchField.clearButtonMode = .whileEditing
        searchField.autocorrectionType = .no
        searchField.autocapitalizationType = .none
        searchField.accessibilityLabel = placeholder
        NovaGlass.styleSearchField(searchField)
        let lens = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        lens.tintColor = NovaPage.nameColor
        lens.contentMode = .center
        lens.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        searchField.leftView = lens
        searchField.leftViewMode = .always
        searchField.delegate = self
        searchField.addAction(UIAction { [weak self] _ in self?.applyFilter() }, for: .editingChanged)
        searchField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchField)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.keyboardDismissMode = .onDrag
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 64
        tableView.sectionHeaderTopPadding = 0
        tableView.register(NovaContactCell.self, forCellReuseIdentifier: NovaContactCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            searchField.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchField.heightAnchor.constraint(equalToConstant: 42),

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 12),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        NovaPage.applyHeaderAppearance(to: navigationController)
        reload()
    }

    /// Verbundene Personen (Kontaktanfrage angenommen), ohne Dienste und gelöschte Konten, nach Namen sortiert
    private func reload() {
        let request = NSFetchRequest<ZMUser>(entityName: ZMUser.entityName())
        request.predicate = ZMUser.predicateForConnectedUsers(withSearch: "")
        let users = (try? viewContext.fetch(request)) ?? []
        contacts = users
            .filter { !$0.isSelfUser && !$0.isBot && !$0.isAccountDeleted }
            .sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending }
        applyFilter()
    }

    private func applyFilter() {
        let query = (searchField.text ?? "").trimmingCharacters(in: .whitespaces)
        if query.isEmpty {
            shown = contacts
        } else {
            let needle = query.hasPrefix("@") ? String(query.dropFirst()) : query
            let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
            shown = contacts.filter { user in
                (user.name ?? "").range(of: needle, options: options) != nil
                    || (user.handle ?? "").range(of: needle, options: options) != nil
            }
        }
        if isViewLoaded { tableView.reloadData() }
    }

}

extension NovaContactsViewController: UITextFieldDelegate {

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

}

extension NovaContactsViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int {
        1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        shown.count
    }

    /// Abschnitt „Kontakte“: Überschrift klein und fett, darunter eine feine Linie über die ganze Breite
    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard !shown.isEmpty else { return nil }
        let header = UIView()
        header.backgroundColor = .clear
        let label = UILabel()
        label.text = String(localized: "nova.contacts.section", defaultValue: "Contacts")
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = NovaWebColors.adaptive(light: 0x424A52, dark: 0xFFFFFF, darkAlpha: 0.78)
        label.accessibilityTraits = .header
        label.translatesAutoresizingMaskIntoConstraints = false
        let line = UIView()
        line.backgroundColor = NovaWebColors.glass(alpha: 0.22)
        line.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(label)
        header.addSubview(line)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 24),
            label.centerYAnchor.constraint(equalTo: header.centerYAnchor, constant: -1),
            line.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: header.bottomAnchor),
            line.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale)
        ])
        return header
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        shown.isEmpty ? 0 : 44
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: NovaContactCell.reuseIdentifier, for: indexPath)
        (cell as? NovaContactCell)?.configure(user: shown[indexPath.row], userSession: userSession)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        searchField.resignFirstResponder()
        guard let conversation = shown[indexPath.row].oneOnOneConversation else { return }
        onOpenConversation(conversation)
    }

}

/// Zeile: Bild 28, Name 17 pt weiß, darunter @Benutzername 13 pt grau, feine Linie ab dem Namen
private final class NovaContactCell: UITableViewCell {

    static let reuseIdentifier = "NovaContactCell"

    private let avatar = UserImageView(size: .small)
    private let nameLabel = UILabel()
    private let handleLabel = UILabel()
    private let separator = UIView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        let highlight = UIView()
        highlight.backgroundColor = NovaWebColors.glass(alpha: 0.05)
        selectedBackgroundView = highlight

        avatar.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 17)
        nameLabel.textColor = NovaPage.titleColor
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        handleLabel.font = .systemFont(ofSize: 13)
        handleLabel.textColor = NovaPage.hintColor
        handleLabel.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = NovaWebColors.glass(alpha: 0.07)
        separator.translatesAutoresizingMaskIntoConstraints = false

        let texts = UIStackView(arrangedSubviews: [nameLabel, handleLabel])
        texts.axis = .vertical
        texts.spacing = 2
        texts.translatesAutoresizingMaskIntoConstraints = false

        [avatar, texts, separator].forEach(contentView.addSubview)
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 25),
            avatar.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 28),
            avatar.heightAnchor.constraint(equalToConstant: 28),

            texts.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 69),
            texts.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16),
            texts.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: texts.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(user: ZMUser, userSession: UserSession) {
        avatar.userSession = userSession
        avatar.user = user
        nameLabel.text = user.name
        let handle = user.handle ?? ""
        handleLabel.text = handle.isEmpty ? nil : "@\(handle)"
        handleLabel.isHidden = handle.isEmpty
        accessibilityLabel = [user.name, handleLabel.text].compactMap(\.self).joined(separator: ", ")
    }

}
