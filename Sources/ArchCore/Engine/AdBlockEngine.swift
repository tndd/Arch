import Foundation
import WebKit

public struct CompiledAdBlockRules: Sendable {
    public let contentRuleListJSON: String
    public let cosmeticSelectors: [String]
    public let domainCosmeticSelectors: [String: [String]]
    public let ruleCount: Int
}

public enum AdBlockEngine {
    public static let ruleListIdentifier = "dev.arch.adblocker.rules.v3"

    public static let defaultAdDomains: [String] = [
        // Global major ad networks
        "doubleclick.net",
        "googlesyndication.com",
        "googleadservices.com",
        "adservice.google.com",
        "adservice.google.co.jp",
        "pagead2.googlesyndication.com",
        "tpc.googlesyndication.com",
        "fundingchoicesmessages.google.com",
        "amazon-adsystem.com",
        "aax.amazon-adsystem.com",
        "adnxs.com",
        "adsrvr.org",
        "advertising.com",
        "adform.net",
        "adroll.com",
        "criteo.com",
        "criteo.net",
        "outbrain.com",
        "taboola.com",
        "pubmatic.com",
        "rubiconproject.com",
        "openx.net",
        "casalemedia.com",
        "indexww.com",
        "smartadserver.com",
        "moatads.com",
        "mediavine.com",
        "revcontent.com",
        "mgid.com",
        "bidswitch.net",
        "sharethrough.com",
        "triplelift.com",
        "teads.tv",
        "yieldmo.com",
        "33across.com",
        "popads.net",
        "propellerads.com",
        "exoclick.com",
        "juicyads.com",
        "trafficjunky.net",
        "adsterra.com",
        "spotxchange.com",
        "springserve.com",
        "imasdk.googleapis.com",
        "static.doubleclick.net",
        "s0.2mdn.net",
        // Major JP ad networks
        "microad.jp",
        "microad.net",
        "geniee.jp",
        "gsspcln.jp",
        "i-mobile.co.jp",
        "imobile.co.jp",
        "nend.net",
        "fluct.jp",
        "adingo.jp",
        "logly.co.jp",
        "popin.cc",
        "ad-stir.com",
        "astrsk.net",
        "im-apps.net",
        "yads.c.yimg.jp",
        "yads.yahoo.co.jp",
        "fam-ad.com",
        "a8.net",
        "valuecommerce.com",
        "accesstrade.net",
        "xmax.jp",
        "adtdp.com",
        "ladsp.com",
        "socdm.com",
        "fout.jp",
        "uzou.jp",
        "speee-ad.akamaized.net",
        "d-cache.microad.jp",
        "ads.yahoo.com",
        "ads.nicovideo.jp"
    ]

    /// Google ad-probe domains that YouTube actively checks as anti-adblock network canaries
    /// (causing artificial 3–5s playback stalls & "Experiencing interruptions?" notices when
    /// hard-blocked at the WKContentRuleList layer). On YouTube, ads are removed cleanly via
    /// JSON pruning + CSS hiding instead of tripping these network probes.
    private static let youtubeCanaryDomains: Set<String> = [
        "doubleclick.net",
        "static.doubleclick.net",
        "googlesyndication.com",
        "pagead2.googlesyndication.com",
        "tpc.googlesyndication.com",
        "googleadservices.com",
        "adservice.google.com",
        "adservice.google.co.jp",
        "imasdk.googleapis.com",
        "s0.2mdn.net"
    ]

    /// First-party & specialized ad endpoints that do not trip YouTube's anti-adblock delay.
    /// Note: WebKit regex engine does not support disjunctions (`|`).
    public static let specializedURLFilters: [String] = [
        "^https?://([^/]+\\.)?youtube\\.com/get_midroll_info"
    ]

    public static let defaultTrackerDomains: [String] = [
        "google-analytics.com",
        "analytics.google.com",
        "googletagmanager.com",
        "connect.facebook.net",
        "pixel.facebook.com",
        "analytics.tiktok.com",
        "static.ads-twitter.com",
        "analytics.twitter.com",
        "bat.bing.com",
        "clarity.ms",
        "hotjar.com",
        "static.hotjar.com",
        "mixpanel.com",
        "segment.io",
        "segment.com",
        "amplitude.com",
        "scorecardresearch.com",
        "quantserve.com",
        "newrelic.com",
        "bam.nr-data.net",
        "fullstory.com",
        "mouseflow.com",
        "crazyegg.com",
        "omtrdc.net",
        "demdex.net",
        "krxd.net",
        "bluekai.com",
        "rlcdn.com",
        "b.hatena.ne.jp/js/bookmark_button",
        "tr.line.me",
        "yjtag.yahoo.co.jp",
        "b92.yahoo.co.jp"
    ]

