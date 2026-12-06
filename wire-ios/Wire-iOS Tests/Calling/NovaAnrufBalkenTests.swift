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

import ObjectiveC
import UIKit
import WireDesign
import WireSystem
import XCTest
@testable import Wire
@testable import WireDataModel

/// Regression (Joe 05.12.): der animierte Ersatz eines Anruf-Balkens bleibt 32 pt
/// in `topOverlayContainer` (Safe Area + 32). `prepareForRootReplacement` nimmt
/// den liegenden Balken wirklich ab.
/// Regression (Codex HOCH): eine laufende Überblendung trägt danach keine veraltete Leiste ein.
///
/// `viewDidLoad` der Hülle legt nur `topOverlayContainer` an (dieselben Kanten wie
/// `createTopViewConstraints`), weil der volle Start einen Client-Session-Baum braucht.
/// Der Balken hat dieselben Kanten wie `CallTopOverlayController` (oben Safe Area, unten, Höhe 32).
/// `NOVA_BANNER_DIR` schreibt die beiden Fotos; ohne die Variable prüft der Test nur die Maße.
final class NovaAnrufBalkenTests: XCTestCase {

    private var balkenStack: CoreDataStack!
    private let balkenGroup = DispatchGroup()
    private var userSession: UserSessionMock!

    override func setUp() async throws {
        try await super.setUp()
        try await richteSpeicherEin()
    }

    /// Eigener Speicher statt `CoreDataFixture`: dessen Start verlangt 3x-Skala.
    /// Der View-Kontext hängt an der Main-Queue, deshalb liegt die Einrichtung hier.
    @MainActor
    private func richteSpeicherEin() async throws {
        AppRootRouter.configureAppearance()
        let documents = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let stack = CoreDataStack(
            account: Account(userName: "", userIdentifier: UUID()),
            applicationContainer: documents,
            inMemoryStore: true,
            dispatchGroup: ZMSDispatchGroup(dispatchGroup: balkenGroup, label: "NovaAnrufBalken"),
            localDomain: "wire.com",
            isFederationEnabled: false
        )
        try await stack.load()
        let selfUser = ZMUser.selfUser(in: stack.viewContext)
        selfUser.remoteIdentifier = UUID()
        selfUser.name = "selfUser"
        stack.viewContext.saveOrRollback()
        SelfUser.provider = SelfProvider(providedSelfUser: selfUser)
        balkenStack = stack
        userSession = UserSessionMock(mockUser: .createSelfUser(name: "Bob"))
        userSession.coreDataStack = stack
        UIView.setAnimationsEnabled(true)
        NovaAnrufBalkenViewDidLoadSwizzle.install()
        print("NOVA-BALKEN speicher-bereit")
    }

    override func tearDown() {
        NovaAnrufBalkenViewDidLoadSwizzle.restore()
        UIView.setAnimationsEnabled(false)
        SelfUser.provider = nil
        userSession = nil
        balkenStack = nil
        super.tearDown()
    }

    @MainActor
    func testAnimierterWechselBleibtBei32() throws {
        try messen(
            name: "a-nach-b-animiert",
            foto: "nachher-a-nach-b-animiert.png"
        ) { host in
            host.setTopOverlay(to: NovaAnrufBalken(text: "Elsbeth anrufen…"), animated: false)
            host.view.layoutIfNeeded()
            host.setTopOverlay(to: NovaAnrufBalken(text: "Elsbeth ruft an…"), animated: true)
        }
        try messen(
            name: "nur-b",
            foto: "nachher-gegenprobe-nur-b.png"
        ) { host in
            host.setTopOverlay(to: NovaAnrufBalken(text: "Elsbeth ruft an…"), animated: true)
        }
        try messen(name: "ohne-animation", foto: nil) { host in
            host.setTopOverlay(to: NovaAnrufBalken(text: "Elsbeth anrufen…"), animated: false)
            host.view.layoutIfNeeded()
            host.setTopOverlay(to: NovaAnrufBalken(text: "Elsbeth ruft an…"), animated: false)
        }
    }

