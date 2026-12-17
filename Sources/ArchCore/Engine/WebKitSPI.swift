import AppKit
import Foundation
import ObjectiveC.runtime
@preconcurrency import WebKit

// MARK: - Crash-Loop Safe Mode Watchdog

/// Tracks incomplete startups so that if a future macOS update changes a Private SPI ABI
/// and causes a boot crash, Arch automatically engages Safe Mode on the 3rd launch
/// (or immediately whenever the user holds the Option key / passes `--safe-mode`).
@MainActor
public final class SPISafeModeGuard {
    public struct SentinelState: Codable, Sendable {
        public var consecutiveIncompleteLaunches: Int
        public var lastLaunchAt: Date
        public var lastStableAt: Date?

        public init(
            consecutiveIncompleteLaunches: Int = 0,
            lastLaunchAt: Date = Date(),
            lastStableAt: Date? = nil
        ) {
            self.consecutiveIncompleteLaunches = consecutiveIncompleteLaunches
            self.lastLaunchAt = lastLaunchAt
            self.lastStableAt = lastStableAt
        }
    }

    public static let shared = SPISafeModeGuard()

    public private(set) var isSafeModeActive: Bool = false
    public private(set) var safeModeReason: String?
    public private(set) var incompleteLaunchCount: Int = 0

    private var sentinelURL: URL?
    private var stabilityTask: Task<Void, Never>?

    private init() {}

