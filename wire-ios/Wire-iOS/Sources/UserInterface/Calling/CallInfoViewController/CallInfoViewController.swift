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
import WireCommonComponents
import WireDesign
import WireLogging
import WireSyncEngine

protocol CallInfoViewControllerDelegate: AnyObject {
    func infoViewController(_ viewController: CallInfoViewController, perform action: CallAction)
}

protocol CallInfoViewControllerInput: CallActionsViewInputType, CallStatusViewInputType {
    var accessoryType: CallInfoViewControllerAccessoryType { get }
    var degradationState: CallDegradationState { get }
    var videoPlaceholderState: CallVideoPlaceholderState { get }
    var disableIdleTimer: Bool { get }
    /// Other person of a 1:1 audio call. Nil for groups, video, and mocks that only set `accessoryType`.
    var oneOnOneAudioCounterpart: UserType? { get }
    /// Nova E2E (30.11., Joe): 1:1-Videoanruf, Verbindung steht noch nicht – großer Profilbild-Kreis statt leerem
    /// Bildschirm (die Kamera bleibt bis zur Verbindung aus).
    var novaVideoHeroUser: UserType? { get }
}

// Workaround to make the protocol equatable, it might be possible to conform CallInfoConfiguration
// to Equatable with Swift 4.1 and conditional conformances. Right now we would have to make
// the `CallInfoRootViewController` generic to work around the `Self` requirement of
// `Equatable` which we want to avoid.
extension CallInfoViewControllerInput {
    var oneOnOneAudioCounterpart: UserType? { nil }
    var novaVideoHeroUser: UserType? { nil }

    func isEqual(toConfiguration other: CallInfoViewControllerInput) -> Bool {
        accessoryType == other.accessoryType &&
            degradationState == other.degradationState &&
            videoPlaceholderState == other.videoPlaceholderState &&
            oneOnOneAudioCounterpart?.remoteIdentifier == other.oneOnOneAudioCounterpart?.remoteIdentifier &&
            novaVideoHeroUser?.remoteIdentifier == other.novaVideoHeroUser?.remoteIdentifier &&
            permissions == other.permissions &&
            disableIdleTimer == other.disableIdleTimer &&
            canToggleMediaType == other.canToggleMediaType &&
            isMuted == other.isMuted &&
            mediaState == other.mediaState &&
            appearance == other.appearance &&
            isVideoCall == other.isVideoCall &&
            state == other.state &&
            isConstantBitRate == other.isConstantBitRate &&
            title == other.title &&
            cameraType == other.cameraType &&
            userEnabledCBR == other.userEnabledCBR &&
            callState.isEqual(toCallState: other.callState) &&
            videoGridPresentationMode == other.videoGridPresentationMode &&
            allowPresentationModeUpdates == other.allowPresentationModeUpdates &&
            isForcedCBR == other.isForcedCBR &&
            classification == other.classification
    }
}

final class CallInfoViewController: UIViewController, CallActionsViewDelegate, CallAccessoryViewControllerDelegate {

    weak var delegate: CallInfoViewControllerDelegate?

    private let stackView = UIStackView(axis: .vertical)
    private let topSpacer = UIView()
    private let bottomSpacer = UIView()
    private let statusViewController: CallStatusViewController
    private let accessoryViewController: CallAccessoryViewController
    private let actionsView = CallActionsView()
    private var arrangedForAudioHero: Bool?
    private var spacerBalance: NSLayoutConstraint?
    /// Nova E2E: Videoanruf vor Verbindung – Kreis etwas höher (oberer Abstand 60 % des unteren). Audioanrufe unverändert.
    private var spacerBalanceHigher: NSLayoutConstraint?
    private var arrangedForVideoHero: Bool?
    var onAudioHeroImageChange: ((UIImage?) -> Void)?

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

        self.statusViewController = CallStatusViewController(configuration: configuration)

        self.accessoryViewController = CallAccessoryViewController(
            configuration: configuration,
            selfUser: selfUser,
            userSession: userSession
        )

        super.init(nibName: nil, bundle: nil)
        accessoryViewController.delegate = self
        accessoryViewController.onHeroImageChange = { [weak self] image in
            self?.onAudioHeroImageChange?(image)
        }
        actionsView.delegate = self
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        createConstraints()
        updateNavigationItem()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateState()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.didSizeClassChange(from: previousTraitCollection) else { return }