    /// Ohne ZMUserSession: die Hülle ist der Fenster-Root, der Router spricht den echten Presenter an.
    @MainActor
    func testPrepareForRootReplacementNimmtDenBalkenWeg() throws {
        let gebaut = try makeHost()
        let host = gebaut.host
        let fenster = gebaut.fenster
        defer {
            fenster.isHidden = true
            fenster.rootViewController = nil
        }

        let kinderVorher = Set(host.children.map { ObjectIdentifier($0) })
        let balken = NovaAnrufBalken(text: "Elsbeth ruft an…")
        host.setTopOverlay(to: balken, animated: false)
        host.view.layoutIfNeeded()
        XCTAssertNotNil(balken.parent)
        XCTAssertNotNil(balken.view.superview)
        XCTAssertEqual(host.children.filter { $0 is NovaAnrufBalken }.count, 1)

        let router = ActiveCallRouter(
            mainWindow: fenster,
            userSession: userSession,
            topOverlayPresenter: TopOverlayPresenter(mainWindow: fenster)
        )
        router.prepareForRootReplacement()
        host.view.layoutIfNeeded()

        XCTAssertNil(balken.parent)
        XCTAssertNil(balken.view.superview)
        XCTAssertFalse(host.children.contains { $0 is NovaAnrufBalken })
        XCTAssertEqual(Set(host.children.map { ObjectIdentifier($0) }), kinderVorher)
        XCTAssertFalse(novaAnrufBalkenEnthaelt(fenster, sicht: balken.view))
    }

    /// A → B startet animiert. Noch in der Überblendung folgt ein synchrones Ausblenden,
    /// danach C. Nach den Animationen hängt genau C: ein Child, eine Subview, Zeiger auf C, Höhe 32.
    @MainActor
    func testLaufendeUeberblendungBehaeltNurDieLetzteLeiste() throws {
        let gebaut = try makeHost()
        let host = gebaut.host
        let fenster = gebaut.fenster
        defer {
            fenster.isHidden = true
            fenster.rootViewController = nil
        }

        let a = NovaAnrufBalken(text: "Elsbeth anrufen…")
        let b = NovaAnrufBalken(text: "Elsbeth ruft an…")
        let c = NovaAnrufBalken(text: "Elsbeth verbunden…")
        host.setTopOverlay(to: a, animated: false)
        host.view.layoutIfNeeded()
        host.setTopOverlay(to: b, animated: true)
        print("NOVA-BALKEN race nach-start \(novaAnrufBalkenZustand(host))")
        host.setTopOverlay(to: nil, animated: false)
        print("NOVA-BALKEN race nach-aus \(novaAnrufBalkenZustand(host))")
        host.setTopOverlay(to: c, animated: false)
        print("NOVA-BALKEN race nach-c \(novaAnrufBalkenZustand(host))")
        novaAnrufBalkenWartenBisRuhe(host.view)
        host.view.layoutIfNeeded()

        let container = try XCTUnwrap(novaAnrufBalkenOverlayContainer(host), "topOverlayContainer fehlt")
        let leisten = host.children.compactMap { $0 as? NovaAnrufBalken }
        let sichten = container.subviews.filter { $0.accessibilityIdentifier == "nova-banner-balken" }
        let top = novaAnrufBalkenTopOverlay(host)
        let innen = c.view.subviews.first?.bounds.height ?? -1
        print("NOVA-BALKEN race ende \(novaAnrufBalkenZustand(host)) balkenH=\(novaAnrufBalkenPt(c.view.bounds.height)) innenH=\(novaAnrufBalkenPt(innen))")

        XCTAssertEqual(leisten.count, 1, "Kinder \(novaAnrufBalkenZustand(host))")
        XCTAssertTrue(leisten.first === c, "die übrige Leiste ist nicht C")
        XCTAssertEqual(sichten.count, 1, "Subviews \(sichten.count)")
        XCTAssertTrue(sichten.first === c.view, "die Subview im Container ist nicht C")
        XCTAssertTrue(top === c, "topOverlayViewController ist nicht C (\(novaAnrufBalkenKennung(top)))")
        XCTAssertNil(a.parent)
        XCTAssertNil(a.view.superview)
        XCTAssertNil(b.parent)
        XCTAssertNil(b.view.superview)
        XCTAssertEqual(c.view.bounds.height, 32, accuracy: 0.5, "Höhe")
        XCTAssertEqual(innen, 32, accuracy: 0.5, "Innenhöhe")
    }

