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
import WireDataModel
import WireDesign
import WireSyncEngine

/// Nova E2E (N3, Joe 16.11.2026): Seite „Anrufe“ wie `NovaNav/NovaCallsView.tsx` und die Vorschau (05-anrufe.png).
/// Wire führt kein Anrufprotokoll – die Seite listet die Unterhaltungen (1:1 und Gruppen, nicht archiviert, keine offenen
/// Anfragen) mit je einem Video- und einem Sprach-Knopf. Gestartet wird über Wires `ConversationCallController`
/// (derselbe Weg wie der Anruf-Knopf im Chat, inkl. Bestätigung für Gruppen und bei laufendem Anruf).
final class NovaCallsViewController: UIViewController {

    private let userSession: UserSession
    private let onOpenConversation: (ZMConversation) -> Void
    private let onProfile: () -> Void

    private let tableView = UITableView(frame: .zero, style: .plain)
    private var conversations: [ZMConversation] = []
    private var directoryToken: Any?
    private var callController: ConversationCallController?

    init(
        userSession: UserSession,
        onOpenConversation: @escaping (ZMConversation) -> Void,
        onProfile: @escaping () -> Void
    ) {
        self.userSession = userSession
        self.onOpenConversation = onOpenConversation
        self.onProfile = onProfile
        super.init(nibName: nil, bundle: nil)
        navigationItem.title = String(localized: "nova.calls.title", defaultValue: "Calls")
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = ColorTheme.Backgrounds.surface
        NovaPage.applyHeaderAppearance(to: navigationItem)
        if NovaPage.showsProfilePearl {
            navigationItem.leftBarButtonItem = NovaPage.makeProfilePearl(userSession: userSession) { [weak self] in
                self?.onProfile()
            }
        }

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 64
        tableView.register(NovaCallCell.self, forCellReuseIdentifier: NovaCallCell.reuseIdentifier)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        tableView.tableHeaderView = makeHint()

        directoryToken = userSession.conversationDirectory.addObserver(self)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        NovaPage.applyHeaderAppearance(to: navigationController)
        reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Kopf mit dem Hinweis an die Breite anpassen (mehrzeilig)
        if let header = tableView.tableHeaderView {
            let size = header.systemLayoutSizeFitting(
                CGSize(width: tableView.bounds.width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            )
            if header.frame.height != size.height || header.frame.width != tableView.bounds.width {
                header.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: size.height)
                tableView.tableHeaderView = header
            }
        }
    }

    /// `.nova-calls__hint`: 13,5 pt, rgba(222, 228, 234, .62), Abstand 8/14/10
    private func makeHint() -> UIView {
        let container = UIView()
        let label = UILabel()
        label.text = String(
            localized: "nova.calls.hint",
            defaultValue: "Call a contact or group: with video or voice only."
        )
        label.font = .systemFont(ofSize: 13.5)
        label.textColor = NovaPage.hintColor
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10)
        ])
        return container
    }

    /// Wie `ConversationFilter.showCallControls` im Web: Unterhaltungen, in denen man anrufen kann
    private func reload() {
        conversations = userSession.conversationDirectory.conversations(by: .unarchived).filter { conversation in
            (conversation.conversationType == .oneOnOne || conversation.conversationType == .group)
                && conversation.isSelfAnActiveMember
                && conversation.isCallingSupported
        }
        if isViewLoaded { tableView.reloadData() }
    }

    private func startCall(_ conversation: ZMConversation, video: Bool) {
        // Herabgestufte Unterhaltungen: Wires Warnhinweis erscheint nur im Chat – dort öffnen statt still zu warten
        if conversation.isMLSConversationDegraded || conversation.isProteusConversationDegraded {
            onOpenConversation(conversation)
            return
        }
        let controller = ConversationCallController(conversation: conversation, target: self, userSession: userSession)
        callController = controller
        if video {
            controller.novaStartVideoCall(started: nil)
        } else {
            controller.startAudioCall(started: nil)
        }
    }

}

extension NovaCallsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        conversations.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: NovaCallCell.reuseIdentifier, for: indexPath)
        guard let callCell = cell as? NovaCallCell else { return cell }
        let conversation = conversations[indexPath.row]
        callCell.configure(conversation: conversation, isLast: indexPath.row == conversations.count - 1)
        callCell.onCall = { [weak self] video in self?.startCall(conversation, video: video) }
        return callCell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onOpenConversation(conversations[indexPath.row])
    }

}

extension NovaCallsViewController: ConversationDirectoryObserver {

    func conversationDirectoryDidChange(
        conversationDirectory: ConversationDirectoryType,
        changeInfo: ConversationDirectoryChangeInfo
    ) {
        reload()
    }

}

/// `.nova-call-row`: Bild 44, Name 16 pt halbfett #eef1f4, rechts zwei Glas-Perlen (40 pt, Symbol 20), Trennlinie .07
private final class NovaCallCell: UITableViewCell {

    static let reuseIdentifier = "NovaCallCell"

    var onCall: ((Bool) -> Void)?

    private let avatarView = ConversationAvatarView()
    private let nameLabel = UILabel()
    private let videoButton = UIButton(type: .custom)
    private let phoneButton = UIButton(type: .custom)
    private let separator = UIView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        let highlight = UIView()
        highlight.backgroundColor = UIColor(white: 1, alpha: 0.05)
        selectedBackgroundView = highlight

        avatarView.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        nameLabel.textColor = NovaPage.nameColor
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        videoButton.setImage(NovaPage.icon(.video, size: 20), for: .normal)
        NovaGlass.stylePearl(videoButton, size: 40)
        videoButton.accessibilityTraits.insert(.startsMediaSession)
        videoButton.addAction(UIAction { [weak self] _ in self?.onCall?(true) }, for: .touchUpInside)

        phoneButton.setImage(NovaPage.icon(.phone, size: 20), for: .normal)
        NovaGlass.stylePearl(phoneButton, size: 40)
        phoneButton.accessibilityTraits.insert(.startsMediaSession)
        phoneButton.addAction(UIAction { [weak self] _ in self?.onCall?(false) }, for: .touchUpInside)

        separator.backgroundColor = UIColor(white: 1, alpha: 0.07)
        separator.translatesAutoresizingMaskIntoConstraints = false

        [avatarView, nameLabel, videoButton, phoneButton, separator].forEach(contentView.addSubview)
        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            nameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 14),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: videoButton.leadingAnchor, constant: -12),

            phoneButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            phoneButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            videoButton.trailingAnchor.constraint(equalTo: phoneButton.leadingAnchor, constant: -12),
            videoButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            separator.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            separator.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(conversation: ZMConversation, isLast: Bool) {
        avatarView.configure(context: .conversation(conversation: conversation))
        let name = conversation.displayName ?? ""
        nameLabel.text = name
        separator.isHidden = isLast
        let videoLabel = String(localized: "nova.calls.video", defaultValue: "Video call")
        let voiceLabel = String(localized: "nova.calls.voice", defaultValue: "Voice call")
        videoButton.accessibilityLabel = "\(videoLabel): \(name)"
        phoneButton.accessibilityLabel = "\(voiceLabel): \(name)"
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onCall = nil
    }

}
