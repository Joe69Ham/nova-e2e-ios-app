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

import SwiftUI
import UIKit
import WireCommonComponents
import WireDesign
import WireDomain
import WireSyncEngine
import WireSystem
import WireTransport

protocol LandingViewControllerDelegate: AnyObject {
    func landingViewControllerDidChooseCreateAccount()
    func landingViewControllerDidChooseLogin()
    func landingViewControllerDidChooseEnterpriseLogin()
    func landingViewControllerDidChooseSSOLogin() // to remove ?
    func landingViewControllerDidChooseInfoBackend()
}

/// Landing screen for choosing how to authenticate.
final class LandingViewController: AuthenticationStepViewController {

    var backendEnvironmentProvider: () -> BackendEnvironmentProvider

    var backendEnvironment: BackendEnvironmentProvider {
        backendEnvironmentProvider()
    }

    init(backendEnvironmentProvider: @escaping () -> BackendEnvironmentProvider = { BackendEnvironment.shared }) {
        self.backendEnvironmentProvider = backendEnvironmentProvider
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - State

    weak var authenticationCoordinator: AuthenticationCoordinator?

    typealias Landing = L10n.Localizable.Landing

    var delegate: LandingViewControllerDelegate? {
        authenticationCoordinator
    }

    // MARK: - UI Elements

    private let contentView = UIView()

    private let topStack: UIStackView = {
        let stackView = UIStackView()
        stackView.distribution = .fill
        stackView.alignment = .center
        stackView.axis = .vertical

        return stackView
    }()

    private let logoView: UIImageView = {
        // Nova E2E: Wortmarke der Web-App (novae2e-wordmark-notag.png, 190 × 48 wie im Web-Ladebildschirm)
        let image = UIImage(named: "nova-wortmarke")
        let imageView = UIImageView(image: image)
        imageView.accessibilityIdentifier = "WireLogo"
        imageView.contentMode = .scaleAspectFit

        imageView.tintColor = SemanticColors.Icon.foregroundDefault
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        return imageView
    }()

    /// Nova E2E: Schild der Web-App (novae2e-schild-frei, 52 × 52) links neben der Wortmarke, wie `.nova-loader-brand`.
    private let shieldView: UIImageView = {
        let imageView = UIImageView(image: UIImage(named: "nova-schild-frei"))
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = false
        return imageView
    }()

    /// Nova E2E: `.nova-loader-brand { display: flex; align-items: center; gap: 14px }`
    private lazy var brandStack: UIStackView = {
        let stackView = UIStackView(arrangedSubviews: [shieldView, logoView])
        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.spacing = 14
        return stackView
    }()

    private let messageLabel: DynamicFontLabel = {
        let label = DynamicFontLabel(
            text: Landing.welcomeMessage,
            fontSpec: .bodyTwoSemibold,
            color: SemanticColors.Label.textDefault
        )

        label.textAlignment = .center
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        return label
    }()

    private let subMessageLabel: DynamicFontLabel = {
        let label = DynamicFontLabel(
            text: Landing.welcomeSubmessage,
            fontSpec: .mediumRegularFont,
            color: SemanticColors.Label.textDefault
        )
        label.textAlignment = .center
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        return label
    }()

    private lazy var buttonStackView: UIStackView = {
        let stackView = UIStackView()
        stackView.distribution = .fillEqually
        stackView.axis = .vertical
        stackView.spacing = 8
        stackView.alignment = .fill
        stackView.setContentCompressionResistancePriority(.required, for: .vertical)
        stackView.setContentCompressionResistancePriority(.required, for: .horizontal)

        return stackView
    }()

    private lazy var loginButton = {
        let button = ZMButton(
            style: .primaryTextButtonStyle,
            cornerRadius: 16,
            fontSpec: .buttonBigSemibold
        )
        button.accessibilityIdentifier = "Login"
        button.setTitle(Landing.Login.Button.title, for: .normal)
        button.addTarget(
            self,
            action: #selector(loginButtonTapped(_:)),
            for: .touchUpInside
        )

        return button
    }()

    private lazy var enterpriseLoginButton = {
        let button = ZMButton(
            style: .secondaryTextButtonStyle,
            cornerRadius: 16,
            fontSpec: .buttonBigSemibold
        )
        button.accessibilityIdentifier = "Enterprise Login"
        button.accessibilityLabel = L10n.Accessibility.Landing.LoginEnterpriseButton.description
        button.setTitle(Landing.Login.Enterprise.Button.title, for: .normal)
        button.addTarget(
            self,
            action: #selector(enterpriseLoginButtonTapped(_:)),
            for: .touchUpInside
        )

        return button
    }()

    private lazy var loginWithEmailButton = {
        let button = ZMButton(
            style: .primaryTextButtonStyle,
            cornerRadius: 16,
            fontSpec: .buttonBigSemibold
        )
        button.accessibilityIdentifier = "Login with email"
        button.setTitle(Landing.Login.Email.Button.title, for: .normal)
        button.addTarget(
            self,
            action: #selector(loginButtonTapped(_:)),
            for: .touchUpInside
        )

        return button
    }()

    private let createAccountInfoLabel: DynamicFontLabel = {
        let label = DynamicFontLabel(
            text: Landing.CreateAccount.infotitle,
            fontSpec: .mediumRegularFont,
            color: SemanticColors.Label.textDefault
        )
        label.textAlignment = .center
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .horizontal)

        return label
    }()