    @MainActor
    private func messen(
        name: String,
        foto: String?,
        schritte: (ZClientViewController) -> Void
    ) throws {
        print("NOVA-BALKEN begin \(name)")
        let gebaut = try makeHost()
        let host = gebaut.host
        let fenster = gebaut.fenster
        defer {
            fenster.isHidden = true
            fenster.rootViewController = nil
        }
        schritte(host)
        novaAnrufBalkenWartenBisRuhe(host.view)
        host.view.layoutIfNeeded()

        let container = try XCTUnwrap(novaAnrufBalkenOverlayContainer(host), "topOverlayContainer fehlt")
        let balken = try XCTUnwrap(
            host.children.last { $0 is NovaAnrufBalken } as? NovaAnrufBalken,
            name
        )
        XCTAssertEqual(host.children.filter { $0 is NovaAnrufBalken }.count, 1, name)
        let balkenView = try XCTUnwrap(balken.view, name)
        let label = balkenView.novaAnrufBalkenErstesLabel()
        let sicher = host.view.safeAreaInsets.top
        let innenHoehe = balkenView.subviews.first?.bounds.height ?? -1
        let messung = [
            "NOVA-BALKEN \(name)",
            "balkenH=\(novaAnrufBalkenPt(balkenView.bounds.height))",
            "containerH=\(novaAnrufBalkenPt(container.bounds.height))",
            "innenH=\(novaAnrufBalkenPt(innenHoehe))",
            "safeTop=\(novaAnrufBalkenPt(sicher))",
            "fenster=\(novaAnrufBalkenPt(fenster.bounds.width))x\(novaAnrufBalkenPt(fenster.bounds.height))",
            "text=\(label?.text ?? "")",
            "superview=\(balkenView.superview?.accessibilityIdentifier ?? "ohne-id")"
        ].joined(separator: " ")
        print(messung)

        XCTAssertEqual(innenHoehe, 32, accuracy: 0.5, "\(name) Innenhöhe")
        XCTAssertEqual(container.bounds.height, sicher + 32, accuracy: 0.5, "\(name) Container")
        XCTAssertEqual(balkenView.bounds.height, 32, accuracy: 0.5, "\(name) Balken")
        XCTAssertEqual(balkenView.superview?.accessibilityIdentifier, "topOverlayContainer", name)
        XCTAssertEqual(label?.text, "Elsbeth ruft an…".localizedUppercase, name)

        guard let foto, let ordner = novaAnrufBalkenAusgabeOrdner() else { return }
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        let bild = UIGraphicsImageRenderer(size: fenster.bounds.size, format: format).image { context in
            UIColor.black.setFill()
            context.fill(fenster.bounds)
            fenster.layer.render(in: context.cgContext)
        }
        let datei = ordner.appendingPathComponent(foto)
        let daten = try XCTUnwrap(bild.pngData(), "PNG leer \(name)")
        try daten.write(to: datei)
        print("NOVA-BALKEN foto \(datei.path)")
    }

    @MainActor
    private func makeHost() throws -> (host: ZClientViewController, fenster: UIWindow) {
        let host = ZClientViewController(
            account: Account.mockAccount(imageData: mockImageData),
            contextProvider: DefaultManagedObjectContextProvider(contextProvider: balkenStack),
            selfProfileViewsMonitor: MockSelfProfileViewsMonitorImplementation(didViewSelfProfile: false),
            userSession: userSession,
            trackingManager: nil,
            wireMeetingsFactory: MockWireMeetingsFactoryProtocol(),
            wireMessagingFactory: MockWireMessagingFactoryProtocol.makeDefault()
        )
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let fenster: UIWindow
        if let scene {
            fenster = UIWindow(windowScene: scene)
        } else {
            fenster = UIWindow(frame: UIScreen.main.bounds)
        }
        fenster.frame = UIScreen.main.bounds
        fenster.backgroundColor = .black
        fenster.rootViewController = host
        fenster.makeKeyAndVisible()
        host.view.frame = fenster.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        host.view.layoutIfNeeded()
        XCTAssertNotNil(novaAnrufBalkenOverlayContainer(host))
        return (host, fenster)
    }
}

