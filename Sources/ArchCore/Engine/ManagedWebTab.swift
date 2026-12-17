import AppKit
import Foundation
import Observation
@preconcurrency import WebKit

@MainActor
@Observable
public final class TabRuntimeState {
    public var title: String
    public var url: URL?
    public var isLoading: Bool = false
    public var estimatedProgress: Double = 0
    public var canGoBack: Bool = false
    public var canGoForward: Bool = false
    public var blockedCount: Int = 0

    public init(title: String = "New Tab", url: URL? = nil) {
        self.title = title
        self.url = url
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
public final class ManagedWebTab: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    public let tabID: UUID
    public let spaceID: UUID
    public let webView: WKWebView
    public let runtime: TabRuntimeState

    public var onMetadataChanged: ((UUID, String?, String?) -> Void)?
    public var onOpenNewTab: ((URL, UUID) -> Void)?
    public var onDidFinishLoad: ((UUID, URL?) -> Void)?

    private var observations: [NSKeyValueObservation] = []

    public init(
        tab: BrowserTab,
        space: Space,
        contentRuleList: WKContentRuleList?,
        adBlockSettings: AdBlockSettings,
        compiledAdBlock: CompiledAdBlockRules,
        darkModeSettings: DarkModeSettings,
        useOverlayScrollbars: Bool = true,
        experimentalSettings: ExperimentalEngineSettings = ExperimentalEngineSettings()
    ) {
        self.tabID = tab.id
        self.spaceID = space.id
        self.runtime = TabRuntimeState(title: tab.title, url: tab.url)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: space.profileID)
        config.applicationNameForUserAgent = "Version/\(MediaCompatibility.safariVersionString) Safari/605.1.15"
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.defaultWebpagePreferences.preferredContentMode = .desktop
        WebKitSPI.applyConfiguration(config, settings: experimentalSettings)

        let controller = WKUserContentController()
        if let contentRuleList {
            controller.add(contentRuleList)
        }
        config.userContentController = controller

        self.webView = WKWebView(frame: .zero, configuration: config)
        self.webView.customUserAgent = MediaCompatibility.safariCompatibleUserAgent
        self.webView.allowsBackForwardNavigationGestures = true
        self.webView.allowsMagnification = true
        self.webView.isInspectable = true
        // Keep WKWebView opaque (drawsBackground = true) so WindowServer can occlusion-cull
        // behind the web viewport instead of alpha-blending the entire screen every frame.
        self.webView.underPageBackgroundColor = .windowBackgroundColor

        super.init()

        self.webView.navigationDelegate = self
        self.webView.uiDelegate = self

        let weakHandler = WeakScriptMessageHandler(self)
        controller.add(weakHandler, name: "archAdBlock")
        controller.add(weakHandler, name: "archFavicon")

        updateUserScripts(
            adBlockSettings: adBlockSettings,
            compiledAdBlock: compiledAdBlock,
            darkModeSettings: darkModeSettings,
            useOverlayScrollbars: useOverlayScrollbars
        )

        setupObservations()

        if let initialURL = tab.url {
            self.webView.load(URLRequest(url: initialURL))
        }
    }

    deinit {
        observations.forEach { $0.invalidate() }
    }