    private lazy var createAccountButton = {
        let button = ZMButton(
            style: .secondaryTextButtonStyle,
            cornerRadius: 12,
            fontSpec: .buttonSmallBold
        )
        button.accessibilityIdentifier = "Create An Account"
        button.setTitle(Landing.CreateAccount.title, for: .normal)
        button.addTarget(
            self,
            action: #selector(createAccountButtonTapped(_:)),
            for: .touchUpInside
        )

        return button
    }()

    private let loginButtonsStackView: UIStackView = {
        let stackView = UIStackView()
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.spacing = 4
        stackView.axis = .vertical
        stackView.setContentCompressionResistancePriority(.required, for: .vertical)
        stackView.setContentCompressionResistancePriority(.required, for: .horizontal)

        return stackView
    }()

    lazy var customBackendView: CustomBackendView = {
        let view = CustomBackendView()
        let tap = UITapGestureRecognizer(target: self, action: #selector(customBackendInfoViewTapped(_:)))
        view.addGestureRecognizer(tap)
        view.accessibilityIdentifier = "Custom backend information"
        return view
    }()

    @objc
    func customBackendInfoViewTapped(_: UIGestureRecognizer) {
        delegate?.landingViewControllerDidChooseInfoBackend()
    }

    // MARK: - Constraints

    var topStackTopConstraint = NSLayoutConstraint()
    var topStackTopConstraintConstant: CGFloat {
        traitCollection.horizontalSizeClass == .compact ? 42.0 : 200.0
    }

    var contentViewWidthConstraint = NSLayoutConstraint()
    var contentViewLeadingConstraint = NSLayoutConstraint()
    var contentViewTrailingConstraint = NSLayoutConstraint()

    var messageLabelLeadingConstraint = NSLayoutConstraint()
    var messageLabelTrailingConstraint = NSLayoutConstraint()
    var messageLabelLabelConstraintsConstant: CGFloat {
        traitCollection.horizontalSizeClass == .compact ? 0.0 : 72.0
    }

    var subMessageLabelLeadingConstraint = NSLayoutConstraint()
    var subMessageLabelTrailingConstraint = NSLayoutConstraint()
    var subMessageLabelConstraintsConstant: CGFloat {
        traitCollection.horizontalSizeClass == .compact ? 0.0 : 24.0
    }

    var createAccountInfoLabelTopConstraint = NSLayoutConstraint()
    var createAccountButtomBottomConstraint = NSLayoutConstraint()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = SemanticColors.View.backgroundDefault

        configureNovaBackdrop()
        configureSubviews()
        configureConstraints()

        configureAccessibilityElements()

        updateBarButtonItem()
        updateCustomBackendLabels()

        NotificationCenter.default.addObserver(
            forName: AccountManagerDidUpdateAccountsNotificationName,
            object: SessionManager.shared?.accountManager,
            queue: .main
        ) { _ in
            self.updateBarButtonItem()
        }

        NotificationCenter.default.addObserver(
            forName: BackendEnvironment.backendSwitchNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateCustomBackendLabels()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIAccessibility.post(notification: .screenChanged, argument: logoView)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        activateRightConstraint()
        setConstraintsConstants()
    }

    func configure(with featureProvider: AuthenticationFeatureProvider) {
        enterpriseLoginButton.isHidden = !featureProvider.allowDirectCompanyLogin
    }

    private func updateNovaWordmark() {
        let wordmark = UIImage(named: "nova-wortmarke")
        logoView.image = traitCollection.userInterfaceStyle == .light
            ? wordmark?.withRenderingMode(.alwaysTemplate)
            : wordmark
    }

    /// Nova E2E: ruhiger Quallen-Hintergrund hinter dem gesamten Inhalt.
    private func configureNovaBackdrop() {
        updateNovaWordmark()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: LandingViewController, _) in
            controller.updateNovaWordmark()
        }