// MARK: - Balken wie CallTopOverlayController

/// Grün, Beschriftung mittig, Höhe 32 und zugleich oben und unten fest — wie
/// `CallTopOverlayController.viewDidLoad` (interactiveView).
private final class NovaAnrufBalken: UIViewController {

    private let zeile: String

    init(text: String) {
        zeile = text
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) ist nicht vorgesehen")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        view.backgroundColor = ColorTheme.Base.positive
        view.accessibilityIdentifier = "nova-banner-balken"

        let interactive = UIView()
        interactive.translatesAutoresizingMaskIntoConstraints = false
        interactive.accessibilityIdentifier = "nova-banner-interactive"
        view.addSubview(interactive)

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = FontSpec(.small, .semibold).font
        label.textColor = ColorTheme.Base.onPositive
        label.lineBreakMode = .byTruncatingMiddle
        label.textAlignment = .center
        label.text = zeile.localizedUppercase
        interactive.addSubview(label)

        NSLayoutConstraint.activate([
            interactive.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            interactive.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            interactive.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            interactive.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            label.centerYAnchor.constraint(equalTo: interactive.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: interactive.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: interactive.trailingAnchor, constant: -16),
            interactive.heightAnchor.constraint(equalToConstant: 32)
        ])
    }
}

// MARK: - viewDidLoad der Hülle

private enum NovaAnrufBalkenViewDidLoadSwizzle {
    static var original: IMP?
    static var block: Any?
    static var installed = false

    static func install() {
        guard !installed else { return }
        guard let method = class_getInstanceMethod(
            ZClientViewController.self,
            #selector(UIViewController.viewDidLoad)
        ) else {
            return
        }
        let body: @convention(block) (ZClientViewController) -> Void = { vc in
            novaAnrufBalkenCallUIViewControllerViewDidLoad(vc)
            novaAnrufBalkenInstallOverlayChrome(vc)
        }
        block = body
        original = method_setImplementation(method, imp_implementationWithBlock(body))
        installed = true
    }

    static func restore() {
        guard installed, let original, let method = class_getInstanceMethod(
            ZClientViewController.self,
            #selector(UIViewController.viewDidLoad)
        ) else { return }
        method_setImplementation(method, original)
        installed = false
        self.original = nil
        block = nil
    }
}

