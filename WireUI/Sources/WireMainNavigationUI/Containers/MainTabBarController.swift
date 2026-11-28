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
import WireDesign
import WireLocators

// TODO: [WPB-11448] Bug: The call screen doesn't rotate to landscape

/// A subclass of `UITabBarController` which configures its `viewControllers` property to match
/// ``MainTabBarControllerContent``'s cases. After initialization each tab contains an empty navigation controller.
public final class MainTabBarController<

    ConversationListUI: MainConversationListUIProtocol,
    ConversationUI: MainConversationUIProtocol

>: UITabBarController, MainTabBarControllerProtocol {

    public typealias ArchiveUI = UIViewController
    public typealias SettingsUI = UIViewController
    public typealias MeetingsUI = UIViewController
    public typealias FilesUI = UIViewController

    // MARK: - Public Properties

    public var conversationListUI: ConversationListUI? {
        get { _conversationListUI }
        set { setConversationListUI(newValue, animated: false) }
    }

    public var archiveUI: ArchiveUI? {
        get { _archiveUI }
        set { setArchiveUI(newValue, animated: false) }
    }

    public var meetingsUI: MeetingsUI? {
        get { _meetingsUI }
        set { setMeetingsUI(newValue, animated: false) }
    }

    public var settingsUI: SettingsUI? {
        get { _settingsUI }
        set { setSettingsUI(newValue, animated: false) }
    }

    public var conversationUI: ConversationUI? {
        get { _conversationUI }
        set { setConversationUI(newValue, animated: false) }
    }

    public var settingsContentUI: UIViewController? {
        get { _settingsContentUI }
        set { setSettingsContentUI(newValue, animated: false) }
    }

    public var filesUI: UIViewController? {
        get { _filesUI }
        set { setFilesUI(newValue, animated: false) }
    }

    /// The currently selected tab's content identity.
    ///
    /// Backed by ``orderedContents`` rather than the enum's `rawValue` directly:
    /// which tabs are installed depends on feature flags (files, meetings), so
    /// the physical index of a content drifts from its raw value whenever one of
    /// them is off. Setting a content that isn't currently installed no-ops
    /// rather than selecting the wrong tab.
    public var selectedContent: MainTabBarControllerContent {
        get {
            orderedContents.indices.contains(selectedIndex)
                ? orderedContents[selectedIndex]
                : .conversations
        }
        set {
            guard let index = orderedContents.firstIndex(of: newValue) else { return }
            selectedIndex = index
        }
    }

    // MARK: - Private Properties

    // Strongly held (not `weak`) so newly-created nav controllers survive from
    // their assignment in `setupTabs` / `setMeetingsUI` / `setFilesUI` until the
    // tab bar controller adopts them via `setViewControllers`. `viewControllers`
    // remains the source of truth for the actual tab list.
    private var conversationListNavigationController: UINavigationController!
    private var archiveNavigationController: UINavigationController!
    private var meetingsNavigationController: UINavigationController?
    private var settingsNavigationController: UINavigationController!
    private var filesNavigationController: UINavigationController? // shown conditionally - when wire drive is
    // enabled.

    private weak var _conversationListUI: ConversationListUI?
    private weak var _filesUI: FilesUI?
    private weak var _archiveUI: ArchiveUI?
    private weak var _meetingsUI: MeetingsUI?
    private weak var _settingsUI: SettingsUI?
    private weak var _conversationUI: ConversationUI?
    private weak var _settingsContentUI: UIViewController?
    private var showMeetings: Bool
    private var showFiles: Bool

    /// Contents whose nav controller is currently installed, in canonical
    /// visual order. Derived from `MainTabBarControllerContent.allCases` (which
    /// is declared in visual order) filtered by which nav-controller refs are
    /// non-nil, so there is nothing to keep in sync when tabs are added.
    private var orderedContents: [MainTabBarControllerContent] {
        MainTabBarControllerContent.allCases.filter { navController(for: $0) != nil }
    }

    /// The nav controller backing a given tab content, if installed.
    private func navController(for content: MainTabBarControllerContent) -> UINavigationController? {
        switch content {
        case .conversations: conversationListNavigationController
        case .files: filesNavigationController
        case .meetings: meetingsNavigationController
        case .archive: archiveNavigationController
        case .settings: settingsNavigationController
        }
    }

    /// The index at which a newly-installed tab should be inserted into
    /// `viewControllers`, computed from the canonical order. Assumes `content`
    /// is not already installed.
    private func insertionIndex(for content: MainTabBarControllerContent) -> Int {
        orderedContents.firstIndex(where: { $0.rawValue > content.rawValue })
            ?? orderedContents.endIndex
    }

    // MARK: - Life Cycle

    public init(showMeetings: Bool, showFiles: Bool) {
        self.showMeetings = showMeetings
        self.showFiles = showFiles
        super.init(nibName: nil, bundle: nil)
        setupTabs()
        setupAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private func setupTabs() {
        let conversationListNavigationController = UINavigationController()
        conversationListNavigationController.navigationBar.isTranslucent = false
        self.conversationListNavigationController = conversationListNavigationController

        if showFiles {
            let filesNavigationController = UINavigationController()
            filesNavigationController.navigationBar.isTranslucent = false
            self.filesNavigationController = filesNavigationController
        }

        let archiveNavigationController = UINavigationController()
        archiveNavigationController.navigationBar.isTranslucent = false
        self.archiveNavigationController = archiveNavigationController

        let settingsNavigationController = UINavigationController()
        settingsNavigationController.navigationBar.isTranslucent = false
        self.settingsNavigationController = settingsNavigationController

        if showMeetings {
            let meetingsNavigationController = UINavigationController()
            meetingsNavigationController.navigationBar.isTranslucent = false
            self.meetingsNavigationController = meetingsNavigationController
        } else {
            meetingsNavigationController = nil
        }

        // Assemble the tab array in canonical visual order (as declared on the
        // enum). `orderedContents` reads back the same way, so index ↔ content
        // translation in `selectedContent` stays consistent.
        setViewControllers(orderedContents.compactMap { navController(for: $0) }, animated: false)

        for content in MainTabBarControllerContent.allCases {
            switch content {
            case .conversations:
                let tabBarItem = UITabBarItem(
                    title: String(localized: "tabBar.conversations.title", bundle: .module),
                    image: .init(systemName: "text.bubble"),
                    selectedImage: .init(systemName: "text.bubble.fill")
                )
                tabBarItem
                    .accessibilityIdentifier = Locators.ConversationsPage.bottomBarRecentListButton.rawValue
                tabBarItem.accessibilityLabel = String(
                    localized: "tabBar.conversations.description",
                    table: "Accessibility",
                    bundle: .module
                )
                tabBarItem.accessibilityHint = String(
                    localized: "tabBar.conversations.hint",
                    table: "Accessibility",
                    bundle: .module
                )
                conversationListNavigationController.tabBarItem = tabBarItem

            case .archive:
                let tabBarItem = UITabBarItem(
                    title: String(localized: "tabBar.archived.title", bundle: .module),
                    image: .init(systemName: "archivebox"),
                    selectedImage: .init(systemName: "archivebox.fill")
                )
                tabBarItem.accessibilityIdentifier = Locators.ConversationsPage.bottomBarArchivedButton.rawValue
                tabBarItem.accessibilityLabel = String(
                    localized: "tabBar.archived.description",
                    table: "Accessibility",
                    bundle: .module
                )
                tabBarItem.accessibilityHint = String(
                    localized: "tabBar.archived.hint",
                    table: "Accessibility",
                    bundle: .module
                )
                archiveNavigationController.tabBarItem = tabBarItem

            case .meetings:
                setupMeetingsTabBarItem()

            case .settings:
                let tabBarItem = UITabBarItem(
                    title: String(localized: "tabBar.settings.title", bundle: .module),
                    image: .init(systemName: "gearshape"),
                    selectedImage: .init(systemName: "gearshape.fill")
                )
                tabBarItem
                    .accessibilityIdentifier = Locators.ConversationsPage.bottomBarSettingsButton.rawValue
                tabBarItem.accessibilityLabel = String(
                    localized: "tabBar.settings.description",
                    table: "Accessibility",
                    bundle: .module
                )
                tabBarItem.accessibilityHint = String(
                    localized: "tabBar.settings.hint",
                    table: "Accessibility",
                    bundle: .module
                )
                settingsNavigationController.tabBarItem = tabBarItem

            case .files:
                setupFilesTabBarItem()
            }
        }
        selectedContent = .conversations
    }

    private func setupAppearance() {
        let tabBarItemAppearance = UITabBarItemAppearance()
        tabBarItemAppearance.normal.iconColor = .systemGray
        tabBarItemAppearance.normal.titleTextAttributes[.foregroundColor] = UIColor.systemGray

        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithDefaultBackground()
        tabBarAppearance.stackedLayoutAppearance = tabBarItemAppearance

        tabBar.standardAppearance = tabBarAppearance
    }

    public override func viewDidLoad() {
        super.viewDidLoad()

        if #available(iOS 18.0, *) {
            traitOverrides.horizontalSizeClass = .compact
        }

        if NovaNavigation.useBottomNav {
            setupNovaBottomNav()
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        novaFixPageSafeArea()
        updateNovaBottomNav(animated: false)
    }

    // Nova E2E: Wechselt der Code den Wire-Bereich (z. B. Chat öffnen von Anrufe/Kontakte), verschwindet die
    // darübergelegte Nova-Seite und die Leiste zieht nach.
    public override var selectedIndex: Int {
        didSet { novaHidePage(); updateNovaBottomNav(animated: false) }
    }

    public override var selectedViewController: UIViewController? {
        didSet { novaHidePage(); updateNovaBottomNav(animated: false) }
    }

    // MARK: - Nova E2E: Leiste wie Vorschau-Handy-Ansicht

    /// Eigenes Profilbild für den Einstellungen-Tab (setzt die App)
    public var novaSettingsAvatar: UIView? {
        didSet { novaBottomNav?.settingsAvatar = novaSettingsAvatar }
    }

    private var novaBottomNav: NovaBottomNavView?
    private var novaPlusSheet: NovaPlusSheetView?

    /// N3 (Joe, 16.11.2026): Seite „Anrufe“ (setzt die App). Eigener Navigations-Stapel hinter den Wire-Bereichen,
    /// damit `selectedContent` und Wires Tab-Reihenfolge unverändert bleiben (Index außerhalb → `.conversations`).
    public var novaCallsUI: UIViewController? {
        didSet { novaCallsNavigationController = novaInstallPage(novaCallsUI, in: novaCallsNavigationController) }
    }

    /// N4 (Joe, 16.11.2026): Seite „Kontakte“ (setzt die App), aufgebaut wie `novaCallsUI`.
    public var novaContactsUI: UIViewController? {
        didSet { novaContactsNavigationController = novaInstallPage(novaContactsUI, in: novaContactsNavigationController) }
    }

    private var novaCallsNavigationController: UINavigationController?
    private var novaContactsNavigationController: UINavigationController?

    /// Die Nova-Seite, die gerade über dem Wire-Bereich liegt (nil = keine)
    private var novaShownPage: NovaBarTab?

    /// Legt den Navigations-Stapel einer Nova-Seite bereit. Er wird NICHT in `viewControllers` eingehängt
    /// (mehr als fünf Seiten führen bei UIKit zu „Mehr“, Zurückwechseln blieb hängen – Simulator 16.11.), sondern
    /// beim Antippen als Kind über den Wire-Bereich gelegt, unter der Glas-Leiste.
    private func novaInstallPage(_ page: UIViewController?, in existing: UINavigationController?) -> UINavigationController? {
        guard NovaNavigation.useBottomNav else { return existing }
        guard let page else {
            existing?.setViewControllers([], animated: false)
            return existing
        }
        let navigationController = existing ?? {
            let navigationController = UINavigationController()
            navigationController.navigationBar.isTranslucent = false
            navigationController.delegate = novaNavVisibility
            return navigationController
        }()
        navigationController.setViewControllers([page], animated: false)
        page.additionalSafeAreaInsets.bottom = NovaNavigation.reservedHeight
        novaBottomNav?.tabs = novaBarTabs()
        updateNovaBottomNav(animated: false)
        return navigationController
    }

    /// Leiste wie Vorschau: links Chats, Anrufe – „+“ – rechts Kontakte, Einstellungen (Anrufe/Kontakte nur, wenn gesetzt)
    private func novaBarTabs() -> [NovaBottomNavView.Tab] {
        var tabs: [NovaBottomNavView.Tab] = [
            .init(content: .content(.conversations), title: String(localized: "nova.tabBar.chats.title", bundle: .module), icon: .chat)
        ]
        if novaCallsNavigationController != nil || novaCallsUI != nil {
            tabs.append(.init(content: .calls, title: String(localized: "nova.tabBar.calls.title", bundle: .module), icon: .phone))
        }
        if novaContactsNavigationController != nil || novaContactsUI != nil {
            tabs.append(.init(content: .contacts, title: String(localized: "nova.tabBar.contacts.title", bundle: .module), icon: .contacts))
        }
        tabs.append(.init(content: .content(.settings), title: String(localized: "nova.tabBar.settings.title", bundle: .module), icon: nil))
        return tabs
    }

    /// `true`, solange „Anrufe“ oder „Kontakte“ offen ist
    public var novaShowsOwnPage: Bool { novaShownPage != nil }

    /// Welcher Eintrag der Leiste gerade aktiv ist (Archiv: keiner)
    private var novaActiveTab: NovaBarTab? {
        if let novaShownPage { return novaShownPage }
        return selectedContent == .archive ? nil : .content(selectedContent)
    }

    private func novaNavigationController(for tab: NovaBarTab) -> UINavigationController? {
        switch tab {
        case .calls: novaCallsNavigationController
        case .contacts: novaContactsNavigationController
        case .content: nil
        }
    }

    /// Legt Anrufe/Kontakte über den Wire-Bereich (unter die Leiste)
    private func novaShowPage(_ tab: NovaBarTab) {
        guard let page = novaNavigationController(for: tab) else { return }
        if novaShownPage == tab {
            page.popToRootViewController(animated: true)
            return
        }
        novaHidePage()
        addChild(page)
        page.view.frame = view.bounds
        page.view.autoresizingMask = []
        if let bar = novaBottomNav {
            view.insertSubview(novaPageBackdrop, belowSubview: bar)
            view.insertSubview(page.view, belowSubview: bar)
        } else {
            view.addSubview(novaPageBackdrop)
            view.addSubview(page.view)
        }
        page.didMove(toParent: self)
        novaShownPage = tab
        novaFixPageSafeArea()
    }

    /// Hintergrund unter der Statusleiste, solange eine Nova-Seite übergelegt ist
    private let novaPageBackdrop = UIView()

    /// Die übergelegte Seite bekommt von UIKit keinen Rand für die Statusleiste (Kopfzeile rutschte darunter,
    /// Simulator-Test 16.11.) – sie beginnt deshalb selbst unter der Statusleiste, darüber liegt ihr Hintergrund.
    private func novaFixPageSafeArea() {
        guard let tab = novaShownPage, let page = novaNavigationController(for: tab) else { return }
        let top = view.window?.safeAreaInsets.top ?? view.safeAreaInsets.top
        let frame = CGRect(x: 0, y: top, width: view.bounds.width, height: max(0, view.bounds.height - top))
        if page.view.frame != frame { page.view.frame = frame }
        novaPageBackdrop.frame = view.bounds
        novaPageBackdrop.backgroundColor = page.viewControllers.first?.view.backgroundColor
            ?? NovaWebColors.adaptive(light: 0xFFFFFF, dark: 0x000000)
        let bottom = max(0, (view.window?.safeAreaInsets.bottom ?? 0) - (page.view.safeAreaInsets.bottom - page.additionalSafeAreaInsets.bottom))
        if page.additionalSafeAreaInsets.bottom != bottom { page.additionalSafeAreaInsets.bottom = bottom }
    }

    private func novaHidePage() {
        guard let tab = novaShownPage, let page = novaNavigationController(for: tab) else { return }
        novaShownPage = nil
        page.willMove(toParent: nil)
        novaPageBackdrop.removeFromSuperview()
        page.view.removeFromSuperview()
        page.removeFromParent()
    }

    /// N5: Einträge des „+“-Menüs (setzt die App); leer = kein „+“
    public var novaPlusEntries: [NovaPlusEntry] = [] {
        didSet { novaBottomNav?.showsPlus = !novaPlusEntries.isEmpty }
    }

    private func toggleNovaPlusSheet() {
        if let sheet = novaPlusSheet {
            novaPlusSheet = nil
            novaBottomNav?.isPlusOpen = false
            UIView.animate(withDuration: 0.18, animations: { sheet.alpha = 0 }, completion: { _ in sheet.removeFromSuperview() })
            return
        }
        guard let bar = novaBottomNav else { return }
        // Karte 108 pt über dem unteren Rand (.nova-sheet: bottom 108 + Sicherheitsabstand)
        let sheet = NovaPlusSheetView(entries: novaPlusEntries, bottomInset: 108)
        sheet.onClose = { [weak self] in self?.toggleNovaPlusSheet() }
        view.insertSubview(sheet, belowSubview: bar)
        sheet.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            sheet.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheet.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sheet.topAnchor.constraint(equalTo: view.topAnchor),
            sheet.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        sheet.alpha = 0
        sheet.transform = CGAffineTransform(translationX: 0, y: 8)
        UIView.animate(withDuration: 0.22) {
            sheet.alpha = 1
            sheet.transform = .identity
        }
        novaPlusSheet = sheet
        bar.isPlusOpen = true
    }
    private let novaNavVisibility = NovaNavVisibility()

    /// N1 (Joe, 15.11.2026): Chats links, Einstellungen rechts; N3/N4: Anrufe links, Kontakte rechts; N5: „+“ in der Mitte.
    /// Das Archiv ist kein Tab mehr (N2), bleibt aber als unsichtbarer Bereich, den das „…“-Menü öffnet.
    /// Die Wire-Tableiste ausblenden. Ab iOS 18 reicht `tabBar.isHidden` nicht (Build 7 zeigte beide Leisten übereinander),
    /// dort gilt `setTabBarHidden`; UIKit kann sie bei Layout-Wechseln wieder einblenden, daher bei jedem Layout prüfen.
    private func novaHideSystemTabBar() {
        if #available(iOS 18.0, *), !isTabBarHidden {
            setTabBarHidden(true, animated: false)
        }
        if !tabBar.isHidden {
            tabBar.isHidden = true
        }
    }

    private func setupNovaBottomNav() {
        novaHideSystemTabBar()

        let bar = NovaBottomNavView(tabs: novaBarTabs())
        bar.accessibilityLabel = String(localized: "nova.tabBar.sections", bundle: .module)
        bar.settingsAvatar = novaSettingsAvatar
        bar.onSelect = { [weak self] content in
            if self?.novaPlusSheet != nil { self?.toggleNovaPlusSheet() }
            self?.novaSelect(content)
        }
        bar.onPlus = { [weak self] in self?.toggleNovaPlusSheet() }
        bar.showsPlus = !novaPlusEntries.isEmpty
        view.addSubview(bar)
        bar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            bar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            bar.heightAnchor.constraint(equalToConstant: 68)
        ])
        novaBottomNav = bar

        novaNavVisibility.onChange = { [weak self] animated in self?.updateNovaBottomNav(animated: animated) }
        for case let navigationController as UINavigationController in viewControllers ?? [] {
            navigationController.delegate = novaNavVisibility
        }
    }

    private func novaSelect(_ tab: NovaBarTab) {
        switch tab {
        case .calls, .contacts:
            novaShowPage(tab)
            updateNovaBottomNav(animated: false)
            return
        case let .content(content):
            if novaShownPage == nil, tab == novaActiveTab,
               let navigationController = selectedViewController as? UINavigationController {
                // wie ein normaler Tab: erneutes Tippen führt zur ersten Seite zurück
                navigationController.popToRootViewController(animated: true)
            }
            novaHidePage()
            selectedContent = content
        }
        if let selectedViewController {
            delegate?.tabBarController?(self, didSelect: selectedViewController)
        }
        updateNovaBottomNav(animated: false)
    }

    private func updateNovaBottomNav(animated: Bool) {
        guard let bar = novaBottomNav else { return }
        novaHideSystemTabBar()
        view.bringSubviewToFront(bar)
        bar.setActive(novaActiveTab)

        // die Leiste belegt unten Platz auf den ersten Seiten der Bereiche
        for case let navigationController as UINavigationController in viewControllers ?? [] {
            if navigationController.delegate == nil { navigationController.delegate = novaNavVisibility }
            if let root = navigationController.viewControllers.first,
               root.additionalSafeAreaInsets.bottom != NovaNavigation.reservedHeight {
                root.additionalSafeAreaInsets.bottom = NovaNavigation.reservedHeight
            }
        }

        // ausgeblendet, sobald eine Seite mit `hidesBottomBarWhenPushed` (Chat, Einstellungs-Unterseiten) offen ist
        let navigationController = novaShownPage.flatMap { novaNavigationController(for: $0) }
            ?? selectedViewController as? UINavigationController
        let hidden = navigationController?.viewControllers.contains { $0.hidesBottomBarWhenPushed } ?? false
        let change = { bar.alpha = hidden ? 0 : 1 }
        bar.isUserInteractionEnabled = !hidden
        if animated, let coordinator = navigationController?.transitionCoordinator {
            coordinator.animate(alongsideTransition: { _ in change() }, completion: { [weak self] _ in
                self?.updateNovaBottomNav(animated: false)
            })
        } else {
            change()
        }
    }

    // MARK: - Accessors

    private func setConversationListUI(_ conversationListUI: ConversationListUI?, animated: Bool) {
        _conversationListUI = conversationListUI

        let viewControllers = [conversationListUI, conversationUI].compactMap(\.self)
        conversationListNavigationController.setViewControllers(viewControllers, animated: animated)
        conversationListNavigationController.view.layoutIfNeeded()
    }

    private func setArchiveUI(_ archiveUI: ArchiveUI?, animated: Bool) {
        _archiveUI = archiveUI

        let viewControllers = [archiveUI].compactMap(\.self)
        archiveNavigationController.setViewControllers(viewControllers, animated: animated)
        archiveNavigationController.view.layoutIfNeeded()
    }

    private func setMeetingsUI(_ meetingsUI: MeetingsUI?, animated: Bool) {
        if meetingsNavigationController == nil, meetingsUI != nil {
            let meetingsNavigationController = UINavigationController()
            meetingsNavigationController.navigationBar.isTranslucent = false
            // Compute the insertion index BEFORE the property assignment:
            // `insertionIndex` reads `orderedContents`, which reflects the
            // installed nav controllers, so assigning first would include
            // `.meetings` in the search and land it one slot too far right.
            let insertIndex = insertionIndex(for: .meetings)
            self.meetingsNavigationController = meetingsNavigationController
            viewControllers?.insert(meetingsNavigationController, at: insertIndex)
            setupMeetingsTabBarItem()
        }

        _meetingsUI = meetingsUI

        let viewControllers = [meetingsUI].compactMap(\.self)
        meetingsNavigationController?.setViewControllers(viewControllers, animated: animated)
        meetingsNavigationController?.view.layoutIfNeeded()
    }

    private func setupMeetingsTabBarItem() {
        let tabBarItem = UITabBarItem(
            title: String(localized: "tabBar.meetings.title", bundle: .module),
            image: .init(resource: .videoCall),
            selectedImage: .init(resource: .videoCallFilled)
        )
        tabBarItem.accessibilityIdentifier = "bottomBarMeetingsButton"
        tabBarItem.accessibilityLabel = String(
            localized: "tabBar.meetings.description",
            table: "Accessibility",
            bundle: .module
        )
        tabBarItem.accessibilityHint = String(
            localized: "tabBar.meetings.hint",
            table: "Accessibility",
            bundle: .module
        )
        meetingsNavigationController?.tabBarItem = tabBarItem
    }

    private func setSettingsUI(_ settingsUI: SettingsUI?, animated: Bool) {
        _settingsUI = settingsUI

        let viewControllers = [settingsUI].compactMap(\.self)
        settingsNavigationController.setViewControllers(viewControllers, animated: animated)
        settingsNavigationController.view.layoutIfNeeded()
    }

    public func setConversationUI(_ conversationUI: ConversationUI?, animated: Bool) {
        // Before replacing the conversation, ensure the current one saves its draft
        if let currentConversation = _conversationUI {
            currentConversation.view.endEditing(true)
        }

        _conversationUI = conversationUI

        if conversationListUI == nil, conversationUI != nil {
            return assertionFailure("conversationListUI == nil, conversationUI != nil")
        }

        let viewControllers = [conversationListUI, conversationUI].compactMap(\.self)
        conversationListNavigationController.setViewControllers(viewControllers, animated: animated)
        conversationListNavigationController.view.layoutIfNeeded()
    }

    public func setSettingsContentUI(_ settingsContentUI: UIViewController?, animated: Bool) {
        _settingsContentUI = settingsContentUI

        if settingsUI == nil, settingsContentUI != nil {
            return assertionFailure("settingsUI == nil, settingsContentUI != nil")
        }

        let viewControllers = [settingsUI, settingsContentUI].compactMap(\.self)
        settingsNavigationController.setViewControllers(viewControllers, animated: animated)
        settingsNavigationController.view.layoutIfNeeded()
    }

    // MARK: - Files

    private func setFilesUI(
        _ filesUI: UIViewController?,
        animated: Bool
    ) {
        if filesNavigationController == nil {
            let filesNavigationController = UINavigationController()
            filesNavigationController.navigationBar.isTranslucent = false
            // Compute the insertion index BEFORE the property assignment:
            // `insertionIndex` reads `orderedContents`, which reflects the
            // installed nav controllers, so assigning first would include
            // `.files` in the search and land it one slot too far right.
            let insertIndex = insertionIndex(for: .files)
            self.filesNavigationController = filesNavigationController
            viewControllers?.insert(filesNavigationController, at: insertIndex)
            setupFilesTabBarItem()
        }

        _filesUI = filesUI
        filesNavigationController?.view.backgroundColor = ColorTheme.Backgrounds.surface

        let viewControllers = [filesUI].compactMap(\.self)
        filesNavigationController?.setViewControllers(viewControllers, animated: animated)
        filesNavigationController?.view.layoutIfNeeded()
    }

    private func setupFilesTabBarItem() {
        let tabBarItem = UITabBarItem(
            title: String(localized: "tabBar.files.title", bundle: .module),
            image: .init(systemName: "rectangle.stack"),
            selectedImage: .init(systemName: "rectangle.stack.fill")
        )
        tabBarItem.accessibilityIdentifier = Locators.ConversationsPage.bottomBarDriveButton.rawValue
        tabBarItem.accessibilityLabel = String(
            localized: "tabBar.files.description",
            table: "Accessibility",
            bundle: .module
        )
        tabBarItem.accessibilityHint = String(
            localized: "tabBar.files.hint",
            table: "Accessibility",
            bundle: .module
        )
        filesNavigationController?.tabBarItem = tabBarItem
    }
}

// MARK: - Previews

@available(iOS 17, *)
#Preview {
    MainTabBarControllerPreview()
}

/// Nova E2E: meldet Seitenwechsel in den Navigations-Stapeln, damit die Leiste ein- oder ausgeblendet wird.
private final class NovaNavVisibility: NSObject, UINavigationControllerDelegate {

    var onChange: ((Bool) -> Void)?

    func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        onChange?(animated)
    }

    func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        onChange?(false)
    }

}