    /// Evaluates Safe Mode state before any Private SPI is invoked.
    /// Automatically disarms the incomplete-launch counter after `stabilityDelaySeconds` of healthy uptime.
    public func beginLaunchSession(
        sentinelURL: URL,
        forceSafeMode: Bool = false,
        stabilityDelaySeconds: Double = 6.0,
        crashThreshold: Int = 2
    ) {
        self.sentinelURL = sentinelURL
        stabilityTask?.cancel()
        stabilityTask = nil

        let previous = loadSentinel(from: sentinelURL) ?? SentinelState()
        let nextIncomplete = previous.consecutiveIncompleteLaunches + 1
        self.incompleteLaunchCount = previous.consecutiveIncompleteLaunches

        if forceSafeMode {
            isSafeModeActive = true
            safeModeReason = "Safe Mode requested manually (Option key or --safe-mode)"
            return
        }

        if previous.consecutiveIncompleteLaunches >= crashThreshold {
            isSafeModeActive = true
            safeModeReason = "Auto-engaged after \(previous.consecutiveIncompleteLaunches) consecutive incomplete launches"
            return
        }

        isSafeModeActive = false
        safeModeReason = nil

        let updated = SentinelState(
            consecutiveIncompleteLaunches: nextIncomplete,
            lastLaunchAt: Date(),
            lastStableAt: previous.lastStableAt
        )
        saveSentinel(updated, to: sentinelURL)

        if stabilityDelaySeconds > 0 {
            stabilityTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(stabilityDelaySeconds))
                guard !Task.isCancelled else { return }
                self?.markLaunchStable()
            }
        }
    }

    /// Marks the current launch healthy and clears the crash counter.
    public func markLaunchStable() {
        stabilityTask?.cancel()
        stabilityTask = nil
        incompleteLaunchCount = 0
        guard let sentinelURL else { return }
        let clean = SentinelState(
            consecutiveIncompleteLaunches: 0,
            lastLaunchAt: Date(),
            lastStableAt: Date()
        )
        saveSentinel(clean, to: sentinelURL)
    }

    /// Manually resets Safe Mode so Private SPIs can be re-enabled from Settings.
    public func resetSafeMode() {
        isSafeModeActive = false
        safeModeReason = nil
        markLaunchStable()
    }

    private func loadSentinel(from url: URL) -> SentinelState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SentinelState.self, from: data)
    }

    private func saveSentinel(_ state: SentinelState, to url: URL) {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Diagnostics & Probe Models

public struct SPIProbeEntry: Identifiable, Sendable {
    public let id: String
    public let targetClass: String
    public let symbol: String
    public let category: String
    public let isAvailable: Bool
    public let typeEncoding: String
    public let note: String

    public init(
        targetClass: String,
        symbol: String,
        category: String,
        isAvailable: Bool,
        typeEncoding: String,
        note: String
    ) {
        self.id = "\(targetClass).\(symbol)"
        self.targetClass = targetClass
        self.symbol = symbol
        self.category = category
        self.isAvailable = isAvailable
        self.typeEncoding = typeEncoding
        self.note = note
    }
}

public struct WebKitTabDiagnostics: Equatable, Sendable {
    public let webProcessPID: Int32
    public let gpuProcessPID: Int32
    public let isSuspended: Bool
    public let isPlayingAudio: Bool
    public let hasSleepDisabler: Bool
    public let webProcessState: Int
    public let layerUpdateCount: UInt

    public var processStateLabel: String {
        switch webProcessState {
        case 0: return "Suspended"
        case 1: return "Background"
        case 2: return "Foreground"
        default: return "State(\(webProcessState))"
        }
    }
}

// MARK: - Strictly Isolated WebKit Private SPI Bridge

/// The ONLY file in ArchCore that touches WebKit Private SPIs (`_WKFeature`, `WKPreferences` / `WKWebView` private selectors).
/// Every dispatch verifies:
///   1. `!SPISafeModeGuard.shared.isSafeModeActive`
///   2. Feature flag enabled in `ExperimentalEngineSettings`
///   3. Runtime `responds(to:)` AND exact ObjC `method_getTypeEncoding` prefix check before typed `@convention(c)` call.
@MainActor
public enum WebKitSPI {
    private static var cachedFeaturesByKey: [String: NSObject]?
    /// Authoritative weak tracker for WKWebViews suspended via `_suspendPage:`.
    /// macOS 15 WebKit's `_isSuspended` getter can return `false` even while `_suspendPage:`
    /// leaves the WebView in a suspended state where `reload()`/`goBack()`/`goForward()` throw
    /// `NSInternalInconsistencyException: 'The WKWebView is suspended'`.
    private static let trackedSuspendedWebViews = NSHashTable<WKWebView>.weakObjects()

    public static var isSafeModeActive: Bool {
        SPISafeModeGuard.shared.isSafeModeActive
    }

    public static var safeModeReason: String? {
        SPISafeModeGuard.shared.safeModeReason
    }

    public static func beginLaunchGuard(nearStateFile stateFileURL: URL) {
        let sentinelURL = stateFileURL
            .deletingLastPathComponent()
            .appendingPathComponent("spi_boot_sentinel.json")
        let cliSafe = CommandLine.arguments.contains("--safe-mode")
        let optionHeld = NSEvent.modifierFlags.contains(.option)
        SPISafeModeGuard.shared.beginLaunchSession(
            sentinelURL: sentinelURL,
            forceSafeMode: cliSafe || optionHeld
        )
    }

    public static func markLaunchStable() {
        SPISafeModeGuard.shared.markLaunchStable()
    }

    public static func resetSafeMode() {
        SPISafeModeGuard.shared.resetSafeMode()
    }

    // MARK: - Apply Configuration & Live Preferences

    public static func applyConfiguration(
        _ config: WKWebViewConfiguration,
        settings: ExperimentalEngineSettings
    ) {
        // Public macOS 14+/15 API (safe even in Safe Mode)
        applyInactiveSchedulingPolicy(settings.inactiveSchedulingPolicy, to: config.preferences)

        guard settings.masterSPIEnabled, !isSafeModeActive else { return }

        setBool(settings.enableInvisibleAutoplayBlock, on: config, selectorName: "_setInvisibleAutoplayNotPermitted:")
        applyPreferences(config.preferences, settings: settings)
    }

    public static func applyLivePreferences(
        to webView: WKWebView,
        settings: ExperimentalEngineSettings
    ) {
        applyInactiveSchedulingPolicy(settings.inactiveSchedulingPolicy, to: webView.configuration.preferences)

        guard settings.masterSPIEnabled, !isSafeModeActive else {
            // Ensure debug HUDs turn cleanly off when SPIs are disabled
            setBool(false, on: webView.configuration.preferences, selectorName: "_setResourceUsageOverlayVisible:")
            setBool(false, on: webView.configuration.preferences, selectorName: "_setCompositingBordersVisible:")
            setBool(false, on: webView.configuration.preferences, selectorName: "_setCompositingRepaintCountersVisible:")
            // Never leave a page stranded in suspended state if SPIs were turned off
            if isPageSuspended(webView) {
                callResumePage(on: webView)
            }
            return
        }

        if !settings.enableDeepPageSuspend, isPageSuspended(webView) {
            callResumePage(on: webView)
        }

        setBool(settings.enableInvisibleAutoplayBlock, on: webView.configuration, selectorName: "_setInvisibleAutoplayNotPermitted:")
        applyPreferences(webView.configuration.preferences, settings: settings)
    }

    private static func applyPreferences(_ prefs: WKPreferences, settings: ExperimentalEngineSettings) {
        setBool(settings.enableEscalatingTimerThrottling, on: prefs, selectorName: "_setHiddenPageDOMTimerThrottlingAutoIncreases:")
        setBool(settings.enableInvisibleAutoplayBlock, on: prefs, selectorName: "_setInvisibleMediaAutoplayNotPermitted:")
        setBool(!settings.disableAggressiveTileRetention, on: prefs, selectorName: "_setAggressiveTileRetentionEnabled:")

        // Live WebKit debug HUDs
        setBool(settings.showResourceUsageOverlay, on: prefs, selectorName: "_setResourceUsageOverlayVisible:")
        setBool(settings.showCompositingBorders, on: prefs, selectorName: "_setCompositingBordersVisible:")
        setBool(settings.showCompositingBorders, on: prefs, selectorName: "_setCompositingRepaintCountersVisible:")

        // _WKFeature toggles
        setFeatureEnabled(settings.enableNearSuspendedAssertions, key: "ShouldTakeNearSuspendedAssertions", on: prefs)
        setFeatureEnabled(settings.enableLowPowerWebGL, key: "ForceWebGLUsesLowPower", on: prefs)
        setFeatureEnabled(settings.prefer60FPS, key: "PreferPageRenderingUpdatesNear60FPSEnabled", on: prefs)
    }

    private static func applyInactiveSchedulingPolicy(_ option: InactiveSchedulingPolicyOption, to prefs: WKPreferences) {
        switch option {
        case .none:
            prefs.inactiveSchedulingPolicy = .none
        case .throttle:
            prefs.inactiveSchedulingPolicy = .throttle
        case .suspend:
            prefs.inactiveSchedulingPolicy = .suspend
        }
    }

    // MARK: - Background Tab Lifecycle (Animation Freeze & Optional Deep Page Suspend)

    public static func setBackgroundState(
        isBackground: Bool,
        for webView: WKWebView,
        settings: ExperimentalEngineSettings
    ) {
        // Always resume a previously suspended page when bringing it back to the foreground,
        // even if Deep Page Suspend or Master SPI was toggled off in the meantime.
        if !isBackground, isPageSuspended(webView) {
            callResumePage(on: webView)
        }

        guard settings.masterSPIEnabled, !isSafeModeActive else { return }

        if settings.enableBackgroundAnimationFreeze {
            if isBackground {
                callVoidCompletionSPI(on: webView, selectorName: "_pauseAllAnimationsWithCompletionHandler:")
            } else {
                callVoidCompletionSPI(on: webView, selectorName: "_playAllAnimationsWithCompletionHandler:")
            }
        }

        if settings.enableDeepPageSuspend {
            if isBackground {
                // Skip suspending if actively playing audio (keeps BGM/YouTube alive)
                if !getBool(on: webView, selectorName: "_isPlayingAudio", defaultValue: false),
                   !trackedSuspendedWebViews.contains(webView) {
                    callSuspendPage(on: webView)
                }
            } else if isPageSuspended(webView) {
                callResumePage(on: webView)
            }
        }
    }

    public static func isPageSuspended(_ webView: WKWebView) -> Bool {
        trackedSuspendedWebViews.contains(webView)
            || getBool(on: webView, selectorName: "_isSuspended", defaultValue: false)
    }

    /// Ensures a WKWebView is not in WebKit's suspended state before invoking navigation
    /// methods (`reload()`, `goBack()`, `goForward()`, `load(_:)`) which throw
    /// `NSInternalInconsistencyException: 'The WKWebView is suspended'` if called while suspended.
    public static func ensureResumed(
        _ webView: WKWebView,
        then action: @escaping @MainActor () -> Void
    ) {
        guard isPageSuspended(webView) else {
            action()
            return
        }
        Task { @MainActor in
            _ = await resumePage(webView)
            action()
        }
    }

    public static func suspendPage(_ webView: WKWebView) async -> Bool {
        guard !isSafeModeActive else { return false }
        trackedSuspendedWebViews.add(webView)
        let ok = await callBoolCompletionSPIAsync(on: webView, selectorName: "_suspendPage:")
        if !ok {
            trackedSuspendedWebViews.remove(webView)
        }
        return ok
    }

    public static func resumePage(_ webView: WKWebView) async -> Bool {
        let ok = await callBoolCompletionSPIAsync(on: webView, selectorName: "_resumePage:")
        trackedSuspendedWebViews.remove(webView)
        return ok
    }

    private static func callSuspendPage(on webView: WKWebView) {
        trackedSuspendedWebViews.add(webView)
        Task { @MainActor [weak webView] in
            guard let webView else { return }
            let ok = await callBoolCompletionSPIAsync(on: webView, selectorName: "_suspendPage:")
            if !ok {
                trackedSuspendedWebViews.remove(webView)
            }
        }
    }

    private static func callResumePage(on webView: WKWebView) {
        Task { @MainActor [weak webView] in
            guard let webView else { return }
            _ = await callBoolCompletionSPIAsync(on: webView, selectorName: "_resumePage:")
            trackedSuspendedWebViews.remove(webView)
        }
    }

    // MARK: - Live Process & Tab Diagnostics

    public static func inspectTab(_ webView: WKWebView) -> WebKitTabDiagnostics {
        WebKitTabDiagnostics(
            webProcessPID: getInt32(on: webView, selectorName: "_webProcessIdentifier", defaultValue: 0),
            gpuProcessPID: getInt32(on: webView, selectorName: "_gpuProcessIdentifier", defaultValue: 0),
            isSuspended: isPageSuspended(webView),
            isPlayingAudio: getBool(on: webView, selectorName: "_isPlayingAudio", defaultValue: false),
            hasSleepDisabler: getBool(on: webView, selectorName: "_hasSleepDisabler", defaultValue: false),
            webProcessState: getInt(on: webView, selectorName: "_webProcessState", defaultValue: -1),
            layerUpdateCount: getUInt(on: webView, selectorName: "_countOfUpdatesWithLayerChanges", defaultValue: 0)
        )
    }

    // MARK: - Runtime SPI Capability Probe

    public static func probeAllCapabilities() -> [SPIProbeEntry] {
        var entries: [SPIProbeEntry] = []

        func probeMethod(_ cls: AnyClass, _ name: String, category: String, note: String) {
            let sel = NSSelectorFromString(name)
            let method = class_getInstanceMethod(cls, sel)
            let enc = method.flatMap { method_getTypeEncoding($0) }.map { String(cString: $0) } ?? "missing"
            entries.append(SPIProbeEntry(
                targetClass: NSStringFromClass(cls),
                symbol: name,
                category: category,
                isAvailable: method != nil,
                typeEncoding: enc,
                note: note
            ))
        }

        func probeFeature(_ key: String, category: String, note: String) {
            let feature = featureObject(forKey: key)
            let defVal = feature?.value(forKey: "defaultValue")
            let enc = feature != nil ? "_WKFeature(default=\(defVal ?? "?"))" : "missing"
            entries.append(SPIProbeEntry(
                targetClass: "_WKFeature",
                symbol: key,
                category: category,
                isAvailable: feature != nil,
                typeEncoding: enc,
                note: note
            ))
        }

        // Power & Throttling SPIs
        probeMethod(WKPreferences.self, "_setHiddenPageDOMTimerThrottlingAutoIncreases:", category: "Power", note: "Escalating hidden DOM timer throttle")
        probeMethod(WKPreferences.self, "setInactiveSchedulingPolicy:", category: "Power", note: "Public macOS 14+ inactive tab policy")
        probeMethod(WKPreferences.self, "_setInvisibleMediaAutoplayNotPermitted:", category: "Power", note: "Block hidden tab media autoplay")
        probeMethod(WKWebViewConfiguration.self, "_setInvisibleAutoplayNotPermitted:", category: "Power", note: "Config-level hidden autoplay block")
        probeMethod(WKPreferences.self, "_setAggressiveTileRetentionEnabled:", category: "Memory", note: "Control offscreen CA tile VRAM retention")
        probeMethod(WKWebView.self, "_pauseAllAnimationsWithCompletionHandler:", category: "Power", note: "Freeze CSS/Web animations in background")
        probeMethod(WKWebView.self, "_playAllAnimationsWithCompletionHandler:", category: "Power", note: "Resume CSS/Web animations in foreground")
        probeMethod(WKWebView.self, "_suspendPage:", category: "Deep Freeze", note: "BFCache-style WebPage suspend")
        probeMethod(WKWebView.self, "_resumePage:", category: "Deep Freeze", note: "Instant WebPage resume")

        // _WKFeature flags
        probeFeature("ShouldTakeNearSuspendedAssertions", category: "Power", note: "RunningBoard NearSuspended assertion")
        probeFeature("ForceWebGLUsesLowPower", category: "GPU", note: "Force low-power GPU for WebGL")
        probeFeature("PreferPageRenderingUpdatesNear60FPSEnabled", category: "Display", note: "60fps cap vs ProMotion 120Hz")

        // Debug HUDs & Telemetry
        probeMethod(WKPreferences.self, "_setResourceUsageOverlayVisible:", category: "HUD", note: "WebKit live CPU/RAM/FPS overlay")
        probeMethod(WKPreferences.self, "_setCompositingBordersVisible:", category: "HUD", note: "CoreAnimation compositing borders")
        probeMethod(WKPreferences.self, "_setCompositingRepaintCountersVisible:", category: "HUD", note: "Live tile repaint counters")
        probeMethod(WKWebView.self, "_webProcessIdentifier", category: "Diag", note: "WebContent process PID")
        probeMethod(WKWebView.self, "_gpuProcessIdentifier", category: "Diag", note: "GPU process PID")
        probeMethod(WKWebView.self, "_isSuspended", category: "Diag", note: "WebPage suspend state")
        probeMethod(WKWebView.self, "_hasSleepDisabler", category: "Diag", note: "Active idle-sleep blocker check")
        probeMethod(WKWebView.self, "_countOfUpdatesWithLayerChanges", category: "Diag", note: "Layer tree commit counter")

        return entries
    }

    // MARK: - Safe ABI-Checked ObjC Dispatch Helpers

    private static func featureObject(forKey key: String) -> NSObject? {
        if cachedFeaturesByKey == nil {
            var map: [String: NSObject] = [:]
            let cls: AnyObject = WKPreferences.self
            let sel = NSSelectorFromString("_features")
            if cls.responds(to: sel),
               let list = cls.perform(sel)?.takeUnretainedValue() as? [NSObject] {
                for item in list {
                    if let k = item.value(forKey: "key") as? String {
                        map[k] = item
                    }
                }
            }
            cachedFeaturesByKey = map
        }
        return cachedFeaturesByKey?[key]
    }

    private static func setFeatureEnabled(_ enabled: Bool, key: String, on prefs: WKPreferences) {
        guard let feature = featureObject(forKey: key) else { return }
        let sel = NSSelectorFromString("_setEnabled:forFeature:")
        guard prefs.responds(to: sel),
              let method = class_getInstanceMethod(type(of: prefs), sel),
              let encPtr = method_getTypeEncoding(method) else { return }
        let enc = String(cString: encPtr)
        // Expected: v28@0:8B16@20 (void return, BOOL + id arguments)
        guard enc.hasPrefix("v"), enc.contains("B"), enc.contains("@") else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, Bool, AnyObject) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        imp(prefs, sel, enabled, feature)
    }

    private static func setBool(_ value: Bool, on target: NSObject, selectorName: String) {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return }
        let enc = String(cString: encPtr)
        // Expected: v20@0:8B16 or v20@0:8c16
        guard enc.hasPrefix("v"), (enc.contains("B") || enc.contains("c")) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        imp(target, sel, value)
    }

    private static func getBool(on target: NSObject, selectorName: String, defaultValue: Bool) -> Bool {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return defaultValue }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("B") || enc.hasPrefix("c") else { return defaultValue }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Bool
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        return imp(target, sel)
    }

    private static func getInt32(on target: NSObject, selectorName: String, defaultValue: Int32) -> Int32 {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return defaultValue }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("i") else { return defaultValue }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Int32
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        return imp(target, sel)
    }

    private static func getInt(on target: NSObject, selectorName: String, defaultValue: Int) -> Int {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return defaultValue }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("q") else { return defaultValue }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Int
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        return imp(target, sel)
    }

    private static func getUInt(on target: NSObject, selectorName: String, defaultValue: UInt) -> UInt {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return defaultValue }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("Q") else { return defaultValue }
        typealias Fn = @convention(c) (AnyObject, Selector) -> UInt
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        return imp(target, sel)
    }

    private static func callVoidCompletionSPI(on target: NSObject, selectorName: String) {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("v"), enc.contains("@?") else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        let block: @convention(block) () -> Void = {}
        imp(target, sel, unsafeBitCast(block, to: AnyObject.self))
    }

    private static func callBoolCompletionSPI(on target: NSObject, selectorName: String) {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("v"), enc.contains("@?") else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        let block: @convention(block) (Bool) -> Void = { _ in }
        imp(target, sel, unsafeBitCast(block, to: AnyObject.self))
    }

    private static func callBoolCompletionSPIAsync(on target: NSObject, selectorName: String) async -> Bool {
        let sel = NSSelectorFromString(selectorName)
        guard target.responds(to: sel),
              let method = class_getInstanceMethod(type(of: target), sel),
              let encPtr = method_getTypeEncoding(method) else { return false }
        let enc = String(cString: encPtr)
        guard enc.hasPrefix("v"), enc.contains("@?") else { return false }
        typealias Fn = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        return await withCheckedContinuation { continuation in
            let block: @convention(block) (Bool) -> Void = { ok in
                continuation.resume(returning: ok)
            }
            imp(target, sel, unsafeBitCast(block, to: AnyObject.self))
        }
    }
}