private func novaAnrufBalkenCallUIViewControllerViewDidLoad(_ vc: ZClientViewController) {
    guard let method = class_getInstanceMethod(UIViewController.self, #selector(UIViewController.viewDidLoad)) else {
        return
    }
    let imp = method_getImplementation(method)
    typealias Fn = @convention(c) (AnyObject, Selector) -> Void
    unsafeBitCast(imp, to: Fn.self)(vc, #selector(UIViewController.viewDidLoad))
}

/// Dieselben Kanten wie `ZClientViewController.createTopViewConstraints`: Container oben,
/// Höhe 0 mit niedriger Priorität, der Rest darunter.
private func novaAnrufBalkenInstallOverlayChrome(_ vc: ZClientViewController) {
    guard let container = novaAnrufBalkenOverlayContainer(vc) else { return }
    let inhalt = UIView()
    inhalt.backgroundColor = UIColor(white: 0.12, alpha: 1)
    inhalt.translatesAutoresizingMaskIntoConstraints = false
    inhalt.accessibilityIdentifier = "nova-banner-inhalt"
    let hinweis = UILabel()
    hinweis.translatesAutoresizingMaskIntoConstraints = false
    hinweis.text = "Unterhaltung"
    hinweis.textColor = UIColor(white: 0.75, alpha: 1)
    hinweis.font = .systemFont(ofSize: 17, weight: .regular)
    inhalt.addSubview(hinweis)

    container.translatesAutoresizingMaskIntoConstraints = false
    container.clipsToBounds = false
    container.accessibilityIdentifier = "topOverlayContainer"
    vc.view.backgroundColor = UIColor(white: 0.12, alpha: 1)
    vc.view.accessibilityIdentifier = "zclient-view"
    vc.view.addSubview(inhalt)
    vc.view.addSubview(container)

    NSLayoutConstraint.activate([
        container.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
        container.topAnchor.constraint(equalTo: vc.view.topAnchor),
        container.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
        inhalt.topAnchor.constraint(equalTo: container.bottomAnchor),
        inhalt.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
        inhalt.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
        inhalt.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
        hinweis.centerXAnchor.constraint(equalTo: inhalt.centerXAnchor),
        hinweis.centerYAnchor.constraint(equalTo: inhalt.centerYAnchor)
    ])
    let height = container.heightAnchor.constraint(equalToConstant: 0)
    height.priority = .defaultLow
    height.isActive = true
}

private func novaAnrufBalkenOverlayContainer(_ vc: ZClientViewController) -> UIView? {
    Mirror(reflecting: vc).children.first { $0.label == "topOverlayContainer" }?.value as? UIView
}

private func novaAnrufBalkenTopOverlay(_ vc: ZClientViewController) -> UIViewController? {
    guard let value = Mirror(reflecting: vc).children.first(where: { $0.label == "topOverlayViewController" })?.value else {
        return nil
    }
    if let controller = value as? UIViewController {
        return controller
    }
    let optional = Mirror(reflecting: value)
    guard optional.displayStyle == .optional, let wrapped = optional.children.first?.value else {
        return nil
    }
    return wrapped as? UIViewController
}

private func novaAnrufBalkenKennung(_ vc: UIViewController?) -> String {
    guard let vc else { return "nil" }
    let text = (vc as? NovaAnrufBalken)?.view.novaAnrufBalkenErstesLabel()?.text
    return text ?? String(describing: type(of: vc))
}

private func novaAnrufBalkenZustand(_ host: ZClientViewController) -> String {
    let kinder = host.children.compactMap { $0 as? NovaAnrufBalken }.map { novaAnrufBalkenKennung($0) }
    let container = novaAnrufBalkenOverlayContainer(host)
    let sichten = container?.subviews.filter { $0.accessibilityIdentifier == "nova-banner-balken" }.count ?? -1
    return "top=\(novaAnrufBalkenKennung(novaAnrufBalkenTopOverlay(host))) kinder=\(kinder.joined(separator: "|")) subviews=\(sichten)"
}

private func novaAnrufBalkenAusgabeOrdner() -> URL? {
    guard let pfad = ProcessInfo.processInfo.environment["NOVA_BANNER_DIR"], !pfad.isEmpty else {
        return nil
    }
    return URL(fileURLWithPath: pfad, isDirectory: true)
}

private func novaAnrufBalkenPt(_ wert: CGFloat) -> String {
    String(format: "%.1f", wert)
}

private func novaAnrufBalkenEnthaelt(_ wurzel: UIView, sicht: UIView) -> Bool {
    if wurzel === sicht { return true }
    for sub in wurzel.subviews where novaAnrufBalkenEnthaelt(sub, sicht: sicht) {
        return true
    }
    return false
}

@MainActor
private func novaAnrufBalkenWartenBisRuhe(_ view: UIView) {
    // Der Austausch dauert 0,5 s. Erst danach ist die Höhe die Endhöhe, nicht ein Zwischenbild.
    let anfang = Date()
    var ruhig = 0
    while Date().timeIntervalSince(anfang) < 2.5 {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        let laeuft = novaAnrufBalkenAnimiert(view)
        if Date().timeIntervalSince(anfang) < 0.7 {
            ruhig = 0
            continue
        }
        ruhig = laeuft ? 0 : ruhig + 1
        if ruhig >= 4 { break }
    }
}

private func novaAnrufBalkenAnimiert(_ view: UIView) -> Bool {
    if view.layer.animationKeys()?.isEmpty == false { return true }
    for sub in view.subviews where novaAnrufBalkenAnimiert(sub) { return true }
    return false
}

private extension UIView {
    func novaAnrufBalkenErstesLabel() -> UILabel? {
        if let label = self as? UILabel { return label }
        for sub in subviews {
            if let label = sub.novaAnrufBalkenErstesLabel() { return label }
        }
        return nil
    }
}