        updateAccessoryView()
        updateCallChrome()
    }

    private func setupViews() {
        view.backgroundColor = .clear
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)
        stackView.alignment = .center
        stackView.distribution = .fill
        stackView.spacing = 16

        [topSpacer, bottomSpacer].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.isUserInteractionEnabled = false
            $0.setContentHuggingPriority(.defaultLow, for: .vertical)
            $0.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        }
        spacerBalance = topSpacer.heightAnchor.constraint(equalTo: bottomSpacer.heightAnchor)
        spacerBalanceHigher = topSpacer.heightAnchor.constraint(equalTo: bottomSpacer.heightAnchor, multiplier: 0.6)

        addChild(statusViewController)
        statusViewController.didMove(toParent: self)
        addChild(accessoryViewController)
        accessoryViewController.didMove(toParent: self)
        statusViewController.view.backgroundColor = .clear
        accessoryViewController.view.backgroundColor = .clear
        updateArrangement()
    }

    private func createConstraints() {
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -25),
            statusViewController.view.widthAnchor.constraint(equalTo: view.widthAnchor),

            actionsView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            actionsView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            accessoryViewController.view.widthAnchor.constraint(equalTo: view.widthAnchor)
        ])
    }

    private func updateNavigationItem() {
        let minimizeItem = UIBarButtonItem(
            icon: .downArrow,
            target: self,
            action: #selector(minimizeCallOverlay)
        )

        minimizeItem.accessibilityLabel = L10n.Localizable.Call.Actions.Label.minimizeCall
        minimizeItem.accessibilityIdentifier = "CallDismissOverlayButton"

        navigationItem.leftBarButtonItem = minimizeItem
    }

    private func updateAccessoryView() {
        let isHidden = traitCollection.verticalSizeClass == .compact && !configuration.callState.isConnected

        accessoryViewController.view.isHidden = isHidden
    }

    private func updateState() {
        WireLogger.calling.debug("updating info controller with state: \(configuration)")
        actionsView.update(with: configuration)
        statusViewController.configuration = configuration
        accessoryViewController.configuration = configuration
        updateAccessoryView()
        updateArrangement()
        updateCallChrome()
    }

    private func updateArrangement() {
        let videoHero = configuration.novaVideoHeroUser != nil
        let audioHero = !configuration.isVideoCall || videoHero
        guard arrangedForAudioHero != audioHero || arrangedForVideoHero != videoHero else { return }
        arrangedForAudioHero = audioHero
        arrangedForVideoHero = videoHero

        stackView.arrangedSubviews.forEach { stackView.removeArrangedSubview($0) }
        if audioHero {
            [topSpacer, bottomSpacer].forEach {
                if $0.superview == nil { stackView.addSubview($0) }
            }
        } else {
            [topSpacer, bottomSpacer].forEach { $0.removeFromSuperview() }
        }

        let arranged: [UIView] = audioHero
            ? [topSpacer, accessoryViewController.view, statusViewController.view, bottomSpacer, actionsView]
            : [statusViewController.view, accessoryViewController.view, actionsView]
        arranged.forEach(stackView.addArrangedSubview)
        spacerBalance?.isActive = audioHero && !videoHero
        spacerBalanceHigher?.isActive = audioHero && videoHero
        topSpacer.isHidden = !audioHero
        bottomSpacer.isHidden = !audioHero
        accessoryViewController.view.setContentHuggingPriority(audioHero ? .required : .defaultLow, for: .vertical)
        accessoryViewController.view.setContentCompressionResistancePriority(.required, for: .vertical)
        statusViewController.view.setContentHuggingPriority(.required, for: .vertical)
    }

    private func updateCallChrome() {
        let large = NovaCallLayout.prefersLarge(traitCollection)
        statusViewController.applyLargeLayout(large)
        accessoryViewController.applyLargeLayout(large)
    }

    // MARK: - Actions + Delegates

    @objc
    private func minimizeCallOverlay(_ sender: UIBarButtonItem) {
        delegate?.infoViewController(self, perform: .minimizeOverlay)
    }

    func callActionsView(_ callActionsView: CallActionsView, perform action: CallAction) {
        delegate?.infoViewController(self, perform: action)
    }

    func callAccessoryViewControllerDidSelectShowMore(viewController: CallAccessoryViewController) {
        delegate?.infoViewController(self, perform: .showParticipantsList)
    }
}