        // Nova E2E: Zeichen-Quallen der Web-App; die eigene Variante NovaBackdropView ist abgeschaltet
        let backdropController = UIHostingController(
            rootView: NovaJelliesStyle.useWebJellies
                ? AnyView(NovaWebJellies(mode: .auth).ignoresSafeArea())
                : AnyView(NovaBackdropView())
        )
        backdropController.view.backgroundColor = .clear
        backdropController.view.isUserInteractionEnabled = false
        backdropController.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(backdropController)
        view.insertSubview(backdropController.view, at: 0)
        NSLayoutConstraint.activate([
            backdropController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            backdropController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            backdropController.view.topAnchor.constraint(equalTo: view.topAnchor),
            backdropController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        backdropController.didMove(toParent: self)
    }

    private func configureSubviews() {
        additionalSafeAreaInsets.top = -44

        topStack.addArrangedSubview(brandStack)

        view.addSubview(topStack)

        contentView.addSubview(messageLabel)
        contentView.addSubview(subMessageLabel)

        buttonStackView.addArrangedSubview(customBackendView)
        buttonStackView.addArrangedSubview(loginButton)
        buttonStackView.addArrangedSubview(enterpriseLoginButton)
        contentView.addSubview(buttonStackView)

        view.addSubview(createAccountInfoLabel)
        view.addSubview(createAccountButton)
        view.addSubview(contentView)
    }

    private func configureConstraints() {
        disableAutoresizingMaskTranslationViews()
        createAndAddConstraints()
        activateRightConstraint()
    }

    private func activateRightConstraint() {
        [
            contentViewLeadingConstraint,
            contentViewTrailingConstraint,
            createAccountButtomBottomConstraint
        ].forEach {
            $0.isActive = traitCollection.horizontalSizeClass == .compact
        }

        [
            contentViewWidthConstraint,
            createAccountInfoLabelTopConstraint
        ].forEach {
            $0.isActive = traitCollection.horizontalSizeClass != .compact
        }
    }

    private func setConstraintsConstants() {
        topStackTopConstraint.constant = topStackTopConstraintConstant
        messageLabelLeadingConstraint.constant = -messageLabelLabelConstraintsConstant
        messageLabelTrailingConstraint.constant = messageLabelLabelConstraintsConstant
        subMessageLabelLeadingConstraint.constant = -subMessageLabelConstraintsConstant
        subMessageLabelTrailingConstraint.constant = subMessageLabelConstraintsConstant
    }

    private func disableAutoresizingMaskTranslationViews() {
        [
            topStack,
            contentView,
            buttonStackView,
            createAccountButton,
            messageLabel,
            subMessageLabel,
            createAccountInfoLabel
        ].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
    }

    private func createAndAddConstraints() {

        topStackTopConstraint = topStack.topAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.topAnchor,
            constant: topStackTopConstraintConstant
        )

        contentViewWidthConstraint = contentView.widthAnchor.constraint(equalToConstant: 375)
        contentViewLeadingConstraint = contentView.leadingAnchor.constraint(
            equalTo: view.leadingAnchor,
            constant: 24
        )
        contentViewTrailingConstraint = contentView.trailingAnchor.constraint(
            equalTo: view.trailingAnchor,
            constant: -24
        )

        messageLabelLeadingConstraint = messageLabel.leadingAnchor.constraint(
            equalTo: contentView.leadingAnchor,
            constant: -messageLabelLabelConstraintsConstant
        )
        messageLabelTrailingConstraint = messageLabel.trailingAnchor.constraint(
            equalTo: contentView.trailingAnchor,
            constant: messageLabelLabelConstraintsConstant
        )

        subMessageLabelLeadingConstraint = subMessageLabel.leadingAnchor.constraint(
            equalTo: contentView.leadingAnchor,
            constant: -subMessageLabelConstraintsConstant
        )
        subMessageLabelTrailingConstraint = subMessageLabel.trailingAnchor.constraint(
            equalTo: contentView.trailingAnchor,
            constant: subMessageLabelConstraintsConstant
        )

        createAccountInfoLabelTopConstraint = createAccountInfoLabel.topAnchor.constraint(
            equalTo: buttonStackView.bottomAnchor,
            constant: 98
        )

        createAccountButtomBottomConstraint = createAccountButton.bottomAnchor.constraint(
            equalTo: view.safeAreaLayoutGuide.bottomAnchor,
            constant: -35
        )

        NSLayoutConstraint.activate([
            // top stack view
            topStackTopConstraint,
            topStack.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            // logoView
            logoView.heightAnchor.constraint(lessThanOrEqualToConstant: 48),
            logoView.widthAnchor.constraint(equalTo: logoView.heightAnchor, multiplier: 190 / 48),
            shieldView.widthAnchor.constraint(equalToConstant: 52),
            shieldView.heightAnchor.constraint(equalToConstant: 52),

            // content view,
            contentViewWidthConstraint,
            contentView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            contentView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            contentViewLeadingConstraint,
            contentViewTrailingConstraint,

            // message label
            messageLabel.topAnchor.constraint(equalTo: contentView.topAnchor),
            messageLabelLeadingConstraint,
            messageLabelTrailingConstraint,
            messageLabel.bottomAnchor.constraint(equalTo: subMessageLabel.topAnchor, constant: -16),

            // submessage label

            subMessageLabelLeadingConstraint,
            subMessageLabelTrailingConstraint,
            subMessageLabel.bottomAnchor.constraint(equalTo: buttonStackView.topAnchor, constant: -32),

            // buttons stack view
            buttonStackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            buttonStackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            buttonStackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            enterpriseLoginButton.heightAnchor.constraint(equalToConstant: 48),
            loginButton.heightAnchor.constraint(equalToConstant: 48),

            // create an label
            createAccountInfoLabelTopConstraint, // iPad
            createAccountInfoLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            createAccountInfoLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
            createAccountInfoLabel.bottomAnchor.constraint(equalTo: createAccountButton.topAnchor, constant: -8),

            // create an button
            createAccountButton.leadingAnchor.constraint(equalTo: buttonStackView.leadingAnchor),
            createAccountButton.trailingAnchor.constraint(equalTo: buttonStackView.trailingAnchor),
            createAccountButton.heightAnchor.constraint(equalToConstant: 32),
            createAccountButtomBottomConstraint // iPhone
        ])
    }

