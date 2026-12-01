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
}

// Workaround to make the protocol equatable, it might be possible to conform CallInfoConfiguration
// to Equatable with Swift 4.1 and conditional conformances. Right now we would have to make
// the `CallInfoRootViewController` generic to work around the `Self` requirement of
// `Equatable` which we want to avoid.
extension CallInfoViewControllerInput {
    var oneOnOneAudioCounterpart: UserType? { nil }

    func isEqual(toConfiguration other: CallInfoViewControllerInput) -> Bool {
        accessoryType == other.accessoryType &&
            degradationState == other.degradationState &&
            videoPlaceholderState == other.videoPlaceholderState &&
            oneOnOneAudioCounterpart?.remoteIdentifier == other.oneOnOneAudioCounterpart?.remoteIdentifier &&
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

    static let stackSpacing: CGFloat = 16
    /// Variante D (iPad): Abstand Name → Knöpfe im mittigen Block.
    static let novaCenteredActionsSpacing: CGFloat = 48
    /// Grok R2 HOCH 1: Platz für Wortmarke + „END-TO-END ENCRYPTED“ über dem Kreis (Logo oben fest).
    static let novaLogoClearance: CGFloat = 60

    /// iPad / aufgeklapptes Faltgerät hochkant oder breit, nicht compact in der Höhe.
    static func novaCentersBlock(_ traits: UITraitCollection) -> Bool {
        NovaCallLayout.prefersLarge(traits) && traits.verticalSizeClass != .compact
    }
    static let stackBottomInset: CGFloat = 25

    weak var delegate: CallInfoViewControllerDelegate?

    private let stackView = UIStackView(axis: .vertical)
    private let topSpacer = UIView()
    private let bottomSpacer = UIView()
    private let statusViewController: CallStatusViewController
    private let accessoryViewController: CallAccessoryViewController
    private let actionsView = CallActionsView()
    /// (Audio-Kreis, iPad-Block mittig) – zuletzt angeordnet.
    private var arrangedForAudioHero: (hero: Bool, centered: Bool)?
    private var spacerBalance: NSLayoutConstraint?
    private var novaCenterBalance: NSLayoutConstraint?
    private let novaVideoSpacer: UIView = {
        let spacer = UIView()
        spacer.isUserInteractionEnabled = false
        spacer.setContentHuggingPriority(.init(1), for: .vertical)
        spacer.setContentCompressionResistancePriority(.init(1), for: .vertical)
        return spacer
    }()
    private lazy var novaLogoClearanceConstraint = topSpacer.heightAnchor
        .constraint(greaterThanOrEqualToConstant: Self.novaLogoClearance)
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
        updateArrangement()
    }

    private func setupViews() {
        view.backgroundColor = .clear
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)
        stackView.alignment = .center
        stackView.distribution = .fill
        stackView.spacing = Self.stackSpacing

        [topSpacer, bottomSpacer].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.isUserInteractionEnabled = false
            $0.setContentHuggingPriority(.defaultLow, for: .vertical)
            $0.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        }
        spacerBalance = topSpacer.heightAnchor.constraint(equalTo: bottomSpacer.heightAnchor)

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
            stackView.bottomAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.bottomAnchor,
                constant: -Self.stackBottomInset
            ),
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
        var isHidden = traitCollection.verticalSizeClass == .compact && !configuration.callState.isConnected
        // Variante D · 1:1-Video: keine Zeile „Teilnehmer (2)“, Vollbild mit Name/Zeit/E2E oben links.
        if configuration.isVideoCall, case let .participantsList(list) = configuration.accessoryType, list.count <= 2 {
            isHidden = true
        }
        statusViewController.applyNovaVideoStyle(configuration.isVideoCall)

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
        let audioHero = !configuration.isVideoCall
        // Variante D: auf dem iPad bilden Kreis, Name und Knöpfe einen Block in der senkrechten Mitte
        // (Knöpfe direkt unter dem Namen, Ausgleich oben und unten gleich groß). iPhone unverändert.
        let centered = audioHero && Self.novaCentersBlock(traitCollection)
        if let arranged = arrangedForAudioHero, arranged.hero == audioHero, arranged.centered == centered { return }
        arrangedForAudioHero = (audioHero, centered)

        stackView.arrangedSubviews.forEach { stackView.removeArrangedSubview($0) }
        if audioHero {
            [topSpacer, bottomSpacer].forEach {
                if $0.superview == nil { stackView.addSubview($0) }
            }
        } else {
            [topSpacer, bottomSpacer].forEach { $0.removeFromSuperview() }
        }

        // Anruftest 02.12.: im 1:1-Video ohne Teilnehmerzeile nimmt dieser Abstandhalter den Platz,
        // sonst dehnt sich der Status und „Ende-zu-Ende-verschlüsselt“ rutscht in die Bildmitte.
        if audioHero { novaVideoSpacer.removeFromSuperview() }
        let arranged: [UIView] = if centered {
            [topSpacer, accessoryViewController.view, statusViewController.view, actionsView, bottomSpacer]
        } else if audioHero {
            [topSpacer, accessoryViewController.view, statusViewController.view, bottomSpacer, actionsView]
        } else {
            [statusViewController.view, accessoryViewController.view, novaVideoSpacer, actionsView]
        }
        arranged.forEach(stackView.addArrangedSubview)
        stackView.setCustomSpacing(
            centered ? Self.novaCenteredActionsSpacing : Self.stackSpacing, after: statusViewController.view
        )
        novaLogoClearanceConstraint.isActive = centered
        spacerBalance?.isActive = audioHero
        // iPad-Mitte: Diagnose 02.12. – `spacerBalance` wirkt im Lauf nicht (unten 0, oben der Rest; so ist auch die
        // freigegebene iPhone-Lage). Für den mittigen Block eine eigene Gleichheitsregel frisch anlegen.
        novaCenterBalance?.isActive = false
        novaCenterBalance = nil
        if centered {
            let balance = topSpacer.heightAnchor.constraint(equalTo: bottomSpacer.heightAnchor)
            balance.priority = .required - 1
            balance.isActive = true
            novaCenterBalance = balance
        }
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
