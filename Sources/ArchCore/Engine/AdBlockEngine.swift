import Foundation
import WebKit

public struct CompiledAdBlockRules: Sendable {
    public let contentRuleListJSON: String
    public let cosmeticSelectors: [String]
    public let domainCosmeticSelectors: [String: [String]]
    public let ruleCount: Int
}

public enum AdBlockEngine {
    public static let ruleListIdentifier = "dev.arch.adblocker.rules.v5"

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
        "s0.2mdn.net",
        "google-analytics.com",
        "analytics.google.com",
        "googletagmanager.com"
    ]

    /// First-party & specialized ad endpoints that do not trip YouTube's anti-adblock delay.
    /// Note: WebKit regex engine does not support disjunctions (`|`).
    public static let specializedURLFilters: [String] = []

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
        // Note: intentionally do NOT hide `#player-ads` — YouTube checks its computed style
        // as an anti-adblock honeypot (uBlock Origin explicitly whitelists `youtube.com#@##player-ads`).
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
        "#toast:has(> #text-container > yt-formatted-string#text.yt-notification-action-renderer)",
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

        func appendCSSHide(_ selector: String, ifDomains: [String]? = nil, extraUnlessDomains: [String] = []) {
            let trimmed = selector.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.allSatisfy(\.isASCII) else { return }
            var trigger: [String: Any] = [
                "url-filter": ".*"
            ]
            if let ifDomains, !ifDomains.isEmpty {
                trigger["if-domain"] = ifDomains
            } else {
                var excluded = unlessDomains
                for d in extraUnlessDomains where !excluded.contains(d) {
                    excluded.append(d)
                }
                if !excluded.isEmpty {
                    trigger["unless-domain"] = excluded
                }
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
            // Exclude YouTube from generic cosmetic selectors (.ad-container, .adsbygoogle, .ad-banner, etc.)
            // because YouTube injects hidden bait elements with those exact classes to detect ad blockers.
            appendCSSHide(uniqueSelectors.joined(separator: ", "), extraUnlessDomains: ["*youtube.com", "*youtu.be"])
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

    /// Legacy combined script wrapper (retained for unit tests). Live tabs use the world-isolated
    /// `youtubePageUserScriptSource` (`.page`) + `generalCosmeticClientScriptSource` (`.defaultClient`)
    /// so `window.webkit.messageHandlers` is never exposed to websites.
    public static func cosmeticUserScriptSource(settings: AdBlockSettings, compiled: CompiledAdBlockRules) -> String {
        guard settings.isEnabled else { return "" }
        let yt = youtubePageUserScriptSource(settings: settings, eventChannel: "arch-adblock-yt")
        let general = generalCosmeticClientScriptSource(settings: settings, compiled: compiled, eventChannel: "arch-adblock-yt")
        return yt + "\n" + general
    }

    /// Runs in `.page` world ONLY on `youtube.com` / `youtu.be` (returns immediately on line 1 for all other sites).
    /// Never accesses `window.webkit`; forwards blocked counts to `.defaultClient` via a private `CustomEvent`.
    public static func youtubePageUserScriptSource(settings: AdBlockSettings, eventChannel: String) -> String {
        guard settings.isEnabled, settings.blockAds else {
            return ""
        }

        let disabledArray = Array(settings.disabledDomains).sorted()
        let disabledJSON = encodeJSON(disabledArray)
        let channelJSON = encodeJSON(eventChannel)

        return """
        (function() {
            const host = (window.location.hostname || '').toLowerCase().replace(/^www\\./, '');
            const isYouTube = (host === 'youtube.com' || host.endsWith('.youtube.com') || host === 'youtu.be');
            if (!isYouTube) return;
            const disabledDomains = new Set(\(disabledJSON));
            if (disabledDomains.has(host)) return;

            const eventChannel = \(channelJSON);
            let blockedCount = 0;
            function reportBlocked(delta) {
                if (delta <= 0) return;
                blockedCount += delta;
                try {
                    document.dispatchEvent(new CustomEvent(eventChannel, {
                        detail: JSON.stringify({ blocked: blockedCount })
                    }));
                } catch (_) {}
            }

            // =================================================================
            // Layer 2 & 3: YouTube uBlock Origin 2026-parity Anti-Stall + JSON Prune + Instant Ad Guard
            // =================================================================
            if (isYouTube) {
                // Disguise wrapped builtins so YouTube integrity checks still see [native code]
                const nativeToStringMap = new WeakMap();
                const origFnToString = Function.prototype.toString;
                function maskNative(fn, name) {
                    nativeToStringMap.set(fn, `function ${name}() { [native code] }`);
                    return fn;
                }
                try {
                    const wrappedToString = function toString() {
                        if (nativeToStringMap.has(this)) return nativeToStringMap.get(this);
                        return origFnToString.apply(this, arguments);
                    };
                    nativeToStringMap.set(wrappedToString, 'function toString() { [native code] }');
                    Function.prototype.toString = wrappedToString;
                } catch (_) {}

                // 1) Defuse YouTube's `onAbnormalityDetected` promise trap (uBO quick-fixes)
                try {
                    const origThen = Promise.prototype.then;
                    const proxiedThen = new Proxy(origThen, {
                        apply(target, thisArg, args) {
                            const fn = args[0];
                            if (typeof fn === 'function' && origFnToString.call(fn).includes('onAbnormalityDetected')) {
                                args[0] = function() {};
                            }
                            return Reflect.apply(target, thisArg, args);
                        }
                    });
                    maskNative(proxiedThen, 'then');
                    Promise.prototype.then = proxiedThen;
                } catch (_) {}

                // 2) uBO `nano-stb` equivalent: collapse YouTube's artificial ~17s anti-adblock stall timer
                try {
                    const origSetTimeout = window.setTimeout;
                    const boostedSetTimeout = maskNative(function setTimeout(fn, delay, ...rest) {
                        if (typeof fn === 'function' && typeof delay === 'number' && delay >= 16500 && delay <= 17500) {
                            try {
                                const src = origFnToString.call(fn);
                                if (src.includes('[native code]')) {
                                    return origSetTimeout.call(this, fn, Math.max(1, Math.round(delay * 0.001)), ...rest);
                                }
                            } catch (_) {}
                        }
                        return origSetTimeout.call(this, fn, delay, ...rest);
                    }, 'setTimeout');
                    window.setTimeout = boostedSetTimeout;
                } catch (_) {}

                // 3) Deep JSON pruner covering ytInitialPlayerResponse, /player, /get_watch, /next, /playlist, /resolve_url
                const AD_KEYS = ['adPlacements', 'playerAds', 'adSlots', 'legacyImportant'];

                function pruneYouTubeObject(obj) {
                    if (!obj || typeof obj !== 'object') return false;
                    let pruned = false;
                    if (Array.isArray(obj)) {
                        for (let i = 0; i < obj.length; i++) {
                            if (pruneYouTubeObject(obj[i])) pruned = true;
                        }
                        return pruned;
                    }
                    for (const key of AD_KEYS) {
                        if (Object.prototype.hasOwnProperty.call(obj, key)) {
                            delete obj[key];
                            pruned = true;
                        }
                    }
                    if (obj.playerResponse && typeof obj.playerResponse === 'object') {
                        if (pruneYouTubeObject(obj.playerResponse)) pruned = true;
                    }
                    const prefetchPR = obj.endpoint?.watchEndpoint?.unserializedPrefetchData?.playerResponse;
                    if (prefetchPR && typeof prefetchPR === 'object') {
                        if (pruneYouTubeObject(prefetchPR)) pruned = true;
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
                    JSON.parse = maskNative(function parse(text, reviver) {
                        const result = origParse.call(this, text, reviver);
                        if (result && typeof result === 'object') {
                            if (Array.isArray(result)
                                || result.adPlacements
                                || result.playerAds
                                || result.adSlots
                                || result.playerResponse
                                || result.endpoint?.watchEndpoint?.unserializedPrefetchData?.playerResponse) {
                                if (pruneYouTubeObject(result)) reportBlocked(1);
                            }
                        }
                        return result;
                    }, 'parse');
                } catch (_) {}

                // 4) uBO outbound JSON.stringify & stall-recovery engine (bypasses "Experiencing interruptions?" dead buffer)
                const YT_RECOVERY_MODES = location.href.startsWith('https://www.youtube.com/embed/')
                    ? ['channel', 'eafg']
                    : ['channel', 'oaeb', 'eafg'];
                let recoveryQueue = YT_RECOVERY_MODES.slice();
                let stallTriggered = false;
                let baseClientUA = null;

                function getBaseClientUA() {
                    if (!baseClientUA && window.ytcfg?.data_?.INNERTUBE_CONTEXT?.client?.userAgent) {
                        baseClientUA = window.ytcfg.data_.INNERTUBE_CONTEXT.client.userAgent;
                    }
                    return baseClientUA;
                }

                function setRecoveryTag(tag) {
                    const origUA = getBaseClientUA();
                    if (!origUA || !window.ytcfg?.data_?.INNERTUBE_CONTEXT?.client) return;
                    if (tag) {
                        const match = origUA.match(/Mozilla\\/5\\.0 \\([^)]+/);
                        window.ytcfg.data_.INNERTUBE_CONTEXT.client.userAgent = match
                            ? origUA.replace(match[0], match[0] + '; ' + tag)
                            : origUA;
                    } else {
                        window.ytcfg.data_.INNERTUBE_CONTEXT.client.userAgent = origUA;
                    }
                }

                function readPlayerSnapshot() {
                    const player = document.getElementById('movie_player');
                    return {
                        player,
                        response: player?.getPlayerResponse?.(),
                        stats: player?.getStatsForNerds?.(),
                        progress: player?.getProgressState?.(),
                        isBuffering: player?.getPlayerStateObject?.()?.isBuffering
                    };
                }

                function isStalledBuffer(isBuffering, stats, queue) {
                    return Boolean(isBuffering && stats?.buffer_health_seconds === '0.00 s' && stats?.resolution === '0x0' && queue.length > 0);
                }

                function markStallIfNeeded() {
                    const { player, response, stats, isBuffering } = readPlayerSnapshot();
                    if (!stallTriggered && player && isStalledBuffer(isBuffering, stats, recoveryQueue)) {
                        if (response?.playbackTracking?.videostatsPlaybackUrl?.baseUrl?.includes?.('reloadxhr')) {
                            recoveryQueue = recoveryQueue.slice(1);
                        }
                        stallTriggered = true;
                        scheduleYouTubeAdCheck();
                    }
                }

                // Patch outbound JSON.stringify for recovery clientScreen/params (exact uBO quick-fixes rules)
                try {
                    const origStringify = JSON.stringify;
                    JSON.stringify = maskNative(function stringify(value, replacer, space) {
                        if (value && typeof value === 'object') {
                            try {
                                const client = value.context?.client;
                                const ua = client?.userAgent;
                                if (typeof ua === 'string') {
                                    if (value.createCommentParams) {
                                        client.userAgent = ua.replace(/; (channel|oaeb|eafg|yaf4)\\b/, '');
                                    } else if (value.attestationRequest) {
                                        if (ua.includes('channel') && client.clientName === 'WEB') {
                                            client.clientScreen = 'CHANNEL';
                                        }
                                        if (ua.includes('oaeb')) {
                                            value.params = 'oAEBogYBLg';
                                        } else if (ua.includes('eafg')) {
                                            value.params = 'eAFgAQ';
                                        }
                                        if (/channel|oaeb|eafg|yaf4/.test(ua) && value.playbackContext?.contentPlaybackContext?.referer) {
                                            value.playbackContext.contentPlaybackContext.referer =
                                                value.playbackContext.contentPlaybackContext.referer.replace(/(?:#reloadxhr)?$/, '#reloadxhr');
                                        }
                                    }
                                }
                            } catch (_) {}
                        }
                        return origStringify.call(this, value, replacer, space);
                    }, 'stringify');
                } catch (_) {}

                // Hook YouTube's snackbar ("Experiencing interruptions?" / "再生が中断されていますか？") and stall byte signal
                function dismissInterruptionToast() {
                    try {
                        const candidates = document.querySelectorAll(
                            'tp-yt-paper-toast, yt-notification-action-renderer, .ytSnackbarContainerOpened, snackbar-view-model, yt-snackbar-view-model, .ytp-ad-message-container'
                        );
                        for (const el of candidates) {
                            const txt = el.textContent || '';
                            const hasHelpLink = !!el.querySelector('a[href*="3037019"]');
                            if (hasHelpLink || /再生が中断|experiencing interruptions/i.test(txt)) {
                                el.style.setProperty('display', 'none', 'important');
                                el.style.setProperty('opacity', '0', 'important');
                                el.style.setProperty('pointer-events', 'none', 'important');
                                const parentToast = el.closest('tp-yt-paper-toast, yt-notification-action-renderer, .ytSnackbarContainerOpened, snackbar-view-model, yt-snackbar-view-model');
                                if (parentToast && parentToast !== el) {
                                    parentToast.style.setProperty('display', 'none', 'important');
                                }
                            }
                        }
                    } catch (_) {}
                }

                try {
                    const origMapHas = Map.prototype.has;
                    const proxiedMapHas = new Proxy(origMapHas, {
                        apply(target, thisArg, args) {
                            if (args?.[0] === 'onSnackbarMessage') {
                                if (!stallTriggered) markStallIfNeeded();
                                queueMicrotask(dismissInterruptionToast);
                                setTimeout(dismissInterruptionToast, 80);
                            }
                            return Reflect.apply(target, thisArg, args);
                        }
                    });
                    maskNative(proxiedMapHas, 'has');
                    Map.prototype.has = proxiedMapHas;
                } catch (_) {}

                try {
                    const origArrPush = Array.prototype.push;
                    const proxiedArrPush = new Proxy(origArrPush, {
                        apply(target, thisArg, args) {
                            const item = args?.[0];
                            if (item && typeof item === 'object' && item.constructor?.name === 'Uint8Array'
                                && item.buffer?.byteLength === item.length
                                && (item.length === 104 || item.length === 105)) {
                                markStallIfNeeded();
                            }
                            return Reflect.apply(target, thisArg, args);
                        }
                    });
                    maskNative(proxiedArrPush, 'push');
                    Array.prototype.push = proxiedArrPush;
                } catch (_) {}

                // 5) Intercept fetch() AND XMLHttpRequest for /player, /get_watch, /next, /playlist, /resolve_url
                // Uses raw text key-renaming ("adPlacements"/"adSlots" -> "no_ads") matching uBO trusted-rpfr,
                // which works cleanly on BOTH JSON (/player) and multipart streams (/get_watch) without JSON.parse overhead.
                const YT_JSON_URL_RE = /\\/youtubei\\/v1\\/(player|get_watch|next|navigation\\/resolve_url)|\\/playlist\\?|\\/watch\\?/;
                try {
                    const origFetch = window.fetch;
                    window.fetch = maskNative(async function fetch(...args) {
                        const reqUrl = typeof args[0] === 'string' ? args[0] : (args[0]?.url || '');
                        const response = await origFetch.apply(this, args);
                        if (YT_JSON_URL_RE.test(reqUrl)) {
                            try {
                                const ct = (response.headers.get('content-type') || '').toLowerCase();
                                if (ct.includes('json') || ct.includes('text') || ct.includes('multipart') || !ct) {
                                    const cloned = response.clone();
                                    const text = await cloned.text();
                                    if (text.includes('"adPlacements"') || text.includes('"adSlots"')) {
                                        const patched = text
                                            .replace(/"adPlacements"/g, '"no_ads"')
                                            .replace(/"adSlots"/g, '"no_ads"');
                                        reportBlocked(1);
                                        const headers = new Headers(response.headers);
                                        headers.delete('content-length');
                                        return new Response(patched, {
                                            status: response.status,
                                            statusText: response.statusText,
                                            headers
                                        });
                                    }
                                }
                            } catch (_) {}
                        }
                        return response;
                    }, 'fetch');
                } catch (_) {}

                try {
                    const origXHROpen = XMLHttpRequest.prototype.open;
                    const origResponseTextGetter = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, 'responseText')?.get;
                    const origResponseGetter = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, 'response')?.get;

                    XMLHttpRequest.prototype.open = maskNative(function open(method, url, ...rest) {
                        this._archYTUrl = typeof url === 'string' ? url : String(url || '');
                        return origXHROpen.call(this, method, url, ...rest);
                    }, 'open');

                    if (origResponseTextGetter) {
                        Object.defineProperty(XMLHttpRequest.prototype, 'responseText', {
                            configurable: true,
                            get() {
                                const text = origResponseTextGetter.call(this);
                                if (this._archYTUrl && YT_JSON_URL_RE.test(this._archYTUrl) && typeof text === 'string'
                                    && (text.includes('"adPlacements"') || text.includes('"adSlots"'))) {
                                    return text.replace(/"adPlacements"/g, '"no_ads"').replace(/"adSlots"/g, '"no_ads"');
                                }
                                return text;
                            }
                        });
                    }
                    if (origResponseGetter) {
                        Object.defineProperty(XMLHttpRequest.prototype, 'response', {
                            configurable: true,
                            get() {
                                const resp = origResponseGetter.call(this);
                                if (this._archYTUrl && YT_JSON_URL_RE.test(this._archYTUrl)) {
                                    if (typeof resp === 'string' && (resp.includes('"adPlacements"') || resp.includes('"adSlots"'))) {
                                        return resp.replace(/"adPlacements"/g, '"no_ads"').replace(/"adSlots"/g, '"no_ads"');
                                    }
                                    if (resp && typeof resp === 'object') {
                                        pruneYouTubeObject(resp);
                                    }
                                }
                                return resp;
                            }
                        });
                    }
                } catch (_) {}

                // Prevent hidden-iframe clean-fetch bypass (uBO trusted-prevent-dom-bypass)
                try {
                    const origAppendChild = Node.prototype.appendChild;
                    Node.prototype.appendChild = maskNative(function appendChild(node) {
                        const result = origAppendChild.call(this, node);
                        if (node && node.tagName === 'IFRAME') {
                            try {
                                const cw = node.contentWindow;
                                if (cw && cw.fetch && cw.fetch !== window.fetch) {
                                    cw.fetch = window.fetch;
                                }
                            } catch (_) {}
                        }
                        return result;
                    }, 'appendChild');
                } catch (_) {}

                // Player DOM fallback: stall recovery + SSAP skip + instant mute/seek/skip during any residual ad
                let savedMuted = null;
                let savedRate = null;
                let handlingAd = false;

                function runStallRecoveryAndSSAP() {
                    if (document.getElementById('masthead')?.getAttribute('logo-type') === 'YOUTUBE_PREMIUM_LOGO') return;
                    const { player, response, stats, progress, isBuffering } = readPlayerSnapshot();
                    if (!player || (!location.href.includes('/watch?') && !location.href.includes('/embed/'))) {
                        recoveryQueue = YT_RECOVERY_MODES.slice();
                        return;
                    }
                    const hasPlayableTime = (progress && progress.duration > 0 && (progress.loaded < progress.duration || progress.duration - progress.current > 1))
                        || response?.videoDetails?.isLive;
                    if (!hasPlayableTime && !isBuffering) return;

                    // Server-Side Ad Placement (SSAP) instant seek
                    if (stats?.debug_info?.startsWith?.('SSAP, AD')) {
                        if (progress && progress.duration > 0) {
                            try { player.seekTo?.(progress.duration); } catch (_) {}
                            reportBlocked(1);
                        }
                        return;
                    }

                    const videoId = response?.videoDetails?.videoId;
                    if (!videoId) return;
                    const params = new URLSearchParams(location.search);
                    const startSec = response?.playerConfig?.playbackStartConfig?.startSeconds || parseInt(params.get('t') || '0', 10) || 0;
                    const errScreen = response?.playabilityStatus?.errorScreen;
                    const errRuns = JSON.stringify(errScreen?.playerErrorMessageRenderer?.subreason?.runs
                        || errScreen?.playerInterstitialRenderer?.content?.interstitialViewModel?.description?.commandRuns || '');

                    if (response?.playabilityStatus?.status === 'UNPLAYABLE'
                        && !errScreen?.playerErrorMessageRenderer?.playerCaptchaViewModel
                        && errRuns.includes('3037019')) {
                        recoveryQueue = recoveryQueue.slice(1);
                        setRecoveryTag(recoveryQueue.length > 0 ? recoveryQueue[0] : '');
                        stallTriggered = false;
                        try { player.loadVideoById?.(videoId, startSec); } catch (_) {}
                        return;
                    }

                    if (recoveryQueue.length === 0) {
                        stallTriggered = false;
                        setRecoveryTag('');
                    } else if (isStalledBuffer(isBuffering, stats, recoveryQueue) && stallTriggered) {
                        setRecoveryTag(recoveryQueue[0]);
                        stallTriggered = false;
                        try { player.loadVideoById?.(videoId, startSec); } catch (_) {}
                    }
                }

                function handleYouTubePlayerAd() {
                    runStallRecoveryAndSSAP();
                    dismissInterruptionToast();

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

                // Inject YouTube-specific CSS immediately (without hiding #player-ads honeypot!)
                function injectYouTubeCSS() {
                    const id = 'arch-yt-adblock-css';
                    if (document.getElementById(id)) return;
                    const style = document.createElement('style');
                    style.id = id;
                    style.textContent = `
                        #masthead-ad, ytd-ad-slot-renderer,
                        ytd-in-feed-ad-layout-renderer, ytd-banner-promo-renderer,
                        ytd-promoted-sparkles-web-renderer, ytd-promoted-video-renderer,
                        ytd-display-ad-renderer, ytd-action-companion-ad-renderer,
                        ytd-companion-slot-renderer, ytd-statement-banner-renderer,
                        ytd-mealbar-promo-renderer, ytd-enforcement-message-view-model,
                        #toast:has(> #text-container > yt-formatted-string#text.yt-notification-action-renderer),
                        tp-yt-paper-toast:has(a[href*="3037019"]),
                        yt-notification-action-renderer:has(a[href*="3037019"]),
                        .ytSnackbarContainerOpened:has(a[href*="3037019"]),
                        .ytSnackbarContainerOpened:has(> .snackbarViewModelSwipeable > .snackbarViewModelEngagementBarWrapper .ytAttributedStringWhiteSpacePreWrap[style]),
                        snackbar-view-model:has(a[href*="3037019"]),
                        yt-snackbar-view-model:has(a[href*="3037019"]),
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

                    function bindObservers() {
                        ytObserver.disconnect();
                        const player = document.querySelector('#movie_player, .html5-video-player');
                        const popupContainer = document.querySelector('ytd-popup-container');
                        if (player) {
                            ytObserver.observe(player, { attributes: true, attributeFilter: ['class'], childList: true });
                            if (popupContainer) {
                                ytObserver.observe(popupContainer, { childList: true, subtree: true });
                            }
                        } else if (document.documentElement) {
                            ytObserver.observe(document.documentElement, { childList: true, subtree: true });
                        }
                    }

                    bindObservers();

                    document.addEventListener('yt-navigate-finish', () => {
                        bindObservers();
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

                // Skip generic cosmetic `sweep()` on YouTube so generic bait elements (.ad-container,
                // .adsbygoogle, .ad-banner) are never given inline `display: none` styles.
                return;
            }
        })();
        """
    }

    /// Runs 100% in `WKContentWorld.defaultClient` (completely invisible to page JS).
    /// Relays YouTube blocked counts from `eventChannel` and applies generic cosmetic filters on non-YouTube pages.
    public static func generalCosmeticClientScriptSource(
        settings: AdBlockSettings,
        compiled: CompiledAdBlockRules,
        eventChannel: String
    ) -> String {
        guard settings.isEnabled else {
            return ""
        }

        let disabledArray = Array(settings.disabledDomains).sorted()
        let disabledJSON = encodeJSON(disabledArray)
        let selectorsJSON = encodeJSON(compiled.cosmeticSelectors)
        let domainSelectorsJSON = encodeJSON(compiled.domainCosmeticSelectors)
        let channelJSON = encodeJSON(eventChannel)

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

            // Relay YouTube ad-block telemetry from .page without exposing window.webkit to .page
            const eventChannel = \(channelJSON);
            document.addEventListener(eventChannel, (e) => {
                try {
                    const parsed = typeof e.detail === 'string' ? JSON.parse(e.detail) : null;
                    if (parsed && typeof parsed.blocked === 'number') {
                        blockedCount = Math.max(blockedCount, parsed.blocked);
                        window.webkit?.messageHandlers?.archAdBlock?.postMessage({ blocked: blockedCount });
                    }
                } catch (_) {}
            });

            const isYouTube = (host === 'youtube.com' || host.endsWith('.youtube.com') || host === 'youtu.be');
            if (isYouTube) return;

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