    // MARK: - Adaptivity Events

    var isCustomBackend: Bool {
        switch backendEnvironment.environmentType.value {
        case .default, .staging, .anta, .bella, .chala, .diya, .elna, .foma:
            false
        case .custom:
            true
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        if isIPadRegular() || isCustomBackend {
            topStack.spacing = 32
        } else if view.frame.height <= 640 {
            topStack.spacing = view.frame.height / 8
        } else {
            topStack.spacing = view.frame.height / 6
        }
    }

    private func updateBarButtonItem() {
        navigationItem.backButtonDisplayMode = .minimal
        if SessionManager.shared?.firstAuthenticatedAccount == nil {
            navigationItem.rightBarButtonItem = nil
        } else {
            navigationItem.rightBarButtonItem = UIBarButtonItem.closeButton(action: UIAction { [weak self] _ in
                self?.cancelButtonTapped()
            }, accessibilityLabel: L10n.Localizable.General.cancel)
        }
    }

    private var productName: String {
        guard let name = Bundle.appMainBundle.infoForKey("CFBundleDisplayName") else {
            fatal("unable to access CFBundleDisplayName")
        }
        return name
    }

    private func updateCustomBackendLabels() {
        messageLabel.text = Landing.welcomeMessage
        subMessageLabel.text = Landing.welcomeSubmessage

        switch backendEnvironment.environmentType.value {
        case let .custom(url):
            guard SecurityFlags.customBackend.isEnabled else {
                return
            }
            customBackendView.isHidden = false
            customBackendView.setBackendUrl(url)
        default:
            customBackendView.isHidden = true
        }
    }

    // MARK: - Accessibility

    private func configureAccessibilityElements() {
        logoView.isAccessibilityElement = true
        logoView.accessibilityLabel = Landing.header
        logoView.accessibilityTraits.insert(.header)
    }

    override func accessibilityPerformEscape() -> Bool {
        guard SessionManager.shared?.firstAuthenticatedAccount != nil else {
            return false
        }

        cancelButtonTapped()
        return true
    }

    // MARK: - Button tapped target

    @objc
    private func createAccountButtonTapped(_ sender: AnyObject!) {
        delegate?.landingViewControllerDidChooseCreateAccount()
    }

    @objc
    private func loginButtonTapped(_ sender: AnyObject!) {
        delegate?.landingViewControllerDidChooseLogin()
    }

    @objc
    private func enterpriseLoginButtonTapped(_ sender: AnyObject!) {
        delegate?.landingViewControllerDidChooseEnterpriseLogin()
    }

    private func cancelButtonTapped() {
        guard let account = SessionManager.shared?.firstAuthenticatedAccount else { return }
        SessionManager.shared!.select(account)
    }

    // MARK: - AuthenticationCoordinatedViewController

    func executeErrorFeedbackAction(_ feedbackAction: AuthenticationErrorFeedbackAction) {
        // no-op
    }

    func displayError(_ error: Error) {
        // no-op
    }

    func didRewindToThisView() {
        // no-op
    }
}