    public func teardown() {
        observations.forEach { $0.invalidate() }
        observations.removeAll()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "archAdBlock")
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "archFavicon")
        webView.removeFromSuperview()
    }

    public func load(url: URL) {
        runtime.blockedCount = 0
        webView.load(URLRequest(url: url))
    }

    public func updateContentRules(
        contentRuleList: WKContentRuleList?,
        adBlockSettings: AdBlockSettings,
        compiledAdBlock: CompiledAdBlockRules,
        darkModeSettings: DarkModeSettings,
        useOverlayScrollbars: Bool = true
    ) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if let contentRuleList {
            controller.add(contentRuleList)
        }
        updateUserScripts(
            adBlockSettings: adBlockSettings,
            compiledAdBlock: compiledAdBlock,
            darkModeSettings: darkModeSettings,
            useOverlayScrollbars: useOverlayScrollbars
        )
    }

    public func updateUserScripts(
        adBlockSettings: AdBlockSettings,
        compiledAdBlock: CompiledAdBlockRules,
        darkModeSettings: DarkModeSettings,
        useOverlayScrollbars: Bool = true
    ) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()

        let darkStartSource = DarkModeEngine.documentStartScript(settings: darkModeSettings)
        let darkScript = WKUserScript(
            source: darkStartSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        controller.addUserScript(darkScript)

        if useOverlayScrollbars {
            let scrollbarScript = WKUserScript(
                source: OverlayScrollbarEngine.scriptSource(isEnabled: true),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
            controller.addUserScript(scrollbarScript)
        }

        let cosmeticSource = AdBlockEngine.cosmeticUserScriptSource(
            settings: adBlockSettings,
            compiled: compiledAdBlock
        )
        if !cosmeticSource.isEmpty {
            let adScript = WKUserScript(
                source: cosmeticSource,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
            controller.addUserScript(adScript)
        }

        let faviconObserverScript = WKUserScript(
            source: Self.faviconExtractorJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        controller.addUserScript(faviconObserverScript)
    }

    private static let faviconExtractorJS: String = """
    (function() {
        let lastSent = '';
        function pickBestIcon() {
            const links = Array.from(document.querySelectorAll('link[rel~="icon"]'));
            if (!links.length) return;
            const prefersDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
            let bestHref = '';
            let bestScore = -999;

            for (const link of links) {
                const href = link.href;
                if (!href || !href.startsWith('http')) continue;
                const rel = (link.getAttribute('rel') || '').toLowerCase();
                if (rel.includes('mask-icon') || rel.includes('apple-touch-icon')) continue;
                const type = (link.getAttribute('type') || '').toLowerCase();
                const media = (link.getAttribute('media') || '').toLowerCase();
                const lower = href.toLowerCase();

                let score = 10;
                if (type.includes('svg') || lower.endsWith('.svg')) score += 40;
                else if (type.includes('png') || lower.endsWith('.png')) score += 25;
                if (media.includes('dark')) score += prefersDark ? 60 : -50;
                if (media.includes('light')) score += prefersDark ? -30 : 60;
                if (lower.includes('dark')) score += prefersDark ? 20 : -20;

                if (score > bestScore) {
                    bestScore = score;
                    bestHref = href;
                }
            }

            if (bestHref && bestHref !== lastSent) {
                lastSent = bestHref;
                try {
                    window.webkit?.messageHandlers?.archFavicon?.postMessage({
                        host: window.location.hostname || '',
                        href: bestHref
                    });
                } catch (_) {}
            }
        }

        pickBestIcon();
        setTimeout(pickBestIcon, 600);
        if (document.head) {
            const obs = new MutationObserver(() => pickBestIcon());
            obs.observe(document.head, { childList: true, subtree: true, attributes: true, attributeFilter: ['href'] });
        }
    })();
    """

    public func applyDarkModeLive(settings: DarkModeSettings) {
        let host = URLResolver.host(for: webView.url ?? runtime.url)
        let config = settings.effectiveConfig(forHost: host)
        let script = DarkModeEngine.liveUpdateScript(for: config)
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    public func applyOverlayScrollbarLive(isEnabled: Bool) {
        let script = OverlayScrollbarEngine.scriptSource(isEnabled: isEnabled)
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    /// Public WebKit power-saving helper: suspends or resumes media playback when tab visibility changes.
    public func setMediaPlaybackSuspended(_ suspended: Bool) {
        webView.setAllMediaPlaybackSuspended(suspended, completionHandler: nil)
    }

    /// Queries WebKit's public media playback state so auto-sleep avoids interrupting background audio/video.
    public func isMediaPlaying() async -> Bool {
        await withCheckedContinuation { continuation in
            webView.requestMediaPlaybackState { state in
                continuation.resume(returning: state == .playing)
            }
        }
    }

    /// Delegates experimental WebKit SPI preference updates to the isolated `WebKitSPI` module.
    public func applyExperimentalSettings(_ settings: ExperimentalEngineSettings) {
        WebKitSPI.applyLivePreferences(to: webView, settings: settings)
    }

    /// Delegates background animation freeze & optional deep page suspend to `WebKitSPI`.
    public func setBackgroundPowerState(_ isBackground: Bool, settings: ExperimentalEngineSettings) {
        WebKitSPI.setBackgroundState(isBackground: isBackground, for: webView, settings: settings)
    }

    public func spiDiagnostics() -> WebKitTabDiagnostics {
        WebKitSPI.inspectTab(webView)
    }

    private func setupObservations() {
        observations = [
            webView.observe(\.title, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let newTitle = self.webView.title, !newTitle.isEmpty {
                        self.runtime.title = newTitle
                        self.onMetadataChanged?(self.tabID, newTitle, nil)
                    }
                }
            },
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let newURL = self.webView.url
                    self.runtime.url = newURL
                    if let urlString = newURL?.absoluteString {
                        self.onMetadataChanged?(self.tabID, nil, urlString)
                    }
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.runtime.isLoading = self.webView.isLoading
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.runtime.estimatedProgress = self.webView.estimatedProgress
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.runtime.canGoBack = self.webView.canGoBack
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.runtime.canGoForward = self.webView.canGoForward
                }
            }
        ]
    }

    // MARK: - WKNavigationDelegate

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        runtime.blockedCount = 0
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onDidFinishLoad?(tabID, webView.url)
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        // Middle-click or Cmd-click opens link in a new tab
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url {
            let flags = navigationAction.modifierFlags
            if flags.contains(.command) || navigationAction.buttonNumber == 2 {
                onOpenNewTab?(url, spaceID)
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    // MARK: - WKUIDelegate

    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            onOpenNewTab?(url, spaceID)
        }
        return nil
    }

    public func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void
    ) {
        decisionHandler(.prompt)
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Arch"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        completionHandler()
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = frame.request.url?.host ?? "Arch"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        completionHandler(response == .alertFirstButtonReturn)
    }

    // MARK: - WKScriptMessageHandler

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "archAdBlock",
           let body = message.body as? [String: Any],
           let count = body["blocked"] as? Int {
            runtime.blockedCount = count
            return
        }

        if message.name == "archFavicon",
           let body = message.body as? [String: Any],
           let rawHost = body["host"] as? String,
           let href = body["href"] as? String,
           let url = URL(string: href) {
            let normalized = rawHost.lowercased().hasPrefix("www.") ? String(rawHost.lowercased().dropFirst(4)) : rawHost.lowercased()
            FaviconCache.shared.registerLiveIconURL(url, forHost: normalized)
        }
    }
}
