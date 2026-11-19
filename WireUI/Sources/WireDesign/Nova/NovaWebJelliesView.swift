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

import SwiftUI
import UIKit
import WebKit

/// Nova E2E: Welche Quallen gezeigt werden.
///
/// Das Design kommt aus der Web-App (Joe, 15.11.2026): Standard sind die Zeichen-Quallen der Web-App
/// (`novaAsciiJellies`, lokal eingebettet). Die selbst gezeichnete Variante `NovaBackdropView` bleibt im Code,
/// ist aber abgeschaltet.
public enum NovaJelliesStyle {
    public static let useWebJellies = true
}

/// Zeigt die Zeichen-Quallen der Nova-E2E-Web-App in einem lokal geladenen, durchsichtigen `WKWebView`.
///
/// Animation und Dunkelpalette stammen aus der Web-App (siehe `Web/QUELLE.md`).
/// Es wird nur die eingebettete Seite geladen; jede andere Navigation wird abgelehnt, die Seite selbst
/// verbietet per Content-Security-Policy alle Netzwerkzugriffe.
public final class NovaWebJelliesView: UIView, WKNavigationDelegate {

    public enum Mode: String {
        /// Anmelde- und Startbildschirm (`NovaBackdrop.tsx`, `novaAuthStyles.ts`)
        case auth
        /// Ladebildschirm (`AppLoader.tsx`)
        case loader
        /// hinter den Nachrichten (`NovaChatJellies.tsx`)
        case chat
        /// hinter der Chatliste (Nova E2E, mehrere Quallen, abschaltbar)
        case list
    }

    private let webView: WKWebView
    private var pageLoaded = false

    public init(mode: Mode) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: .zero)

        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true

        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.isUserInteractionEnabled = false
        webView.navigationDelegate = self
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: NovaWebJelliesView, _) in
            view.updateAppearance()
        }
        webView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        guard
            let page = Bundle.module.url(forResource: "nova-jellies", withExtension: "html", subdirectory: "Web"),
            var components = URLComponents(url: page, resolvingAgainstBaseURL: false)
        else { return }
        components.fragment = mode.rawValue
        if let url = components.url {
            webView.loadFileURL(url, allowingReadAccessTo: page.deletingLastPathComponent())
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateAppearance() {
        guard pageLoaded else { return }
        let light = traitCollection.userInterfaceStyle == .light ? "true" : "false"
        webView.evaluateJavaScript("document.body.classList.toggle('nova-light', \(light))", completionHandler: nil)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        updateAppearance()
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel)
    }
}

/// SwiftUI-Hülle für `NovaWebJelliesView`.
public struct NovaWebJellies: UIViewRepresentable {

    private let mode: NovaWebJelliesView.Mode

    public init(mode: NovaWebJelliesView.Mode) {
        self.mode = mode
    }

    public func makeUIView(context: Context) -> NovaWebJelliesView {
        NovaWebJelliesView(mode: mode)
    }

    public func updateUIView(_ uiView: NovaWebJelliesView, context: Context) {}
}