    public static let defaultCosmeticSelectors: [String] = [
        "ins.adsbygoogle",
        "[id^='google_ads_iframe']",
        "[id^='div-gpt-ad']",
        "[data-ad-slot]",
        "[data-google-query-id]",
        ".adsbygoogle",
        ".ad-container",
        ".ad-banner",
        ".ad-wrapper",
        ".sponsored-post",
        ".taboola-container",
        "#taboola-below-article-thumbnails",
        ".OUTBRAIN",
        "[class*='outbrain']",
        "[id*='outbrain']",
        ".criteo-ad",
        "iframe[src*='doubleclick.net']",
        "iframe[src*='googlesyndication.com']",
        "iframe[src*='yads.']"
    ]

    public static let youtubeCosmeticSelectors: [String] = [
        "#player-ads",
        "#masthead-ad",
        "ytd-ad-slot-renderer",
        "ytd-in-feed-ad-layout-renderer",
        "ytd-banner-promo-renderer",
        "ytd-promoted-sparkles-web-renderer",
        "ytd-promoted-video-renderer",
        "ytd-display-ad-renderer",
        "ytd-action-companion-ad-renderer",
        "ytd-companion-slot-renderer",
        "ytd-statement-banner-renderer",
        "ytd-brand-video-singleton-renderer",
        "ytd-mealbar-promo-renderer",
        "ytd-enforcement-message-view-model",
        "tp-yt-paper-dialog:has(ytd-enforcement-message-view-model)",
        ".ytp-ad-overlay-container",
        ".ytp-ad-message-container",
        ".ytp-ad-module",
        ".ytd-merch-shelf-renderer",
        "ytm-promoted-sparkles-web-renderer"
    ]

    public static let defaultAnnoyanceSelectors: [String] = [
        "#onetrust-consent-sdk",
        ".cc-window",
        ".cookie-banner",
        "#cookie-notice",
        "[aria-label='cookieconsent']"
    ]

    public static func buildRules(from settings: AdBlockSettings) -> CompiledAdBlockRules {
        guard settings.isEnabled else {
            return CompiledAdBlockRules(
                contentRuleListJSON: "[]",
                cosmeticSelectors: [],
                domainCosmeticSelectors: [:],
                ruleCount: 0
            )
        }

        let unlessDomains: [String] = settings.disabledDomains
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && $0.allSatisfy(\.isASCII) }
            .sorted()
            .map { "*\($0)" }

        var rules: [[String: Any]] = []
        var cosmeticSelectors: [String] = []
        var domainCosmeticSelectors: [String: [String]] = [:]

        func makeURLFilter(for domainOrPath: String) -> String {
            let escaped = escapeForWebKitRegex(domainOrPath)
            if domainOrPath.contains("/") {
                return "^https?://([^/]+\\.)?\(escaped)"
            }
            return "^https?://([^/]+\\.)?\(escaped)[:/]"
        }

        func appendDomainBlock(_ domain: String) {
            let clean = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !clean.isEmpty, clean.allSatisfy(\.isASCII) else { return }
            var trigger: [String: Any] = [
                "url-filter": makeURLFilter(for: clean),
                "load-type": ["third-party"]
            ]
            var excluded = unlessDomains
            if youtubeCanaryDomains.contains(clean) {
                for ytHost in ["*youtube.com", "*youtu.be"] where !excluded.contains(ytHost) {
                    excluded.append(ytHost)
                }
            }
            if !excluded.isEmpty {
                trigger["unless-domain"] = excluded
            }
            rules.append([
                "trigger": trigger,
                "action": ["type": "block"]
            ])
        }

        func appendSpecializedBlock(_ urlFilter: String) {
            var trigger: [String: Any] = [
                "url-filter": urlFilter
            ]
            if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            rules.append([
                "trigger": trigger,
                "action": ["type": "block"]
            ])
        }

