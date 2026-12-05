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
import WireDataModel
import WireSyncEngine

protocol CallAccessoryViewControllerDelegate: AnyObject {
    func callAccessoryViewControllerDidSelectShowMore(viewController: CallAccessoryViewController)
}

final class CallAccessoryViewController: UIViewController, CallParticipantsListViewControllerDelegate {

    weak var delegate: CallAccessoryViewControllerDelegate?
    private let participantsViewController: CallParticipantsListViewController

    private let avatarView: UserImageViewContainer
    private var heroConstraints: [NSLayoutConstraint] = []
    private var filledConstraints: [NSLayoutConstraint] = []
    var onHeroImageChange: ((UIImage?) -> Void)?
    private let videoPlaceholderStatusLabel = UILabel(
        key: "video_call.camera_access.denied",
        size: .normal,
        weight: .semibold,
        color: .white
    )

    var configuration: CallInfoViewControllerInput {
        didSet {
            updateState()
        }
    }

    init(
        configuration: CallInfoViewControllerInput,
        selfUser: UserType,
        userSession: UserSession
    ) {
        self.configuration = configuration

        self.participantsViewController = CallParticipantsListViewController(
            participants: configuration.accessoryType.participants,
            showParticipants: false,
            selfUser: selfUser
        )

        self.avatarView = UserImageViewContainer(
            size: .big,
            maxSize: UserImageViewContainer.novaPadMaxSize,
            yOffset: 0,
            userSession: userSession
        )

        super.init(nibName: nil, bundle: nil)
        participantsViewController.delegate = self
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = PassthroughTouchesView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        createConstraints()
        updateState()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass else { return }
        applyLargeLayout(NovaCallLayout.prefersLarge(traitCollection))
    }

    private func setupViews() {
        addToSelf(participantsViewController)
        avatarView.isAccessibilityElement = false
        avatarView.onHeroImageChange = { [weak self] image in
            self?.onHeroImageChange?(image)
        }
        [avatarView, videoPlaceholderStatusLabel].forEach(view.addSubview)
        videoPlaceholderStatusLabel.alpha = 0.64
        videoPlaceholderStatusLabel.textAlignment = .center
        view.clipsToBounds = false
    }

    private func createConstraints() {
        participantsViewController.view.translatesAutoresizingMaskIntoConstraints = false
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        videoPlaceholderStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        filledConstraints = [
            participantsViewController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            participantsViewController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            participantsViewController.view.topAnchor.constraint(equalTo: view.topAnchor),
            participantsViewController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            avatarView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            avatarView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            avatarView.topAnchor.constraint(equalTo: view.topAnchor),
            avatarView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ]
        heroConstraints = [
            avatarView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            avatarView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            avatarView.topAnchor.constraint(equalTo: view.topAnchor),
            avatarView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ]

        NSLayoutConstraint.activate([
            videoPlaceholderStatusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoPlaceholderStatusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoPlaceholderStatusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    func applyLargeLayout(_ large: Bool) {
        avatarView.applyLargeLayout(large)
    }

    /// Split View: die Kreisgröße folgt der Fensterbreite, auch ohne Wechsel der Size-Class.
    func refreshHeroDiameter() {
        avatarView.refreshCompactDiameter()
    }

    private func updateState() {
        let designD = NovaCirclePlacement.applies(to: configuration)
        let heroUser = configuration.audioHeroUser
        let fallback = heroUser == nil && designD ? NovaCallInitials.from(name: configuration.title) : ""
        let showHero = heroUser != nil ? (!configuration.isVideoCall || designD) : !fallback.isEmpty

        switch configuration.accessoryType {
        case let .participantsList(participants):
            participantsViewController.participants = participants
        case .avatar, .none:
            break
        }

        avatarView.user = heroUser
        if showHero, heroUser == nil {
            avatarView.showFallbackInitials(fallback)
        }
        avatarView.setCallChrome(enabled: showHero)
        avatarView.setWrapsImage(showHero)
        avatarView.setPulseEnabled(showHero && configuration.state.isRinging)
        applyLargeLayout(NovaCallLayout.prefersLarge(traitCollection))

        NSLayoutConstraint.deactivate(showHero ? filledConstraints : heroConstraints)
        NSLayoutConstraint.activate(showHero ? heroConstraints : filledConstraints)

        avatarView.isHidden = showHero ? false : !configuration.accessoryType.showAvatar
        participantsViewController.view.isHidden = showHero || !configuration.accessoryType.showParticipantList
        videoPlaceholderStatusLabel.isHidden = configuration.videoPlaceholderState != .statusTextDisplayed
    }

    func callParticipantsListViewControllerDidSelectShowMore(viewController: CallParticipantsListViewController) {
        delegate?.callAccessoryViewControllerDidSelectShowMore(viewController: self)
    }

}

extension CallInfoViewControllerInput {
    /// Person im großen Kreis. Laufendes Video behält seine eigene Fläche.
    /// 1:1 vor dem Verbinden (Audio und Video) nimmt das Gegenüber, auch wenn `accessoryType` `.none` ist.
    var audioHeroUser: UserType? {
        let designDVideo = isVideoCall && NovaCirclePlacement.applies(to: self)
        guard !isVideoCall || designDVideo else { return nil }
        switch accessoryType {
        case let .avatar(user):
            let shown = user.value
            if shown.isSelfUser, let counterpart = oneOnOneAudioCounterpart {
                return counterpart
            }
            return shown
        case let .participantsList(participants):
            let users: [UserType] = participants.compactMap { row in
                guard case let .callParticipant(user, _, _) = row else { return nil }
                return user.value
            }
            if let other = users.first(where: { !$0.isSelfUser }) {
                return other
            }
            return oneOnOneAudioCounterpart ?? users.first
        case .none:
            return oneOnOneAudioCounterpart
        }
    }
}

extension CallStatusViewState {
    var isRinging: Bool {
        switch self {
        case .ringingIncoming, .ringingOutgoing:
            true
        default:
            false
        }
    }
}