        func appendCSSHide(_ selector: String, ifDomains: [String]? = nil) {
            let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII) else { return }
            var trigger: [String: Any] = [
                "url-filter": ".*"
            ]
            if let ifDomains, !ifDomains.isEmpty {
                trigger["if-domain"] = ifDomains
            } else if !unlessDomains.isEmpty {
                trigger["unless-domain"] = unlessDomains
            }
            rules.append([
                "trigger": trigger,
                "action": [
                    "type": "css-display-none",
                    "selector": trimmed
                ]
            ])
        }

        if settings.blockAds {
            for domain in defaultAdDomains {
                appendDomainBlock(domain)
            }
            for filter in specializedURLFilters {
                appendSpecializedBlock(filter)
            }
            cosmeticSelectors.append(contentsOf: defaultCosmeticSelectors)

            // Apply YouTube-specific CSS hiding natively unless youtube.com is whitelisted
            if !settings.disabledDomains.contains("youtube.com") {
                domainCosmeticSelectors["youtube.com", default: []].append(contentsOf: youtubeCosmeticSelectors)
                // Simple selectors compatible with WebKit Content Blocker CSS
                let simpleYTSelectors = youtubeCosmeticSelectors.filter { !$0.contains(":has(") }
                appendCSSHide(simpleYTSelectors.joined(separator: ", "), ifDomains: ["*youtube.com"])
            }
        }

        if settings.blockTrackers {
            for domain in defaultTrackerDomains {
                appendDomainBlock(domain)
            }
        }

        if settings.blockAnnoyances {
            cosmeticSelectors.append(contentsOf: defaultAnnoyanceSelectors)
        }

        // Parse custom uBlock/ABP-style rules
        let customLines = settings.customFilters.components(separatedBy: .newlines)
        for rawLine in customLines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("!") || line.hasPrefix("# ") || line == "#" {
                continue
            }

            if let range = line.range(of: "##") {
                let domainPrefix = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let selector = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                guard !selector.isEmpty else { continue }
                if domainPrefix.isEmpty {
                    cosmeticSelectors.append(selector)
                } else {
                    let domains = domainPrefix
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                        .filter { !$0.isEmpty && $0.allSatisfy(\.isASCII) }
                    for d in domains {
                        domainCosmeticSelectors[d, default: []].append(selector)
                    }
                    if !selector.contains(":has(") {
                        let ifDomains = domains.map { "*\($0)" }
                        appendCSSHide(selector, ifDomains: ifDomains)
                    }
                }
            } else if line.hasPrefix("||") {
                var domain = String(line.dropFirst(2))
                if let caretIdx = domain.firstIndex(of: "^") {
                    domain = String(domain[..<caretIdx])
                }
                if let slashIdx = domain.firstIndex(of: "/") {
                    domain = String(domain[..<slashIdx])
                }
                if !domain.isEmpty {
                    var trigger: [String: Any] = [
                        "url-filter": makeURLFilter(for: domain.lowercased())
                    ]
                    if !unlessDomains.isEmpty {
                        trigger["unless-domain"] = unlessDomains
                    }
                    rules.append([
                        "trigger": trigger,
                        "action": ["type": "block"]
                    ])
                }
            } else if !line.contains(" "), line.contains("."), line.allSatisfy(\.isASCII) {
                appendDomainBlock(line)
            }
        }

        if !cosmeticSelectors.isEmpty {
            let uniqueSelectors = Array(NSOrderedSet(array: cosmeticSelectors)) as? [String] ?? cosmeticSelectors
            appendCSSHide(uniqueSelectors.joined(separator: ", "))
            cosmeticSelectors = uniqueSelectors
        }

        let jsonData = (try? JSONSerialization.data(withJSONObject: rules, options: [])) ?? Data("[]".utf8)
        let jsonString = String(data: jsonData, encoding: .utf8) ?? "[]"

        return CompiledAdBlockRules(
            contentRuleListJSON: jsonString,
            cosmeticSelectors: cosmeticSelectors,
            domainCosmeticSelectors: domainCosmeticSelectors,
            ruleCount: rules.count
        )
    }

    /// Generates an aggressive uBlock-inspired script:
    /// 1) On YouTube: prunes adPlacements/playerAds/adSlots from fetch/XHR/ytInitialPlayerResponse
    ///    AND guards the <video> player with instant mute+seek+skip fallback & cosmetic hiding.
    /// 2) On all sites: applies cosmetic filters & reports blocked count back to Swift.
    public static func cosmeticUserScriptSource(settings: AdBlockSettings, compiled: CompiledAdBlockRules) -> String {
        guard settings.isEnabled else {
            return ""
        }

        let disabledArray = Array(settings.disabledDomains).sorted()
        let disabledJSON = encodeJSON(disabledArray)
        let selectorsJSON = encodeJSON(compiled.cosmeticSelectors)
        let domainSelectorsJSON = encodeJSON(compiled.domainCosmeticSelectors)
        let blockAdsBool = settings.blockAds ? "true" : "false"

        return """
        (function() {
            const disabledDomains = new Set(\(disabledJSON));
            const host = (window.location.hostname || '').toLowerCase().replace(/^www\\./, '');
            if (!host || disabledDomains.has(host)) return;

            let blockedCount = 0;
            function reportBlocked(delta) {
                if (delta <= 0) return;
                blockedCount += delta;
                try {
                    window.webkit?.messageHandlers?.archAdBlock?.postMessage({ blocked: blockedCount });
                } catch (_) {}
            }

            // =================================================================
            // Layer 2 & 3: YouTube uBlock-style JSON Prune + Instant Ad Guard
            // =================================================================
            const isYouTube = \(blockAdsBool) && (host === 'youtube.com' || host.endsWith('.youtube.com') || host === 'youtu.be');
            if (isYouTube) {
                const AD_KEYS = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];

                function pruneYouTubeObject(obj) {
                    if (!obj || typeof obj !== 'object') return false;
                    let pruned = false;
                    for (const key of AD_KEYS) {
                        if (Object.prototype.hasOwnProperty.call(obj, key)) {
                            const val = obj[key];
                            if (Array.isArray(val) && val.length > 0) {
                                obj[key] = [];
                                pruned = true;
                            } else if (val && !Array.isArray(val)) {
                                delete obj[key];
                                pruned = true;
                            }
                        }
                    }
                    if (obj.playerResponse && typeof obj.playerResponse === 'object') {
                        if (pruneYouTubeObject(obj.playerResponse)) pruned = true;
                    }
                    if (Array.isArray(obj)) {
                        for (let i = 0; i < obj.length; i++) {
                            if (pruneYouTubeObject(obj[i])) pruned = true;
                        }
                    }
                    return pruned;
                }

                // Trap initial inline ytInitialPlayerResponse assignment
                try {
                    let _ytPlayerResp = window.ytInitialPlayerResponse;
                    if (_ytPlayerResp) {
                        if (pruneYouTubeObject(_ytPlayerResp)) reportBlocked(1);
                    }
                    Object.defineProperty(window, 'ytInitialPlayerResponse', {
                        configurable: true,
                        enumerable: true,
                        get() { return _ytPlayerResp; },
                        set(val) {
                            if (pruneYouTubeObject(val)) reportBlocked(1);
                            _ytPlayerResp = val;
                        }
                    });
                } catch (_) {}

                // Intercept JSON.parse for YouTube player payloads
                try {
                    const origParse = JSON.parse;
                    JSON.parse = function(text, reviver) {
                        const result = origParse.call(this, text, reviver);
                        if (result && typeof result === 'object' && (result.adPlacements || result.playerAds || result.adSlots || result.playerResponse)) {
                            if (pruneYouTubeObject(result)) reportBlocked(1);
                        }
                        return result;
                    };
                } catch (_) {}

                // Intercept fetch() for /youtubei/v1/player and /youtubei/v1/next
                // (Let telemetry/canary requests pass untouched so YouTube does not trigger
                // its artificial playback delay / "Experiencing interruptions?" anti-adblock stall.)
                try {
                    const origFetch = window.fetch;
                    window.fetch = async function(...args) {
                        const reqUrl = typeof args[0] === 'string' ? args[0] : (args[0]?.url || '');
                        const response = await origFetch.apply(this, args);
                        if (reqUrl.includes('/youtubei/v1/player') || reqUrl.includes('/youtubei/v1/next')) {
                            try {
                                const cloned = response.clone();
                                const json = await cloned.json();
                                if (pruneYouTubeObject(json)) {
                                    reportBlocked(1);
                                    const headers = new Headers(response.headers);
                                    headers.delete('content-length');
                                    return new Response(JSON.stringify(json), {
                                        status: response.status,
                                        statusText: response.statusText,
                                        headers
                                    });
                                }
                            } catch (_) {}
                        }
                        return response;
                    };
                } catch (_) {}

                // Player DOM fallback: instant skip / fast-forward / mute during any residual ad
                let savedMuted = null;
                let savedRate = null;
                let handlingAd = false;

                function handleYouTubePlayerAd() {
                    const player = document.querySelector('#movie_player, .html5-video-player');
                    if (!player) return;

                    const isAd = player.classList.contains('ad-showing')
                        || player.classList.contains('ad-interrupting')
                        || !!document.querySelector('.ytp-ad-player-overlay, .ytp-ad-player-overlay-layout');

                    const video = player.querySelector('video.html5-main-video') || player.querySelector('video');

                    if (isAd) {
                        if (!handlingAd) {
                            handlingAd = true;
                            reportBlocked(1);
                            if (video) {
                                savedMuted = video.muted;
                                savedRate = video.playbackRate;
                            }
                        }

                        // Click any skip button immediately (handles modern & legacy YouTube DOM)
                        const skipSelectors = [
                            '.ytp-skip-ad-button',
                            '.ytp-ad-skip-button',
                            '.ytp-ad-skip-button-modern',
                            '.ytp-ad-skip-button-slot button',
                            'button.ytp-skip-ad-button',
                            '[id^="skip-button"] button'
                        ];
                        for (const sel of skipSelectors) {
                            const btn = document.querySelector(sel);
                            if (btn) {
                                try {
                                    btn.click();
                                    btn.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
                                    btn.dispatchEvent(new MouseEvent('mouseup', { bubbles: true }));
                                    btn.dispatchEvent(new MouseEvent('click', { bubbles: true }));
                                } catch (_) {}
                            }
                        }

                        // Mute & seek immediately to end of ad segment
                        if (video) {
                            try {
                                video.muted = true;
                                if (isFinite(video.duration) && video.duration > 0 && video.duration < 600) {
                                    if (video.currentTime < video.duration - 0.1) {
                                        video.currentTime = video.duration;
                                    }
                                }
                                if (video.playbackRate < 16) {
                                    video.playbackRate = 16;
                                }
                                if (video.paused) {
                                    video.play().catch(() => {});
                                }
                            } catch (_) {}
                        }
                    } else if (handlingAd) {
                        handlingAd = false;
                        if (video) {
                            try {
                                if (savedMuted !== null) video.muted = savedMuted;
                                video.playbackRate = (savedRate && savedRate > 0 && savedRate <= 4) ? savedRate : 1;
                            } catch (_) {}
                        }
                        savedMuted = null;
                        savedRate = null;
                    }

                    // Dismiss anti-adblock popup if it ever appears
                    const enforcement = document.querySelector('ytd-enforcement-message-view-model');
                    if (enforcement) {
                        const dialog = enforcement.closest('tp-yt-paper-dialog');
                        if (dialog) dialog.remove();
                        const backdrop = document.querySelector('tp-yt-iron-overlay-backdrop');
                        if (backdrop) backdrop.remove();
                        if (video && video.paused) {
                            video.play().catch(() => {});
                        }
                        reportBlocked(1);
                    }
                }

                // Inject YouTube-specific CSS immediately to prevent flash of ad cards/banners
                function injectYouTubeCSS() {
                    const id = 'arch-yt-adblock-css';
                    if (document.getElementById(id)) return;
                    const style = document.createElement('style');
                    style.id = id;
                    style.textContent = `
                        #player-ads, #masthead-ad, ytd-ad-slot-renderer,
                        ytd-in-feed-ad-layout-renderer, ytd-banner-promo-renderer,
                        ytd-promoted-sparkles-web-renderer, ytd-promoted-video-renderer,
                        ytd-display-ad-renderer, ytd-action-companion-ad-renderer,
                        ytd-companion-slot-renderer, ytd-statement-banner-renderer,
                        ytd-mealbar-promo-renderer, ytd-enforcement-message-view-model,
                        .ytp-ad-overlay-container, .ytp-ad-message-container,
                        .ytp-ad-text-overlay, .ytp-ad-player-overlay-instream-info {
                            display: none !important;
                        }
                    `;
                    (document.head || document.documentElement)?.appendChild(style);
                }

                // Energy-efficient event-driven YouTube ad watcher (zero idle polling!)
                let adCheckScheduled = { pending: false };
                function scheduleYouTubeAdCheck() {
                    if (document.hidden || adCheckScheduled.pending) return;
                    adCheckScheduled.pending = true;
                    requestAnimationFrame(() => {
                        adCheckScheduled.pending = false;
                        handleYouTubePlayerAd();
                    });
                }

                let activeAdBurstTimer = null;
                function syncAdBurstTimer() {
                    const player = document.querySelector('#movie_player, .html5-video-player');
                    const isAdNow = !document.hidden && player && (
                        player.classList.contains('ad-showing')
                        || player.classList.contains('ad-interrupting')
                    );
                    if (isAdNow && !activeAdBurstTimer) {
                        activeAdBurstTimer = setInterval(() => {
                            if (document.hidden) {
                                clearInterval(activeAdBurstTimer);
                                activeAdBurstTimer = null;
                                return;
                            }
                            handleYouTubePlayerAd();
                            const p = document.querySelector('#movie_player, .html5-video-player');
                            if (!p || (!p.classList.contains('ad-showing') && !p.classList.contains('ad-interrupting'))) {
                                clearInterval(activeAdBurstTimer);
                                activeAdBurstTimer = null;
                            }
                        }, 150);
                    } else if (!isAdNow && activeAdBurstTimer) {
                        clearInterval(activeAdBurstTimer);
                        activeAdBurstTimer = null;
                    }
                }

                function attachYouTubeObserver() {
                    injectYouTubeCSS();
                    handleYouTubePlayerAd();
                    syncAdBurstTimer();

                    const ytObserver = new MutationObserver(() => {
                        scheduleYouTubeAdCheck();
                        syncAdBurstTimer();
                    });

                    const player = document.querySelector('#movie_player, .html5-video-player');
                    if (player) {
                        ytObserver.observe(player, { attributes: true, attributeFilter: ['class'], childList: true });
                    } else if (document.documentElement) {
                        ytObserver.observe(document.documentElement, { childList: true, subtree: true });
                    }

                    document.addEventListener('yt-navigate-finish', () => {
                        scheduleYouTubeAdCheck();
                        syncAdBurstTimer();
                    }, { passive: true });
                    document.addEventListener('visibilitychange', () => {
                        if (!document.hidden) {
                            scheduleYouTubeAdCheck();
                        }
                        syncAdBurstTimer();
                    }, { passive: true });
                }

                if (document.readyState === 'loading') {
                    document.addEventListener('DOMContentLoaded', attachYouTubeObserver, { once: true });
                } else {
                    attachYouTubeObserver();
                }
            }

            // =================================================================
            // General Cosmetic Filter Engine
            // =================================================================
            const globalSelectors = \(selectorsJSON);
            const domainMap = \(domainSelectorsJSON);
            let activeSelectors = globalSelectors.slice();
            for (const [domain, sels] of Object.entries(domainMap)) {
                if (host === domain || host.endsWith('.' + domain)) {
                    activeSelectors = activeSelectors.concat(sels);
                }
            }
            if (activeSelectors.length === 0) return;

            const combined = activeSelectors.join(', ');

            function sweep() {
                let newlyHidden = 0;
                try {
                    const nodes = document.querySelectorAll(combined);
                    for (const el of nodes) {
                        if (!el.dataset.archBlocked) {
                            el.dataset.archBlocked = '1';
                            el.style.setProperty('display', 'none', 'important');
                            newlyHidden++;
                        }
                    }
                } catch (_) {}
                if (newlyHidden > 0) {
                    reportBlocked(newlyHidden);
                }
            }

            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', sweep, { once: true });
            } else {
                sweep();
            }

            let timer = null;
            const observer = new MutationObserver(() => {
                if (timer) return;
                timer = setTimeout(() => {
                    timer = null;
                    sweep();
                }, 250);
            });
            if (document.documentElement) {
                observer.observe(document.documentElement, { childList: true, subtree: true });
            }
        })();
        """
    }

    @MainActor
    public static func compileContentRuleList(from settings: AdBlockSettings) async -> (WKContentRuleList?, CompiledAdBlockRules) {
        let compiled = buildRules(from: settings)
        guard settings.isEnabled, compiled.ruleCount > 0 else {
            return (nil, compiled)
        }

        let store = WKContentRuleListStore.default()
        let ruleList: WKContentRuleList? = await withCheckedContinuation { continuation in
            store?.compileContentRuleList(
                forIdentifier: ruleListIdentifier,
                encodedContentRuleList: compiled.contentRuleListJSON
            ) { list, _ in
                continuation.resume(returning: list)
            }
        }
        return (ruleList, compiled)
    }

    private static func escapeForWebKitRegex(_ literal: String) -> String {
        let special = Set(".+*?^$()[]{}|\\")
        var result = ""
        result.reserveCapacity(literal.count * 2)
        for ch in literal {
            if special.contains(ch) {
                result.append("\\")
            }
            result.append(ch)
        }
        return result
    }

    private static func encodeJSON<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }
}
