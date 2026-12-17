import AppKit
import Foundation
import Observation
import SwiftUI
@preconcurrency import Translation
@preconcurrency import WebKit

public struct PersistedBrowserState: Codable, Sendable {
    public var spaces: [Space]
    public var activeSpaceID: UUID?
    public var isSidebarVisible: Bool
    public var sidebarWidth: Double
    public var adBlockSettings: AdBlockSettings
    public var darkModeSettings: DarkModeSettings
    public var appearanceSettings: AppearanceSettings
    public var translationSettings: TranslationSettings
    public var powerSettings: PowerSettings
    public var experimentalSettings: ExperimentalEngineSettings
    public var bitwardenSettings: BitwardenSettings
    public var siteZoomLevels: [String: Double]

    public init(
        spaces: [Space],
        activeSpaceID: UUID?,
        isSidebarVisible: Bool,
        sidebarWidth: Double = 224,
        adBlockSettings: AdBlockSettings,
        darkModeSettings: DarkModeSettings,
        appearanceSettings: AppearanceSettings = AppearanceSettings(),
        translationSettings: TranslationSettings = TranslationSettings(),
        powerSettings: PowerSettings = PowerSettings(),
        experimentalSettings: ExperimentalEngineSettings = ExperimentalEngineSettings(),
        bitwardenSettings: BitwardenSettings = BitwardenSettings(),
        siteZoomLevels: [String: Double] = [:]
    ) {
        self.spaces = spaces
        self.activeSpaceID = activeSpaceID
        self.isSidebarVisible = isSidebarVisible
        self.sidebarWidth = sidebarWidth
        self.adBlockSettings = adBlockSettings
        self.darkModeSettings = darkModeSettings
        self.appearanceSettings = appearanceSettings
        self.translationSettings = translationSettings
        self.powerSettings = powerSettings
        self.experimentalSettings = experimentalSettings
        self.bitwardenSettings = bitwardenSettings
        self.siteZoomLevels = siteZoomLevels
    }

    private enum CodingKeys: String, CodingKey {
        case spaces, activeSpaceID, isSidebarVisible, sidebarWidth, adBlockSettings, darkModeSettings, appearanceSettings, translationSettings, powerSettings, experimentalSettings, bitwardenSettings, siteZoomLevels
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        spaces = try c.decode([Space].self, forKey: .spaces)
        activeSpaceID = try c.decodeIfPresent(UUID.self, forKey: .activeSpaceID)
        isSidebarVisible = try c.decodeIfPresent(Bool.self, forKey: .isSidebarVisible) ?? true
        sidebarWidth = try c.decodeIfPresent(Double.self, forKey: .sidebarWidth) ?? 224
        adBlockSettings = try c.decodeIfPresent(AdBlockSettings.self, forKey: .adBlockSettings) ?? AdBlockSettings()
        darkModeSettings = try c.decodeIfPresent(DarkModeSettings.self, forKey: .darkModeSettings) ?? DarkModeSettings()
        let decodedAppearance = try c.decodeIfPresent(AppearanceSettings.self, forKey: .appearanceSettings) ?? AppearanceSettings()
        appearanceSettings = decodedAppearance
        translationSettings = try c.decodeIfPresent(TranslationSettings.self, forKey: .translationSettings)
            ?? TranslationSettings(targetLanguage: decodedAppearance.translationTargetLanguage)
        powerSettings = try c.decodeIfPresent(PowerSettings.self, forKey: .powerSettings) ?? PowerSettings()
        experimentalSettings = try c.decodeIfPresent(ExperimentalEngineSettings.self, forKey: .experimentalSettings) ?? ExperimentalEngineSettings()
        bitwardenSettings = try c.decodeIfPresent(BitwardenSettings.self, forKey: .bitwardenSettings) ?? BitwardenSettings()
        siteZoomLevels = try c.decodeIfPresent([String: Double].self, forKey: .siteZoomLevels) ?? [:]
    }
}

public enum CommandBarMode: Equatable, Sendable {
    case newTab
    case editCurrentURL
    case newTabInFolder(UUID)
}

public enum LibrarySection: String, CaseIterable, Identifiable, Sendable {
    case spaces = "スペース"
    case history = "履歴"
    public var id: String { rawValue }
}

public enum SiteControlTab: String, CaseIterable, Identifiable, Sendable {
    case overview = "Site"
    case passwords = "Passwords"
    case adBlock = "AdBlock"
    case darkMode = "Dark"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .overview: return "globe"
        case .passwords: return "key.fill"
        case .adBlock: return "shield.lefthalf.filled"
        case .darkMode: return "moon.fill"
        }
    }
}

public enum PendingWebAuthnPrompt: Identifiable, Sendable {
    case get(WebAuthnGetRequest)
    case create(WebAuthnCreateRequest)

    public var id: String {
        switch self {
        case .get(let req): return req.id
        case .create(let req): return req.id
        }
    }

    public var tabID: UUID {
        switch self {
        case .get(let req): return req.tabID
        case .create(let req): return req.tabID
        }
    }

    public var rpId: String {
        switch self {
        case .get(let req): return req.rpId
        case .create(let req): return req.rpId
        }
    }
}

public struct PendingSavePasswordPrompt: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let urlString: String
    public let host: String
    public let title: String
    public let username: String
    public let password: String
}

@MainActor
@Observable
public final class BrowserStore {
    public var spaces: [Space]
    public var activeSpaceID: UUID
    public var isSidebarVisible: Bool = true
    public var sidebarWidth: CGFloat = 224

    public var isCommandBarPresented: Bool = false
    public var commandBarMode: CommandBarMode = .newTab
    public var isSpaceEditorPresented: Bool = false
    public var editingSpaceID: UUID?

    public var isFolderEditorPresented: Bool = false
    public var editingFolderID: UUID?
    public var newFolderParentID: UUID?
    /// When set, the corresponding folder row renders an inline auto-focused text field (Arc-style).
    public var inlineRenamingFolderID: UUID?

    public var isHistoryDrawerPresented: Bool = false
    public var activeLibrarySection: LibrarySection = .spaces
    public var isSiteControlPresented: Bool = false
    public var siteControlActiveTab: SiteControlTab = .overview
    public var history: [HistoryEntry] = []

    public var adBlockSettings: AdBlockSettings
    public var darkModeSettings: DarkModeSettings
    public var appearanceSettings: AppearanceSettings
    public var translationSettings: TranslationSettings
    public var powerSettings: PowerSettings
    public var experimentalSettings: ExperimentalEngineSettings
    public var bitwardenSettings: BitwardenSettings
    public var spiSafeModeRevision: Int = 0
    public var siteZoomLevels: [String: Double]
    public var compiledRuleCount: Int = 0
    public var isSystemDarkMode: Bool = BrowserStore.detectSystemDarkMode()

    // Bitwarden Vault runtime state (never persisted in state.json)
    public var bitwardenStatus: BitwardenCLIStatus?
    public var bitwardenItems: [BitwardenVaultItem] = []
    public var isBitwardenUnlocked: Bool = false
    public var isBitwardenBusy: Bool = false
    public var bitwardenErrorMessage: String?
    public var hasStoredBitwardenKeychainSession: Bool = BitwardenKeychain.hasSavedUnlockCredentials
    public var pendingWebAuthnPrompt: PendingWebAuthnPrompt?
    public var pendingSavePasswordPrompt: PendingSavePasswordPrompt?

    @ObservationIgnored
    private var bitwardenSessionToken: String?
    public var toastMessage: String?
    public var dismissedDRMDomains: Set<String> = []

    /// Tracks which tab IDs currently have live WKWebViews in memory (for Arc-style pinned tab sleep indicator).
    public var loadedTabIDs: Set<UUID> = []

    /// On-device Apple Translation framework state
    public var translationConfiguration: TranslationSession.Configuration?
    public var tabTranslationStates: [UUID: PageTranslationStatus] = [:]
    public var tabDetectedLanguages: [UUID: String] = [:]
    public var isTranslationPopoverPresented: Bool = false
    public var dismissedPromptDomains: Set<String> = []

    private struct PendingTranslationJob {
        let tabID: UUID
        let segments: [ExtractedTextSegment]
        let sourceCode: String
        let targetCode: String
    }

    @ObservationIgnored
    private var pendingTranslationJob: PendingTranslationJob?

    @ObservationIgnored
    private var managedTabs: [UUID: ManagedWebTab] = [:]
    @ObservationIgnored
    private var compiledContentRuleList: WKContentRuleList?
    @ObservationIgnored
    private var compiledAdBlockRules: CompiledAdBlockRules
    @ObservationIgnored
    private let stateFileURL: URL
    @ObservationIgnored
    private let historyFileURL: URL
    @ObservationIgnored
    private var saveWorkItem: DispatchWorkItem?
    @ObservationIgnored
    private var historySaveWorkItem: DispatchWorkItem?
    @ObservationIgnored
    private var toastWorkItem: DispatchWorkItem?
    @ObservationIgnored
    private var appearanceObserver: NSObjectProtocol?

    public init(stateFileURL: URL? = nil, enableWebKitCompilation: Bool = true) {
        let resolvedURL = stateFileURL ?? Self.defaultStateFileURL()
        self.stateFileURL = resolvedURL
        self.historyFileURL = resolvedURL.deletingLastPathComponent().appendingPathComponent("history.json")
        self.history = Self.loadHistory(from: self.historyFileURL)

        if enableWebKitCompilation {
            // Engage crash-loop safe-mode check before any WKWebView or Private SPI runs
            WebKitSPI.beginLaunchGuard(nearStateFile: resolvedURL)
        }

        let initialAdBlock: AdBlockSettings
        if let loaded = Self.loadState(from: resolvedURL), !loaded.spaces.isEmpty {
            self.spaces = loaded.spaces
            self.activeSpaceID = loaded.activeSpaceID ?? loaded.spaces[0].id
            self.isSidebarVisible = loaded.isSidebarVisible
            self.sidebarWidth = CGFloat(min(380, max(180, loaded.sidebarWidth)))
            initialAdBlock = loaded.adBlockSettings
            self.adBlockSettings = initialAdBlock
            self.darkModeSettings = loaded.darkModeSettings
            self.appearanceSettings = loaded.appearanceSettings
            self.translationSettings = loaded.translationSettings
            self.powerSettings = loaded.powerSettings
            self.experimentalSettings = loaded.experimentalSettings
            self.bitwardenSettings = loaded.bitwardenSettings
            self.siteZoomLevels = loaded.siteZoomLevels
        } else {
            let defaults = Self.makeDefaultSpaces()
            self.spaces = defaults
            self.activeSpaceID = defaults[0].id
            self.isSidebarVisible = true
            self.sidebarWidth = 224
            initialAdBlock = AdBlockSettings()
            self.adBlockSettings = initialAdBlock
            self.darkModeSettings = DarkModeSettings()
            self.appearanceSettings = AppearanceSettings()
            self.translationSettings = TranslationSettings()
            self.powerSettings = PowerSettings()
            self.experimentalSettings = ExperimentalEngineSettings()
            self.bitwardenSettings = BitwardenSettings()
            self.siteZoomLevels = [:]
        }

        let initialCompiled = AdBlockEngine.buildRules(from: initialAdBlock)
        self.compiledAdBlockRules = initialCompiled
        self.compiledRuleCount = initialCompiled.ruleCount

        if enableWebKitCompilation {
            Task { @MainActor [weak self] in
                await self?.recompileAdBlocker(reloadActive: false)
                await self?.refreshBitwardenStatus()
            }
            startIdleSleepMonitor()
            startSystemAppearanceObserver()
        }
    }

    private static func detectSystemDarkMode() -> Bool {
        if let app = NSApp {
            return app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    private func startSystemAppearanceObserver() {
        refreshSystemDarkMode()
        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                // Allow NSApp.effectiveAppearance a brief tick to settle after theme change
                try? await Task.sleep(for: .milliseconds(80))
                self?.refreshSystemDarkMode()
            }
        }
    }

    public func refreshSystemDarkMode() {
        let nowDark = Self.detectSystemDarkMode()
        if isSystemDarkMode != nowDark {
            isSystemDarkMode = nowDark
        }
    }

    /// Called when macOS switches focus away from Arch (e.g. another app or Stage Manager).
    /// Cleanly dismisses transient SwiftUI popovers so macOS never leaves an orphaned
    /// NSPopover window intercepting mouse clicks upon returning to Arch.
    public func handleAppWillResignActive() {
        if isSiteControlPresented {
            isSiteControlPresented = false
        }
        if isTranslationPopoverPresented {
            isTranslationPopoverPresented = false
        }
    }

    /// Called when Arch returns to the foreground. Ensures the main window accepts mouse events,
    /// refreshes macOS Light/Dark state, and resumes any deeply suspended active tab.
    public func handleAppDidBecomeActive() {
        refreshSystemDarkMode()
        resumeActiveTabIfNeeded()
        for window in NSApp.windows where window.isVisible && !(window is NSPanel) {
            if window.ignoresMouseEvents {
                window.ignoresMouseEvents = false
            }
        }
    }

    // MARK: - Computed Properties

    public var activeSpaces: [Space] {
        spaces.filter { !$0.isArchived }
    }

    public var archivedSpaces: [Space] {
        spaces.filter { $0.isArchived }
    }

    public var activeSpaceIndex: Int {
        if let idx = spaces.firstIndex(where: { $0.id == activeSpaceID && !$0.isArchived }) {
            return idx
        }
        return spaces.firstIndex(where: { !$0.isArchived }) ?? 0
    }

    public var activeSpace: Space {
        get { spaces[activeSpaceIndex] }
        set { spaces[activeSpaceIndex] = newValue }
    }

    public var activeTab: BrowserTab? {
        guard let activeTabID = activeSpace.activeTabID else {
            return activeSpace.tabs.first
        }
        return activeSpace.tabs.first(where: { $0.id == activeTabID }) ?? activeSpace.tabs.first
    }

    public var activeManagedTab: ManagedWebTab? {
        guard let tab = activeTab else { return nil }
        return ensureManagedTab(for: tab, in: activeSpace)
    }

    public var activeURL: URL? {
        if let managed = activeTab.flatMap({ managedTabs[$0.id] }), let url = managed.runtime.url {
            return url
        }
        return activeTab?.url
    }

    public var activeHost: String? {
        URLResolver.host(for: activeURL)
    }

    public var activeURLString: String {
        activeURL?.absoluteString ?? activeTab?.urlString ?? ""
    }

    public var activeDRMService: DRMServiceMatch? {
        guard let match = MediaCompatibility.detectDRMService(for: activeURL) else { return nil }
        if dismissedDRMDomains.contains(match.domain) {
            return nil
        }
        return match
    }

    public func runtimeState(for tabID: UUID) -> TabRuntimeState? {
        managedTabs[tabID]?.runtime
    }

    public func isTabLoaded(_ tabID: UUID) -> Bool {
        loadedTabIDs.contains(tabID)
    }

    // MARK: - WebView Lifecycle

    @discardableResult
    public func ensureManagedTab(for tab: BrowserTab, in space: Space) -> ManagedWebTab {
        if let existing = managedTabs[tab.id] {
            return existing
        }

        let managed = ManagedWebTab(
            tab: tab,
            space: space,
            contentRuleList: compiledContentRuleList,
            adBlockSettings: adBlockSettings,
            compiledAdBlock: compiledAdBlockRules,
            darkModeSettings: darkModeSettings,
            useOverlayScrollbars: appearanceSettings.useOverlayScrollbars,
            experimentalSettings: experimentalSettings,
            bitwardenSettings: bitwardenSettings
        )

        managed.onMetadataChanged = { [weak self] tabID, title, urlString in
            self?.updateTabMetadata(tabID: tabID, title: title, urlString: urlString)
        }
        managed.onOpenNewTab = { [weak self] url, spaceID in
            self?.openTab(url: url, inSpaceID: spaceID, activate: true)
        }
        managed.onDidFinishLoad = { [weak self] tabID, url in
            self?.handleTabDidFinishLoad(tabID: tabID, url: url)
        }
        managed.onWebAuthnCreate = { [weak self] req in
            self?.handleWebAuthnCreate(req)
        }
        managed.onWebAuthnGet = { [weak self] req in
            self?.handleWebAuthnGet(req)
        }
        managed.onCredentialsSubmitted = { [weak self] url, host, title, username, password in
            self?.handleCredentialsSubmitted(url: url, host: host, title: title, username: username, password: password)
        }

        managedTabs[tab.id] = managed
        loadedTabIDs.insert(tab.id)
        managed.webView.pageZoom = effectivePageZoom(forHost: URLResolver.host(for: tab.url))
        return managed
    }

    private func unloadWebView(for tabID: UUID) {
        if let managed = managedTabs.removeValue(forKey: tabID) {
            managed.teardown()
        }
        loadedTabIDs.remove(tabID)
    }

    private func updateTabMetadata(tabID: UUID, title: String?, urlString: String?) {
        var didChange = false
        var updatedTitle: String?
        var updatedURL: String?
        var tabSpaceID: UUID?

        for sIdx in spaces.indices {
            if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
                tabSpaceID = spaces[sIdx].id
                if let title, !title.isEmpty, spaces[sIdx].tabs[tIdx].title != title {
                    spaces[sIdx].tabs[tIdx].title = title
                    didChange = true
                }
                if let urlString, !urlString.isEmpty, spaces[sIdx].tabs[tIdx].urlString != urlString {
                    spaces[sIdx].tabs[tIdx].urlString = urlString
                    didChange = true
                }
                updatedTitle = spaces[sIdx].tabs[tIdx].title
                updatedURL = spaces[sIdx].tabs[tIdx].urlString
                break
            }
        }
        if didChange {
            scheduleSave()
        }
        if let urlString, !urlString.isEmpty {
            // Clear stale translation state when tab navigates to another URL
            if case .translated = tabTranslationStates[tabID] {
                tabTranslationStates[tabID] = .idle
            }
            tabDetectedLanguages.removeValue(forKey: tabID)
        }

        if let finalURL = updatedURL, !finalURL.isEmpty {
            if let managed = managedTabs[tabID] {
                let targetZoom = effectivePageZoom(forHost: URLResolver.host(for: URL(string: finalURL)))
                if abs(managed.webView.pageZoom - targetZoom) > 0.001 {
                    managed.webView.pageZoom = targetZoom
                }
            }
            recordHistory(
                title: updatedTitle ?? finalURL,
                urlString: finalURL,
                spaceID: tabSpaceID
            )
        }
    }

    // MARK: - Browsing History

    public func recordHistory(title: String, urlString: String, spaceID: UUID? = nil) {
        guard urlString.hasPrefix("http://") || urlString.hasPrefix("https://") else { return }

        // If the most recent entry has the exact same URL within the last 2 minutes, update its title/timestamp in place
        if let first = history.first,
           first.urlString == urlString,
           Date().timeIntervalSince(first.visitedAt) < 120 {
            if !title.isEmpty && first.title != title {
                history[0].title = title
                scheduleHistorySave()
            }
            return
        }

        let entry = HistoryEntry(
            title: title,
            urlString: urlString,
            visitedAt: Date(),
            spaceID: spaceID ?? activeSpaceID
        )
        history.insert(entry, at: 0)
        if history.count > 2000 {
            history.removeLast(history.count - 2000)
        }
        scheduleHistorySave()
    }

    public func deleteHistoryEntry(_ id: UUID) {
        history.removeAll { $0.id == id }
        scheduleHistorySave()
    }

    public func clearHistory() {
        history.removeAll()
        scheduleHistorySave()
        showToast("Cleared browsing history")
    }

    public func toggleHistoryDrawer() {
        if isHistoryDrawerPresented && activeLibrarySection == .history {
            isHistoryDrawerPresented = false
        } else {
            activeLibrarySection = .history
            isHistoryDrawerPresented = true
        }
    }

    public func toggleLibraryDrawer(section: LibrarySection? = nil) {
        if let section {
            if isHistoryDrawerPresented && activeLibrarySection == section {
                isHistoryDrawerPresented = false
            } else {
                activeLibrarySection = section
                isHistoryDrawerPresented = true
            }
        } else {
            isHistoryDrawerPresented.toggle()
        }
    }

    // MARK: - Tab Management (Arc-style Pinned / Favorites / Folders / Today)

    @discardableResult
    public func openTab(
        url: URL,
        inSpaceID: UUID? = nil,
        activate: Bool = true,
        isPinned: Bool = false,
        isFavorite: Bool = false,
        folderID: UUID? = nil
    ) -> BrowserTab {
        let targetSpaceID = inSpaceID ?? activeSpaceID
        guard let sIdx = spaces.firstIndex(where: { $0.id == targetSpaceID }) else {
            return BrowserTab(urlString: url.absoluteString)
        }

        let pinnedFlag = isPinned || (folderID != nil)
        let tab = BrowserTab(
            title: URLResolver.host(for: url) ?? url.absoluteString,
            urlString: url.absoluteString,
            pinnedURLString: (pinnedFlag || isFavorite) ? url.absoluteString : nil,
            isPinned: pinnedFlag,
            isFavorite: isFavorite,
            folderID: folderID
        )
        spaces[sIdx].tabs.append(tab)
        if let folderID, let fIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == folderID }) {
            spaces[sIdx].folders[fIdx].isExpanded = true
        }
        if activate {
            spaces[sIdx].activeTabID = tab.id
            activeSpaceID = targetSpaceID
        }
        scheduleSave()
        return tab
    }

    public func navigateActiveTab(to input: String) {
        guard let url = URLResolver.resolve(input) else { return }
        if let currentTab = activeTab {
            let managed = ensureManagedTab(for: currentTab, in: activeSpace)
            managed.load(url: url)
            updateTabMetadata(tabID: currentTab.id, title: nil, urlString: url.absoluteString)
        } else {
            openTab(url: url, activate: true)
        }
    }

    public func openInputInNewTab(_ input: String, folderID: UUID? = nil) {
        guard let url = URLResolver.resolve(input) else { return }
        openTab(url: url, activate: true, isPinned: folderID != nil, folderID: folderID)
    }

    public func selectTab(_ tabID: UUID, inSpaceID: UUID? = nil) {
        let targetID = inSpaceID ?? activeSpaceID
        guard let sIdx = spaces.firstIndex(where: { $0.id == targetID }) else { return }
        let previousActiveTabID = activeTab?.id
        let now = Date()

        if let previousActiveTabID, previousActiveTabID != tabID {
            touchLastAccessed(tabID: previousActiveTabID, at: now)
            if powerSettings.pauseMediaInBackgroundTabs {
                managedTabs[previousActiveTabID]?.setMediaPlaybackSuspended(true)
            }
            managedTabs[previousActiveTabID]?.setBackgroundPowerState(true, settings: experimentalSettings)
        }

        activeSpaceID = targetID
        spaces[sIdx].activeTabID = tabID
        if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
            spaces[sIdx].tabs[tIdx].lastAccessedAt = now
        }
        managedTabs[tabID]?.setMediaPlaybackSuspended(false)
        managedTabs[tabID]?.setBackgroundPowerState(false, settings: experimentalSettings)
        scheduleSave()
    }

    public func selectTabAtIndex(_ oneBasedIndex: Int) {
        let ordered = activeSpace.orderedVisibleTabs
        guard oneBasedIndex >= 1, oneBasedIndex <= ordered.count else { return }
        selectTab(ordered[oneBasedIndex - 1].id)
    }

    public func selectRelativeTab(offset: Int) {
        let ordered = activeSpace.orderedVisibleTabs
        guard !ordered.isEmpty else { return }
        if let activeID = activeTab?.id, let idx = ordered.firstIndex(where: { $0.id == activeID }) {
            let nextIdx = (idx + offset + ordered.count) % ordered.count
            selectTab(ordered[nextIdx].id)
        } else {
            selectTab(ordered[0].id)
        }
    }

    /// Arc-style Cmd+W:
    /// - Today tabs are closed and removed from the sidebar.
    /// - Pinned/Favorite tabs stay in the sidebar but their WebView is unloaded (put to sleep) and focus moves to another tab.
    public func closeOrSleepTab(_ tabID: UUID) {
        guard let sIdx = spaces.firstIndex(where: { $0.tabs.contains(where: { $0.id == tabID }) }),
              let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) else {
            return
        }

        let tab = spaces[sIdx].tabs[tIdx]
        if tab.isPinned || tab.isFavorite {
            unloadWebView(for: tabID)
            if spaces[sIdx].activeTabID == tabID {
                let ordered = spaces[sIdx].orderedVisibleTabs
                if let nextLoaded = ordered.first(where: { $0.id != tabID && loadedTabIDs.contains($0.id) }) {
                    spaces[sIdx].activeTabID = nextLoaded.id
                } else if let nextToday = spaces[sIdx].todayTabs.first(where: { $0.id != tabID }) {
                    spaces[sIdx].activeTabID = nextToday.id
                } else {
                    spaces[sIdx].activeTabID = nil
                }
                resumeActiveTabIfNeeded()
            }
            showToast("Unloaded pinned tab")
            scheduleSave()
        } else {
            deleteTab(tabID)
        }
    }

    /// Permanently removes a tab (including pinned/favorite tabs) from the sidebar.
    public func deleteTab(_ tabID: UUID) {
        guard let sIdx = spaces.firstIndex(where: { $0.tabs.contains(where: { $0.id == tabID }) }),
              let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) else {
            return
        }

        let wasActive = (spaces[sIdx].activeTabID == tabID)
        spaces[sIdx].tabs.remove(at: tIdx)
        unloadWebView(for: tabID)

        if wasActive {
            if spaces[sIdx].tabs.isEmpty {
                spaces[sIdx].activeTabID = nil
            } else {
                let nextIdx = min(tIdx, spaces[sIdx].tabs.count - 1)
                spaces[sIdx].activeTabID = spaces[sIdx].tabs[nextIdx].id
            }
            resumeActiveTabIfNeeded()
        }
        scheduleSave()
    }

    private func resumeActiveTabIfNeeded() {
        guard let id = activeTab?.id else { return }
        touchLastAccessed(tabID: id, at: Date())
        managedTabs[id]?.setMediaPlaybackSuspended(false)
        managedTabs[id]?.setBackgroundPowerState(false, settings: experimentalSettings)
    }

    public func closeTab(_ tabID: UUID) {
        closeOrSleepTab(tabID)
    }

    public func closeActiveTab() {
        if let tab = activeTab {
            closeOrSleepTab(tab.id)
        }
    }

    /// Arc-style Cmd+D: pins the active Today tab into the Space's Pinned section (or unpins it back to Today)
    /// with a smooth vertical flight animation.
    public func togglePinActiveTab() {
        guard let tab = activeTab else { return }
        togglePin(tabID: tab.id)
        if let updated = activeSpace.tabs.first(where: { $0.id == tab.id }) {
            if updated.isPinned {
                showToast("Pinned to \(activeSpace.name)")
            } else {
                showToast("Moved back to Today")
            }
        }
    }

    public func togglePin(tabID: UUID) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            for sIdx in spaces.indices {
                if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
                    let newPinned = !spaces[sIdx].tabs[tIdx].isPinned
                    spaces[sIdx].tabs[tIdx].isPinned = newPinned
                    if newPinned {
                        spaces[sIdx].tabs[tIdx].isFavorite = false
                        spaces[sIdx].tabs[tIdx].pinnedURLString = spaces[sIdx].tabs[tIdx].urlString
                    } else {
                        spaces[sIdx].tabs[tIdx].folderID = nil
                        spaces[sIdx].tabs[tIdx].pinnedURLString = nil
                    }
                    scheduleSave()
                    return
                }
            }
        }
    }

    public func toggleFavorite(tabID: UUID) {
        for sIdx in spaces.indices {
            if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
                let newFav = !spaces[sIdx].tabs[tIdx].isFavorite
                spaces[sIdx].tabs[tIdx].isFavorite = newFav
                if newFav {
                    spaces[sIdx].tabs[tIdx].isPinned = false
                    spaces[sIdx].tabs[tIdx].folderID = nil
                    spaces[sIdx].tabs[tIdx].pinnedURLString = spaces[sIdx].tabs[tIdx].urlString
                }
                scheduleSave()
                return
            }
        }
    }

    public func resetTabToPinnedURL(tabID: UUID) {
        for sIdx in spaces.indices {
            if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
                guard let homeURL = spaces[sIdx].tabs[tIdx].homeURL else { return }
                spaces[sIdx].tabs[tIdx].urlString = homeURL.absoluteString
                if let managed = managedTabs[tabID] {
                    managed.load(url: homeURL)
                }
                scheduleSave()
                showToast("Returned to pinned URL")
                return
            }
        }
    }

    public func moveTab(_ tabID: UUID, toFolderID folderID: UUID?) {
        moveTabToPinned(tabID, folderID: folderID, before: nil)
    }

    /// Moves a tab into Favorites, optionally placing it at the position of `targetTabID`.
    public func moveTabToFavorites(_ tabID: UUID, before targetTabID: UUID? = nil) {
        let sIdx = activeSpaceIndex
        guard let srcIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let originalTargetIdx = targetTabID.flatMap { id in spaces[sIdx].tabs.firstIndex(where: { $0.id == id }) }
        let movingForward = originalTargetIdx.map { srcIdx < $0 } ?? false

        var tab = spaces[sIdx].tabs.remove(at: srcIdx)
        tab.isFavorite = true
        tab.isPinned = false
        tab.folderID = nil
        if tab.pinnedURLString == nil {
            tab.pinnedURLString = tab.urlString
        }

        if let targetTabID,
           targetTabID != tabID,
           let targetIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == targetTabID }) {
            let insertIdx = movingForward ? targetIdx + 1 : targetIdx
            spaces[sIdx].tabs.insert(tab, at: min(insertIdx, spaces[sIdx].tabs.count))
        } else {
            spaces[sIdx].tabs.append(tab)
        }
        scheduleSave()
    }

    /// Moves a tab into Pinned (or a specific folder), optionally placing it at `targetTabID`.
    public func moveTabToPinned(_ tabID: UUID, folderID: UUID?, before targetTabID: UUID? = nil) {
        let sIdx = activeSpaceIndex
        guard let srcIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let originalTargetIdx = targetTabID.flatMap { id in spaces[sIdx].tabs.firstIndex(where: { $0.id == id }) }
        let movingForward = originalTargetIdx.map { srcIdx < $0 } ?? false

        var tab = spaces[sIdx].tabs.remove(at: srcIdx)
        tab.isPinned = true
        tab.isFavorite = false
        tab.folderID = folderID
        if tab.pinnedURLString == nil {
            tab.pinnedURLString = tab.urlString
        }
        if let folderID, let fIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == folderID }) {
            spaces[sIdx].folders[fIdx].isExpanded = true
        }

        if let targetTabID,
           targetTabID != tabID,
           let targetIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == targetTabID }) {
            let insertIdx = movingForward ? targetIdx + 1 : targetIdx
            spaces[sIdx].tabs.insert(tab, at: min(insertIdx, spaces[sIdx].tabs.count))
        } else {
            spaces[sIdx].tabs.append(tab)
        }
        scheduleSave()
    }

    /// Moves a tab into Today (unpinned), optionally placing it at `targetTabID`.
    public func moveTabToToday(_ tabID: UUID, before targetTabID: UUID? = nil) {
        let sIdx = activeSpaceIndex
        guard let srcIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) else { return }
        let originalTargetIdx = targetTabID.flatMap { id in spaces[sIdx].tabs.firstIndex(where: { $0.id == id }) }
        let movingForward = originalTargetIdx.map { srcIdx < $0 } ?? false

        var tab = spaces[sIdx].tabs.remove(at: srcIdx)
        tab.isPinned = false
        tab.isFavorite = false
        tab.folderID = nil
        tab.pinnedURLString = nil

        if let targetTabID,
           targetTabID != tabID,
           let targetIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == targetTabID }) {
            let insertIdx = movingForward ? targetIdx + 1 : targetIdx
            spaces[sIdx].tabs.insert(tab, at: min(insertIdx, spaces[sIdx].tabs.count))
        } else {
            spaces[sIdx].tabs.append(tab)
        }
        scheduleSave()
    }

    /// Drops `sourceTabID` onto `targetTabID`, matching the target's section (Favorite / Pinned / Folder / Today)
    /// and reordering seamlessly just like Arc.
    public func reorderOrMoveTab(_ sourceTabID: UUID, onto targetTabID: UUID) {
        guard sourceTabID != targetTabID else { return }
        let sIdx = activeSpaceIndex
        guard let target = spaces[sIdx].tabs.first(where: { $0.id == targetTabID }) else { return }

        if target.isFavorite {
            moveTabToFavorites(sourceTabID, before: targetTabID)
        } else if target.isPinned {
            moveTabToPinned(sourceTabID, folderID: target.folderID, before: targetTabID)
        } else {
            moveTabToToday(sourceTabID, before: targetTabID)
        }
    }

    /// Reorders `sourceFolderID` relative to `targetFolderID` (adopting the target's parent folder).
    public func reorderFolder(_ sourceFolderID: UUID, onto targetFolderID: UUID) {
        guard sourceFolderID != targetFolderID else { return }
        let sIdx = activeSpaceIndex
        guard let originalTargetIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == targetFolderID }) else { return }
        let targetParentID = spaces[sIdx].folders[originalTargetIdx].parentFolderID
        if isFolder(targetFolderID, descendantOf: sourceFolderID, in: spaces[sIdx].folders) {
            return
        }
        guard let srcIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == sourceFolderID }) else { return }
        let movingForward = srcIdx < originalTargetIdx

        var folder = spaces[sIdx].folders.remove(at: srcIdx)
        folder.parentFolderID = targetParentID

        guard let targetIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == targetFolderID }) else {
            spaces[sIdx].folders.append(folder)
            scheduleSave()
            return
        }
        let insertIdx = movingForward ? targetIdx + 1 : targetIdx
        spaces[sIdx].folders.insert(folder, at: min(insertIdx, spaces[sIdx].folders.count))
        scheduleSave()
    }

    /// Moves a folder inside `parentFolderID` (or top level if nil), preventing cycles.
    public func moveFolder(_ sourceFolderID: UUID, intoParent parentFolderID: UUID?) {
        guard sourceFolderID != parentFolderID else { return }
        let sIdx = activeSpaceIndex
        if let parentFolderID,
           isFolder(parentFolderID, descendantOf: sourceFolderID, in: spaces[sIdx].folders) {
            return
        }
        guard let srcIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == sourceFolderID }) else { return }
        spaces[sIdx].folders[srcIdx].parentFolderID = parentFolderID
        if let parentFolderID, let pIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == parentFolderID }) {
            spaces[sIdx].folders[pIdx].isExpanded = true
        }
        scheduleSave()
    }

    private func isFolder(_ candidateID: UUID, descendantOf ancestorID: UUID, in folders: [TabFolder]) -> Bool {
        var cursor: UUID? = candidateID
        var visited = Set<UUID>()
        while let current = cursor {
            if current == ancestorID { return true }
            if !visited.insert(current).inserted { break }
            cursor = folders.first(where: { $0.id == current })?.parentFolderID
        }
        return false
    }

    public func clearTodayTabs() {
        let sIdx = activeSpaceIndex
        let toRemove = spaces[sIdx].todayTabs.map(\.id)
        for id in toRemove {
            unloadWebView(for: id)
        }
        spaces[sIdx].tabs.removeAll { !$0.isPinned && !$0.isFavorite }
        if let activeID = spaces[sIdx].activeTabID,
           !spaces[sIdx].tabs.contains(where: { $0.id == activeID }) {
            spaces[sIdx].activeTabID = spaces[sIdx].tabs.first?.id
        }
        scheduleSave()
        showToast("Cleared Today tabs")
    }

    // MARK: - Folder Management

    @discardableResult
    public func createFolder(name: String, parentFolderID: UUID? = nil, iconName: String = "folder") -> TabFolder {
        let sIdx = activeSpaceIndex
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = TabFolder(
            name: trimmed.isEmpty ? "New Folder" : trimmed,
            iconName: iconName,
            isExpanded: true,
            parentFolderID: parentFolderID
        )
        spaces[sIdx].folders.append(folder)
        if let parentFolderID, let pIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == parentFolderID }) {
            spaces[sIdx].folders[pIdx].isExpanded = true
        }
        scheduleSave()
        return folder
    }

    public func renameFolder(id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let sIdx = activeSpaceIndex
        if let fIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == id }) {
            spaces[sIdx].folders[fIdx].name = trimmed
            scheduleSave()
        }
    }

    public func toggleFolderExpanded(id: UUID) {
        let sIdx = activeSpaceIndex
        if let fIdx = spaces[sIdx].folders.firstIndex(where: { $0.id == id }) {
            spaces[sIdx].folders[fIdx].isExpanded.toggle()
            scheduleSave()
        }
    }

    public func deleteFolder(id: UUID) {
        let sIdx = activeSpaceIndex
        let parentID = spaces[sIdx].folders.first(where: { $0.id == id })?.parentFolderID
        // Preserve tabs & subfolders by lifting them up to the parent folder (or top-level Pinned)
        for tIdx in spaces[sIdx].tabs.indices where spaces[sIdx].tabs[tIdx].folderID == id {
            spaces[sIdx].tabs[tIdx].folderID = parentID
        }
        for fIdx in spaces[sIdx].folders.indices where spaces[sIdx].folders[fIdx].parentFolderID == id {
            spaces[sIdx].folders[fIdx].parentFolderID = parentID
        }
        spaces[sIdx].folders.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Arc-style inline folder creation: immediately inserts "Untitled" into the sidebar
    /// and enters inline rename mode with all text selected (no modal popup sheet).
    public func presentNewFolderSheet(parentFolderID: UUID? = nil) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            let folder = createFolder(name: "Untitled", parentFolderID: parentFolderID)
            inlineRenamingFolderID = folder.id
        }
    }

    public func presentRenameFolderSheet(folderID: UUID) {
        inlineRenamingFolderID = folderID
    }

    public func commitInlineFolderRename(folderID: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            renameFolder(id: folderID, name: trimmed)
        }
        if inlineRenamingFolderID == folderID {
            inlineRenamingFolderID = nil
        }
    }

    public func cancelInlineFolderRename(folderID: UUID) {
        if inlineRenamingFolderID == folderID {
            inlineRenamingFolderID = nil
        }
    }

    // MARK: - Navigation & DRM Handoff

    public func goBack() {
        activeManagedTab?.goBack()
    }

    public func goForward() {
        activeManagedTab?.goForward()
    }

    public func reloadOrStop() {
        guard let managed = activeManagedTab else { return }
        if managed.runtime.isLoading {
            managed.webView.stopLoading()
        } else {
            managed.reload()
        }
    }

    public func copyCurrentURL() {
        let urlStr = activeURLString
        guard !urlStr.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urlStr, forType: .string)
        showToast("Copied URL")
    }

    public func openCurrentInSafari() {
        guard let url = activeURL else { return }
        if MediaCompatibility.openInSafari(url) {
            showToast("Opened in Safari")
        }
    }

    public func openCurrentInChromium() {
        guard let url = activeURL else { return }
        let label = MediaCompatibility.installedChromeName() ?? "external browser"
        if MediaCompatibility.openInChromiumOrFallback(url) {
            showToast("Opened in \(label)")
        }
    }

    public func dismissDRMBannerForCurrentSite() {
        if let domain = activeDRMService?.domain {
            dismissedDRMDomains.insert(domain)
        }
    }

    // MARK: - Space Management

    public func selectSpace(_ spaceID: UUID) {
        guard let idx = spaces.firstIndex(where: { $0.id == spaceID }) else { return }
        let previousSpaceID = activeSpaceID
        let previousActiveTabID = activeTab?.id
        let now = Date()

        if let previousActiveTabID {
            touchLastAccessed(tabID: previousActiveTabID, at: now)
        }

        if spaces[idx].isArchived {
            spaces[idx].isArchived = false
            spaces[idx].archivedAt = nil
        }
        activeSpaceID = spaceID

        let newActiveTabID = activeTab?.id
        if let newActiveTabID {
            touchLastAccessed(tabID: newActiveTabID, at: now)
            managedTabs[newActiveTabID]?.setMediaPlaybackSuspended(false)
            managedTabs[newActiveTabID]?.setBackgroundPowerState(false, settings: experimentalSettings)
        }

        if previousSpaceID != spaceID {
            if powerSettings.sleepHiddenSpacesOnSwitch {
                sleepTabs(inSpaceID: previousSpaceID, preservingTabID: newActiveTabID)
            } else if let previousActiveTabID, previousActiveTabID != newActiveTabID {
                if powerSettings.pauseMediaInBackgroundTabs {
                    managedTabs[previousActiveTabID]?.setMediaPlaybackSuspended(true)
                }
                managedTabs[previousActiveTabID]?.setBackgroundPowerState(true, settings: experimentalSettings)
            }
        }
        scheduleSave()
    }

    public func selectSpaceAtIndex(_ oneBasedIndex: Int) {
        let visible = activeSpaces
        guard oneBasedIndex >= 1, oneBasedIndex <= visible.count else { return }
        selectSpace(visible[oneBasedIndex - 1].id)
    }

    public func selectRelativeSpace(offset: Int) {
        let visible = activeSpaces
        guard visible.count > 1,
              let cur = visible.firstIndex(where: { $0.id == activeSpaceID }) else { return }
        let nextIdx = (cur + offset + visible.count) % visible.count
        selectSpace(visible[nextIdx].id)
    }

    public func archiveSpace(_ spaceID: UUID) {
        guard activeSpaces.count > 1,
              let idx = spaces.firstIndex(where: { $0.id == spaceID }),
              !spaces[idx].isArchived else {
            showToast("At least one active Space is required")
            return
        }
        for tab in spaces[idx].tabs {
            unloadWebView(for: tab.id)
        }
        let name = spaces[idx].name
        spaces[idx].isArchived = true
        spaces[idx].archivedAt = Date()

        if activeSpaceID == spaceID {
            if let fallback = activeSpaces.first {
                activeSpaceID = fallback.id
                resumeActiveTabIfNeeded()
            }
        }
        scheduleSave()
        showToast("Archived space \"\(name)\"")
    }

    public func unarchiveSpace(_ spaceID: UUID, activate: Bool = true) {
        guard let idx = spaces.firstIndex(where: { $0.id == spaceID }),
              spaces[idx].isArchived else { return }
        spaces[idx].isArchived = false
        spaces[idx].archivedAt = nil
        if activate {
            activeSpaceID = spaceID
            resumeActiveTabIfNeeded()
        }
        scheduleSave()
        showToast("Restored space \"\(spaces[idx].name)\"")
    }

    public func toggleActiveSpacePinnedCollapsed() {
        spaces[activeSpaceIndex].isPinnedSectionCollapsed.toggle()
        scheduleSave()
    }

    public func moveSpace(_ spaceID: UUID, offset: Int) {
        let visibleIDs = activeSpaces.map(\.id)
        guard let pos = visibleIDs.firstIndex(of: spaceID) else { return }
        let targetPos = pos + offset
        guard targetPos >= 0, targetPos < visibleIDs.count else { return }
        let targetID = visibleIDs[targetPos]
        guard let srcIdx = spaces.firstIndex(where: { $0.id == spaceID }),
              let dstIdx = spaces.firstIndex(where: { $0.id == targetID }) else { return }
        spaces.swapAt(srcIdx, dstIdx)
        scheduleSave()
    }

    @discardableResult
    public func createSpace(
        name: String,
        iconName: String,
        primaryColor: RGBAColor,
        secondaryColor: RGBAColor
    ) -> Space {
        let space = Space(
            name: name.isEmpty ? "Space \(spaces.count + 1)" : name,
            iconName: iconName,
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            folders: [],
            tabs: []
        )
        spaces.append(space)
        activeSpaceID = space.id
        scheduleSave()
        return space
    }

    public func updateSpace(
        id: UUID,
        name: String,
        iconName: String,
        primaryColor: RGBAColor,
        secondaryColor: RGBAColor
    ) {
        guard let idx = spaces.firstIndex(where: { $0.id == id }) else { return }
        spaces[idx].name = name.isEmpty ? spaces[idx].name : name
        spaces[idx].iconName = iconName
        spaces[idx].primaryColor = primaryColor
        spaces[idx].secondaryColor = secondaryColor
        scheduleSave()
    }

    public func deleteSpace(_ spaceID: UUID) {
        guard let idx = spaces.firstIndex(where: { $0.id == spaceID }) else { return }
        if !spaces[idx].isArchived && activeSpaces.count <= 1 {
            showToast("At least one active Space is required")
            return
        }
        for tab in spaces[idx].tabs {
            unloadWebView(for: tab.id)
        }
        spaces.remove(at: idx)
        if activeSpaceID == spaceID {
            activeSpaceID = activeSpaces.first?.id ?? spaces[0].id
            resumeActiveTabIfNeeded()
        }
        scheduleSave()
    }

    // MARK: - UI Controls

    public func presentCommandBar(mode: CommandBarMode) {
        commandBarMode = mode
        isCommandBarPresented = true
    }

    public func toggleSidebar() {
        isSidebarVisible.toggle()
        scheduleSave()
    }

    public func setSidebarWidth(_ width: CGFloat) {
        let clamped = min(380, max(180, width))
        if abs(sidebarWidth - clamped) > 0.1 {
            sidebarWidth = clamped
            scheduleSave()
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        toastWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.toastMessage = nil
            }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    // MARK: - AdBlocker Controls

    public func updateAdBlockSettings(_ mutate: (inout AdBlockSettings) -> Void, reloadActive: Bool = true) {
        mutate(&adBlockSettings)
        scheduleSave()
        Task { @MainActor [weak self] in
            await self?.recompileAdBlocker(reloadActive: reloadActive)
        }
    }

    public func toggleAdBlockForCurrentSite() {
        guard let host = activeHost else {
            updateAdBlockSettings { $0.isEnabled.toggle() }
            return
        }
        updateAdBlockSettings { settings in
            if settings.disabledDomains.contains(host) {
                settings.disabledDomains.remove(host)
            } else {
                settings.disabledDomains.insert(host)
            }
        }
        let active = adBlockSettings.isActive(forHost: host)
        showToast(active ? "AdBlock enabled on \(host)" : "AdBlock paused on \(host)")
    }

    public func recompileAdBlocker(reloadActive: Bool) async {
        let (ruleList, compiled) = await AdBlockEngine.compileContentRuleList(from: adBlockSettings)
        self.compiledContentRuleList = ruleList
        self.compiledAdBlockRules = compiled
        self.compiledRuleCount = compiled.ruleCount

        for managed in managedTabs.values {
            managed.updateContentRules(
                contentRuleList: ruleList,
                adBlockSettings: adBlockSettings,
                compiledAdBlock: compiled,
                darkModeSettings: darkModeSettings,
                useOverlayScrollbars: appearanceSettings.useOverlayScrollbars,
                bitwardenSettings: bitwardenSettings
            )
        }
        if reloadActive {
            activeManagedTab?.reload()
        }
    }

    // MARK: - Dark Mode Controls (Live update without reload!)

    public var isDarkModeActiveForCurrentSite: Bool {
        darkModeSettings.effectiveConfig(forHost: activeHost).isActive(systemIsDark: isSystemDarkMode)
    }

    public func updateDarkModeGlobal(_ mutate: (inout DarkModeSiteConfig) -> Void) {
        mutate(&darkModeSettings.global)
        applyDarkModeEverywhere()
        scheduleSave()
    }

    public func updateDarkModeForCurrentSite(_ mutate: (inout DarkModeSiteConfig) -> Void) {
        guard let host = activeHost else {
            updateDarkModeGlobal(mutate)
            return
        }
        var current = darkModeSettings.siteOverrides[host] ?? darkModeSettings.global
        mutate(&current)
        darkModeSettings.siteOverrides[host] = current
        applyDarkModeEverywhere()
        scheduleSave()
    }

    public func setDarkModeActivationForCurrentContext(_ activation: DarkModeActivation) {
        if let host = activeHost, darkModeSettings.hasOverride(forHost: host) {
            updateDarkModeForCurrentSite { $0.activation = activation }
        } else {
            updateDarkModeGlobal { $0.activation = activation }
        }
    }

    public func resetDarkModeOverrideForCurrentSite() {
        guard let host = activeHost else { return }
        darkModeSettings.siteOverrides.removeValue(forKey: host)
        applyDarkModeEverywhere()
        scheduleSave()
        showToast("Using global Dark Mode for \(host)")
    }

    public func toggleDarkModeQuick() {
        let nextActivation: (DarkModeActivation) -> DarkModeActivation = { current in
            switch current {
            case .off: return .auto
            case .auto: return .on
            case .on: return .off
            }
        }
        if let host = activeHost, darkModeSettings.hasOverride(forHost: host) {
            updateDarkModeForCurrentSite { $0.activation = nextActivation($0.activation) }
            let mode = darkModeSettings.effectiveConfig(forHost: host).activation
            showToast("Dark Mode: \(mode.rawValue) (\(host))")
        } else {
            updateDarkModeGlobal { $0.activation = nextActivation($0.activation) }
            let mode = darkModeSettings.global.activation
            let suffix = mode == .auto ? " (Follow System)" : ""
            showToast("Dark Mode: \(mode.rawValue)\(suffix)")
        }
    }

    private func applyDarkModeEverywhere() {
        for managed in managedTabs.values {
            managed.updateUserScripts(
                adBlockSettings: adBlockSettings,
                compiledAdBlock: compiledAdBlockRules,
                darkModeSettings: darkModeSettings,
                useOverlayScrollbars: appearanceSettings.useOverlayScrollbars,
                bitwardenSettings: bitwardenSettings
            )
            managed.applyDarkModeLive(settings: darkModeSettings)
        }
    }

    private func applyOverlayScrollbarEverywhere() {
        let enabled = appearanceSettings.useOverlayScrollbars
        for managed in managedTabs.values {
            managed.updateUserScripts(
                adBlockSettings: adBlockSettings,
                compiledAdBlock: compiledAdBlockRules,
                darkModeSettings: darkModeSettings,
                useOverlayScrollbars: enabled,
                bitwardenSettings: bitwardenSettings
            )
            managed.applyOverlayScrollbarLive(isEnabled: enabled)
        }
    }

    // MARK: - On-Device Page Translation (Apple Translation.framework)

    public var activeTabTranslationStatus: PageTranslationStatus {
        guard let tabID = activeTab?.id else { return .idle }
        return tabTranslationStates[tabID] ?? .idle
    }

    public var activeTabDetectedLanguage: String? {
        guard let tabID = activeTab?.id else { return nil }
        return tabDetectedLanguages[tabID]
    }

    /// Shows the translate button in the URL bar when a foreign language is detected or translation is active/done.
    public var shouldShowURLBarTranslateIcon: Bool {
        guard activeTab != nil else { return false }
        if activeTabTranslationStatus != .idle {
            return true
        }
        guard let detected = activeTabDetectedLanguage else { return false }
        let target = PageTranslationEngine.normalizeLanguageCode(translationSettings.targetLanguage)
        return detected.lowercased() != target.lowercased()
    }

    public func updateTranslationSettings(_ mutate: (inout TranslationSettings) -> Void) {
        mutate(&translationSettings)
        appearanceSettings.translationTargetLanguage = translationSettings.targetLanguage
        scheduleSave()
    }

    public func setSiteTranslationRule(_ rule: SiteTranslationRule, forHost rawHost: String?) {
        guard let host = rawHost?.lowercased(), !host.isEmpty else { return }
        updateTranslationSettings { $0.setRule(rule, forHost: host) }
        switch rule {
        case .alwaysTranslate:
            dismissedPromptDomains.remove(host)
            showToast("Always translate \(host)")
            if activeHost == host {
                requestPageTranslation()
            }
        case .neverTranslate:
            isTranslationPopoverPresented = false
            if let tabID = activeTab?.id {
                tabDetectedLanguages.removeValue(forKey: tabID)
            }
            showToast("Never translate \(host)")
        case .inheritDefault:
            showToast("Using default translation rule for \(host)")
        }
    }

    public func cancelTranslationPrompt() {
        isTranslationPopoverPresented = false
        if let host = activeHost {
            dismissedPromptDomains.insert(host)
        }
    }

    private func handleTabDidFinishLoad(tabID: UUID, url: URL?) {
        let host = URLResolver.host(for: url)
        let effective = translationSettings.effectiveBehavior(forHost: host)
        guard effective != .off else {
            tabDetectedLanguages.removeValue(forKey: tabID)
            return
        }
        guard managedTabs[tabID] != nil else { return }

        Task { @MainActor [weak self] in
            // Wait briefly for SPA hydration before sampling text
            try? await Task.sleep(for: .milliseconds(450))
            guard let self, let liveManaged = self.managedTabs[tabID] else { return }
            guard let sample = try? await liveManaged.evaluateJSInClientWorld(PageTranslationEngine.sampleTextForDetectionJS),
                  let detected = PageTranslationEngine.detectLanguageCode(fromText: sample) else {
                self.tabDetectedLanguages.removeValue(forKey: tabID)
                return
            }

            let target = PageTranslationEngine.normalizeLanguageCode(self.translationSettings.targetLanguage)
            if detected.lowercased() == target.lowercased() {
                self.tabDetectedLanguages.removeValue(forKey: tabID)
                return
            }

            self.tabDetectedLanguages[tabID] = detected

            let currentHost = URLResolver.host(for: liveManaged.webView.url ?? url)
            let behavior = self.translationSettings.effectiveBehavior(forHost: currentHost)
            switch behavior {
            case .autoTranslate:
                if self.tabTranslationStates[tabID] == nil || self.tabTranslationStates[tabID] == .idle {
                    self.requestPageTranslation(
                        forTabID: tabID,
                        sourceLanguageCode: detected,
                        targetLanguageCode: target
                    )
                }
            case .prompt:
                if NSApp?.isActive == true,
                   self.activeTab?.id == tabID,
                   let currentHost,
                   !self.dismissedPromptDomains.contains(currentHost),
                   !self.isCommandBarPresented,
                   !self.isSiteControlPresented {
                    self.isTranslationPopoverPresented = true
                }
            case .iconOnly, .off:
                break
            }
        }
    }

    public func toggleOrTranslateActiveTab(sourceLanguageCode: String? = nil, targetLanguageCode: String? = nil) {
        guard let tab = activeTab else { return }
        if case .translated = tabTranslationStates[tab.id],
           sourceLanguageCode == nil,
           targetLanguageCode == nil {
            restoreOriginalActiveTab()
            return
        }
        requestPageTranslation(
            forTabID: tab.id,
            sourceLanguageCode: sourceLanguageCode,
            targetLanguageCode: targetLanguageCode ?? translationSettings.targetLanguage
        )
    }

    public func requestPageTranslation(
        forTabID explicitTabID: UUID? = nil,
        sourceLanguageCode: String? = nil,
        targetLanguageCode: String? = nil
    ) {
        guard let tabID = explicitTabID ?? activeTab?.id,
              let managed = managedTabs[tabID] ?? activeManagedTab else { return }

        let targetCode = targetLanguageCode ?? translationSettings.targetLanguage
        tabTranslationStates[tabID] = .extracting

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let jsonString = try await managed.evaluateJSInClientWorld(PageTranslationEngine.extractSegmentsJS)
                guard let jsonString,
                      let data = jsonString.data(using: .utf8),
                      let segments = try? JSONDecoder().decode([ExtractedTextSegment].self, from: data),
                      !segments.isEmpty else {
                    self.tabTranslationStates[tabID] = .idle
                    self.showToast("No translatable text found")
                    return
                }

                let detectedSource = sourceLanguageCode
                    .map { PageTranslationEngine.normalizeLanguageCode($0) }
                    ?? PageTranslationEngine.detectLanguageCode(from: segments)
                let normalizedTarget = PageTranslationEngine.normalizeLanguageCode(targetCode)

                self.tabDetectedLanguages[tabID] = detectedSource

                if detectedSource.lowercased() == normalizedTarget.lowercased() {
                    self.tabTranslationStates[tabID] = .idle
                    let langName = PageTranslationEngine.languageDisplayName(for: normalizedTarget)
                    self.showToast("Page is already in \(langName)")
                    return
                }

                self.pendingTranslationJob = PendingTranslationJob(
                    tabID: tabID,
                    segments: segments,
                    sourceCode: detectedSource,
                    targetCode: normalizedTarget
                )

                let sourceLang = Locale.Language(identifier: detectedSource)
                let targetLang = Locale.Language(identifier: normalizedTarget)
                self.tabTranslationStates[tabID] = .translating(
                    completed: 0,
                    total: segments.count,
                    sourceCode: detectedSource,
                    targetCode: normalizedTarget
                )

                if var existing = self.translationConfiguration,
                   existing.source == sourceLang,
                   existing.target == targetLang {
                    existing.invalidate()
                    self.translationConfiguration = existing
                } else {
                    self.translationConfiguration = TranslationSession.Configuration(
                        source: sourceLang,
                        target: targetLang
                    )
                }
            } catch {
                self.tabTranslationStates[tabID] = .failed("Failed to read page text")
                self.showToast("Translation failed")
            }
        }
    }

    public func runPendingTranslation(using session: TranslationSession) async {
        guard let job = pendingTranslationJob else { return }
        pendingTranslationJob = nil

        guard let managed = managedTabs[job.tabID] else {
            tabTranslationStates[job.tabID] = .idle
            return
        }

        do {
            try await session.prepareTranslation()

            let chunkSize = 80
            var translatedCount = 0
            let total = job.segments.count

            var start = 0
            while start < total {
                let end = min(start + chunkSize, total)
                let slice = Array(job.segments[start..<end])
                let translated = try await PageTranslationEngine.translateChunk(slice, using: session)
                let pairs = translated.map { (id: $0.id, translated: $0.translated) }

                let patchJS = PageTranslationEngine.applyTranslationsJS(pairs)
                if !patchJS.isEmpty {
                    _ = try? await managed.evaluateJSInClientWorld(patchJS)
                }

                translatedCount += pairs.count
                tabTranslationStates[job.tabID] = .translating(
                    completed: min(end, total),
                    total: total,
                    sourceCode: job.sourceCode,
                    targetCode: job.targetCode
                )
                start = end
            }

            tabTranslationStates[job.tabID] = .translated(
                sourceCode: job.sourceCode,
                targetCode: job.targetCode,
                count: translatedCount
            )
            showToast("Translated (\(job.sourceCode.uppercased()) → \(job.targetCode.uppercased()))")
        } catch {
            tabTranslationStates[job.tabID] = .failed(error.localizedDescription)
            showToast("Translation unavailable: check language pack")
        }
    }

    public func restoreOriginalActiveTab() {
        guard let tab = activeTab, let managed = managedTabs[tab.id] else { return }
        managed.webView.evaluateJavaScript(
            PageTranslationEngine.restoreOriginalJS,
            in: nil,
            in: .defaultClient,
            completionHandler: nil
        )
        tabTranslationStates[tab.id] = .idle
        showToast("Restored original text")
    }

    public func dismissTranslationBannerForActiveTab() {
        guard let tab = activeTab else { return }
        tabTranslationStates[tab.id] = .idle
    }

    // MARK: - Page Zoom (Cmd+ / Cmd- / Cmd+0)

    public static let zoomSteps: [Double] = [
        0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0
    ]

    public func effectivePageZoom(forHost host: String?) -> Double {
        if let host = host?.lowercased(), !host.isEmpty, let custom = siteZoomLevels[host] {
            return custom
        }
        return appearanceSettings.defaultPageZoom
    }

    public var activePageZoom: Double {
        effectivePageZoom(forHost: activeHost)
    }

    public func zoomInActiveTab() {
        let current = activePageZoom
        let next = Self.zoomSteps.first(where: { $0 > current + 0.01 }) ?? Self.zoomSteps.last!
        setZoomForActiveSite(next)
    }

    public func zoomOutActiveTab() {
        let current = activePageZoom
        let next = Self.zoomSteps.last(where: { $0 < current - 0.01 }) ?? Self.zoomSteps.first!
        setZoomForActiveSite(next)
    }

    public func resetZoomActiveTab() {
        if let host = activeHost {
            siteZoomLevels.removeValue(forKey: host)
        }
        let target = appearanceSettings.defaultPageZoom
        applyZoomToMatchingTabs(host: activeHost, zoom: target)
        scheduleSave()
        showToast("Zoom \(Int((target * 100).rounded()))%")
    }

    public func setZoomForActiveSite(_ zoom: Double) {
        let clamped = max(0.5, min(3.0, zoom))
        if let host = activeHost {
            if abs(clamped - appearanceSettings.defaultPageZoom) < 0.005 {
                siteZoomLevels.removeValue(forKey: host)
            } else {
                siteZoomLevels[host] = clamped
            }
            applyZoomToMatchingTabs(host: host, zoom: clamped)
        } else {
            appearanceSettings.defaultPageZoom = clamped
            applyZoomEverywhere()
        }
        scheduleSave()
        showToast("Zoom \(Int((clamped * 100).rounded()))%")
    }

    private func applyZoomToMatchingTabs(host: String?, zoom: Double) {
        guard let host = host?.lowercased(), !host.isEmpty else {
            activeManagedTab?.webView.pageZoom = zoom
            return
        }
        for managed in managedTabs.values {
            let tabHost = URLResolver.host(for: managed.webView.url ?? managed.runtime.url)
            if tabHost == host {
                managed.webView.pageZoom = zoom
            }
        }
    }

    private func applyZoomEverywhere() {
        for managed in managedTabs.values {
            let tabHost = URLResolver.host(for: managed.webView.url ?? managed.runtime.url)
            managed.webView.pageZoom = effectivePageZoom(forHost: tabHost)
        }
    }

    // MARK: - Appearance Settings

    public func updateAppearance(_ mutate: (inout AppearanceSettings) -> Void) {
        let previousDefaultZoom = appearanceSettings.defaultPageZoom
        let previousOverlayScrollbar = appearanceSettings.useOverlayScrollbars
        mutate(&appearanceSettings)
        if abs(previousDefaultZoom - appearanceSettings.defaultPageZoom) > 0.001 {
            applyZoomEverywhere()
        }
        if previousOverlayScrollbar != appearanceSettings.useOverlayScrollbars {
            applyOverlayScrollbarEverywhere()
        }
        scheduleSave()
    }

    public func resetAppearanceToDefaults() {
        appearanceSettings = AppearanceSettings()
        applyZoomEverywhere()
        applyOverlayScrollbarEverywhere()
        scheduleSave()
        showToast("Reset appearance to defaults")
    }

    // MARK: - Power & Memory Management (Public WebKit APIs)

    public var backgroundLoadedTabCount: Int {
        let currentID = activeTab?.id
        return loadedTabIDs.filter { $0 != currentID }.count
    }

    public func updatePowerSettings(_ mutate: (inout PowerSettings) -> Void) {
        let previousPauseMedia = powerSettings.pauseMediaInBackgroundTabs
        mutate(&powerSettings)
        scheduleSave()

        if previousPauseMedia != powerSettings.pauseMediaInBackgroundTabs {
            let currentID = activeTab?.id
            for (tabID, managed) in managedTabs {
                if tabID == currentID {
                    managed.setMediaPlaybackSuspended(false)
                } else {
                    managed.setMediaPlaybackSuspended(powerSettings.pauseMediaInBackgroundTabs)
                }
            }
        }
    }

    /// Unloads every loaded background WebView except the currently active tab.
    @discardableResult
    public func sleepAllBackgroundTabs() -> Int {
        let currentID = activeTab?.id
        let targets = loadedTabIDs.filter { $0 != currentID }
        for tabID in targets {
            unloadWebView(for: tabID)
        }
        if targets.isEmpty {
            showToast("No background tabs in memory")
        } else {
            showToast("Put \(targets.count) background tab\(targets.count == 1 ? "" : "s") to sleep")
        }
        return targets.count
    }

    /// Unloads background tabs that have been idle longer than `powerSettings.idleSleepMinutes`.
    /// When `respectPlayingMedia` is true and background media suspension is off, tabs actively playing audio/video are kept awake.
    @discardableResult
    public func sleepIdleBackgroundTabs(now: Date = Date(), respectPlayingMedia: Bool = true) async -> Int {
        let threshold = TimeInterval(max(1, powerSettings.idleSleepMinutes) * 60)
        let currentID = activeTab?.id

        var candidates: [UUID] = []
        for space in spaces {
            for tab in space.tabs {
                guard tab.id != currentID, loadedTabIDs.contains(tab.id) else { continue }
                if now.timeIntervalSince(tab.lastAccessedAt) >= threshold {
                    candidates.append(tab.id)
                }
            }
        }

        var sleptCount = 0
        for tabID in candidates {
            if respectPlayingMedia && !powerSettings.pauseMediaInBackgroundTabs,
               let managed = managedTabs[tabID],
               await managed.isMediaPlaying() {
                continue
            }
            // Re-check active tab after async suspension point
            guard activeTab?.id != tabID, loadedTabIDs.contains(tabID) else { continue }
            unloadWebView(for: tabID)
            sleptCount += 1
        }
        return sleptCount
    }

    private func sleepTabs(inSpaceID spaceID: UUID, preservingTabID: UUID?) {
        guard let space = spaces.first(where: { $0.id == spaceID }) else { return }
        for tab in space.tabs where tab.id != preservingTabID && loadedTabIDs.contains(tab.id) {
            unloadWebView(for: tab.id)
        }
    }

    private func touchLastAccessed(tabID: UUID, at date: Date) {
        for sIdx in spaces.indices {
            if let tIdx = spaces[sIdx].tabs.firstIndex(where: { $0.id == tabID }) {
                spaces[sIdx].tabs[tIdx].lastAccessedAt = date
                return
            }
        }
    }

    private func startIdleSleepMonitor() {
        Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { break }
                if self.powerSettings.autoSleepIdleTabs {
                    _ = await self.sleepIdleBackgroundTabs()
                }
            }
        }
    }

    // MARK: - Experimental WebKit SPI Controls & Diagnostics

    public var isSPISafeModeActive: Bool {
        _ = spiSafeModeRevision
        return WebKitSPI.isSafeModeActive
    }

    public var spiSafeModeReason: String? {
        _ = spiSafeModeRevision
        return WebKitSPI.safeModeReason
    }

    public func updateExperimentalSettings(_ mutate: (inout ExperimentalEngineSettings) -> Void) {
        mutate(&experimentalSettings)
        for managed in managedTabs.values {
            managed.applyExperimentalSettings(experimentalSettings)
        }
        scheduleSave()
    }

    public func resetSPISafeMode() {
        WebKitSPI.resetSafeMode()
        spiSafeModeRevision += 1
        for managed in managedTabs.values {
            managed.applyExperimentalSettings(experimentalSettings)
        }
        showToast("Safe Mode cleared — Private SPIs re-enabled")
    }

    public func toggleResourceOverlayHUD() {
        updateExperimentalSettings { $0.showResourceUsageOverlay.toggle() }
        showToast(experimentalSettings.showResourceUsageOverlay ? "WebKit Resource HUD ON" : "WebKit Resource HUD OFF")
    }

    public func toggleCompositingBordersHUD() {
        updateExperimentalSettings { $0.showCompositingBorders.toggle() }
        showToast(experimentalSettings.showCompositingBorders ? "Compositing Borders HUD ON" : "Compositing Borders HUD OFF")
    }

    public func activeTabDiagnostics() -> WebKitTabDiagnostics? {
        guard let tabID = activeTab?.id, let managed = managedTabs[tabID] else { return nil }
        return managed.spiDiagnostics()
    }

    @discardableResult
    public func suspendAllBackgroundTabsSPI() async -> Int {
        guard experimentalSettings.masterSPIEnabled, !WebKitSPI.isSafeModeActive else {
            showToast("Private SPIs disabled or in Safe Mode")
            return 0
        }
        let currentID = activeTab?.id
        var suspended = 0
        for (tabID, managed) in managedTabs where tabID != currentID {
            let diag = managed.spiDiagnostics()
            if diag.isPlayingAudio { continue }
            if await WebKitSPI.suspendPage(managed.webView) {
                suspended += 1
            }
        }
        showToast(suspended > 0 ? "Suspended \(suspended) background page\(suspended == 1 ? "" : "s") via SPI" : "No background pages suspended")
        return suspended
    }

    // MARK: - Bitwarden Sync, Autofill & WebAuthn Passkey Bridge

    public var resolvedBitwardenCLIPath: String? {
        BitwardenBridge.resolveCLIPath(customPath: bitwardenSettings.cliPath)
    }

    public func refreshBitwardenKeychainState() {
        hasStoredBitwardenKeychainSession = BitwardenKeychain.hasSavedUnlockCredentials
    }

    public var matchingBitwardenItemsForActiveSite: [BitwardenVaultItem] {
        guard isBitwardenUnlocked else { return [] }
        return bitwardenItems.filter { $0.matchesHost(activeHost) }
    }

    public func matchingPasskeys(for request: WebAuthnGetRequest) -> [BitwardenFido2Credential] {
        let rp = request.rpId.lowercased()
        let allowSet = Set(request.allowCredentialIDs)
        var results: [BitwardenFido2Credential] = []
        for item in bitwardenItems {
            for cred in item.passkeys {
                let credRP = cred.rpId.lowercased()
                let rpMatch = (rp == credRP || rp.hasSuffix("." + credRP) || credRP.hasSuffix("." + rp))
                guard rpMatch else { continue }
                if !allowSet.isEmpty {
                    if allowSet.contains(cred.credentialIDBase64URL) || allowSet.contains(cred.credentialId) {
                        results.append(cred)
                    }
                } else {
                    results.append(cred)
                }
            }
        }
        return results
    }

    public func updateBitwardenSettings(_ mutate: (inout BitwardenSettings) -> Void) {
        mutate(&bitwardenSettings)
        if !bitwardenSettings.rememberSessionInKeychain {
            BitwardenKeychain.deleteAll()
            refreshBitwardenKeychainState()
        }
        for managed in managedTabs.values {
            managed.updateUserScripts(
                adBlockSettings: adBlockSettings,
                compiledAdBlock: compiledAdBlockRules,
                darkModeSettings: darkModeSettings,
                useOverlayScrollbars: appearanceSettings.useOverlayScrollbars,
                bitwardenSettings: bitwardenSettings
            )
        }
        scheduleSave()
    }

    public func refreshBitwardenStatus() async {
        guard let cli = resolvedBitwardenCLIPath else {
            bitwardenStatus = nil
            isBitwardenUnlocked = false
            return
        }
        do {
            let st = try await BitwardenBridge.status(cliPath: cli, session: bitwardenSessionToken)
            bitwardenStatus = st
            isBitwardenUnlocked = (st.status == "unlocked" && bitwardenSessionToken != nil)
            bitwardenErrorMessage = nil
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func configureBitwardenServer(_ url: String) async {
        updateBitwardenSettings { $0.serverURL = url }
        guard let cli = resolvedBitwardenCLIPath else { return }
        isBitwardenBusy = true
        defer { isBitwardenBusy = false }
        do {
            try await BitwardenBridge.configureServer(cliPath: cli, serverURL: url)
            await refreshBitwardenStatus()
            showToast("Updated Bitwarden server")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func unlockBitwarden(masterPassword: String) async {
        guard let cli = resolvedBitwardenCLIPath else {
            bitwardenErrorMessage = BitwardenError.cliNotFound.localizedDescription
            return
        }
        isBitwardenBusy = true
        bitwardenErrorMessage = nil
        defer { isBitwardenBusy = false }
        do {
            let session = try await BitwardenBridge.unlock(cliPath: cli, masterPassword: masterPassword)
            bitwardenSessionToken = session
            if bitwardenSettings.rememberSessionInKeychain {
                BitwardenKeychain.saveSession(session)
                BitwardenKeychain.saveMasterPassword(masterPassword)
                refreshBitwardenKeychainState()
            }
            try await BitwardenBridge.sync(cliPath: cli, session: session)
            bitwardenItems = try await BitwardenBridge.listLoginItems(cliPath: cli, session: session)
            isBitwardenUnlocked = true
            await refreshBitwardenStatus()
            showToast("Bitwarden unlocked (\(bitwardenItems.count) logins)")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func unlockBitwardenWithTouchID(reopenSiteControlOnPasswords: Bool = false) async {
        guard let cli = resolvedBitwardenCLIPath else {
            bitwardenErrorMessage = BitwardenError.cliNotFound.localizedDescription
            return
        }
        refreshBitwardenKeychainState()
        guard hasStoredBitwardenKeychainSession else {
            bitwardenErrorMessage = "初回のみマスターパスワードでアンロックすると、次回から Touch ID で開けます。"
            return
        }
        let shouldRestorePopover = reopenSiteControlOnPasswords || isSiteControlPresented
        let targetTab: SiteControlTab = reopenSiteControlOnPasswords ? .passwords : siteControlActiveTab

        // Explicitly close the SwiftUI popover BEFORE launching the system Touch ID dialog
        // so its `isPresented` state transitions cleanly `false -> true` when we restore it afterwards.
        if isSiteControlPresented {
            isSiteControlPresented = false
        }

        isBitwardenBusy = true
        bitwardenErrorMessage = nil
        defer { isBitwardenBusy = false }
        do {
            try await BitwardenKeychain.authenticateWithBiometrics(reason: "Unlock Bitwarden Vault in Arch")

            // 1. Try existing BW_SESSION first (fastest path)
            var activeSession: String?
            if let savedSession = BitwardenKeychain.loadSession(), !savedSession.isEmpty {
                let st = try? await BitwardenBridge.status(cliPath: cli, session: savedSession)
                if st?.status == "unlocked" {
                    activeSession = savedSession
                    bitwardenStatus = st
                }
            }

            // 2. If session expired or bw was locked, transparently re-unlock via Touch ID-protected master password
            if activeSession == nil, let savedMaster = BitwardenKeychain.loadMasterPassword(), !savedMaster.isEmpty {
                let refreshed = try await BitwardenBridge.unlock(cliPath: cli, masterPassword: savedMaster)
                BitwardenKeychain.saveSession(refreshed)
                refreshBitwardenKeychainState()
                activeSession = refreshed
            }

            guard let session = activeSession else {
                bitwardenErrorMessage = "保存済みセッションが無効になりました。マスターパスワードで一度アンロックしてください。"
                return
            }

            bitwardenSessionToken = session
            try await BitwardenBridge.sync(cliPath: cli, session: session)
            bitwardenItems = try await BitwardenBridge.listLoginItems(cliPath: cli, session: session)
            isBitwardenUnlocked = true
            await refreshBitwardenStatus()
            showToast("Bitwarden unlocked with Touch ID")

            // Restore the Site Control popover cleanly on the Passwords tab after Touch ID finishes.
            if shouldRestorePopover {
                siteControlActiveTab = targetTab
                isSiteControlPresented = false
                NSApp.activate(ignoringOtherApps: true)
                if let mainWindow = NSApp.windows.first(where: { $0.isVisible && !$0.isMiniaturized && !($0 is NSPanel) }) {
                    mainWindow.ignoresMouseEvents = false
                    mainWindow.makeKeyAndOrderFront(nil)
                }
                for _ in 0..<10 {
                    try? await Task.sleep(for: .milliseconds(70))
                    if NSApp.isActive { break }
                }
                if NSApp.isActive {
                    // Brief extra settle tick after activation so SwiftUI anchors NSPopover cleanly
                    try? await Task.sleep(for: .milliseconds(60))
                    isSiteControlPresented = true
                }
            }
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func syncBitwarden() async {
        guard let cli = resolvedBitwardenCLIPath, let session = bitwardenSessionToken else {
            bitwardenErrorMessage = BitwardenError.notUnlocked.localizedDescription
            return
        }
        isBitwardenBusy = true
        bitwardenErrorMessage = nil
        defer { isBitwardenBusy = false }
        do {
            try await BitwardenBridge.sync(cliPath: cli, session: session)
            bitwardenItems = try await BitwardenBridge.listLoginItems(cliPath: cli, session: session)
            await refreshBitwardenStatus()
            showToast("Synced Bitwarden (\(bitwardenItems.count) logins)")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    /// Locks the in-memory vault while keeping Touch ID quick-unlock credentials intact.
    public func lockBitwarden() async {
        bitwardenSessionToken = nil
        bitwardenItems = []
        isBitwardenUnlocked = false
        bitwardenErrorMessage = nil
        showToast("Bitwarden locked (Touch ID ready)")
    }

    /// Fully clears saved Touch ID Keychain credentials and locks the CLI vault.
    public func forgetBitwardenTouchIDCredentials() async {
        bitwardenSessionToken = nil
        bitwardenItems = []
        isBitwardenUnlocked = false
        bitwardenErrorMessage = nil
        BitwardenKeychain.deleteAll()
        refreshBitwardenKeychainState()
        if let cli = resolvedBitwardenCLIPath {
            await BitwardenBridge.lock(cliPath: cli)
            await refreshBitwardenStatus()
        }
        showToast("Cleared saved Bitwarden Touch ID credentials")
    }

    public func autofillBitwardenItem(_ item: BitwardenVaultItem) {
        guard let managed = activeManagedTab, let login = item.login else { return }
        managed.fillCredentials(username: login.username ?? "", password: login.password ?? "")
        showToast("Filled credentials for \(item.name)")
    }

    public func copyBitwardenUsername(for item: BitwardenVaultItem) {
        guard let username = item.login?.username, !username.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(username, forType: .string)
        showToast("Copied username")
    }

    public func copyBitwardenPassword(for item: BitwardenVaultItem) {
        guard let password = item.login?.password, !password.isEmpty else { return }
        SecureClipboard.copySecret(password, clearAfterSeconds: 20)
        showToast("Copied •••••••• (auto-clears in 20s)")
    }

    public func copyBitwardenTOTP(for item: BitwardenVaultItem) {
        guard let secret = item.login?.totp, let code = TOTPGenerator.generate(from: secret) else { return }
        SecureClipboard.copySecret(code.digits, clearAfterSeconds: 20)
        showToast("Copied TOTP •••••• (auto-clears in 20s)")
    }

    private func handleWebAuthnCreate(_ req: WebAuthnCreateRequest) {
        guard bitwardenSettings.isEnabled, bitwardenSettings.enablePasskeyBridge else {
            managedTabs[req.tabID]?.resolveWebAuthnRequest(requestId: req.id, resultJSON: #"{"fallback":true}"#)
            return
        }
        pendingWebAuthnPrompt = .create(req)
    }

    private func handleWebAuthnGet(_ req: WebAuthnGetRequest) {
        guard bitwardenSettings.isEnabled, bitwardenSettings.enablePasskeyBridge else {
            managedTabs[req.tabID]?.resolveWebAuthnRequest(requestId: req.id, resultJSON: #"{"fallback":true}"#)
            return
        }
        pendingWebAuthnPrompt = .get(req)
    }

    public func approveWebAuthnGet(credential: BitwardenFido2Credential) async {
        guard case .get(let req) = pendingWebAuthnPrompt else { return }
        do {
            if bitwardenSettings.requireTouchIDForPasskeys {
                try await BitwardenKeychain.authenticateWithBiometrics(
                    reason: "Sign in to \(req.rpId) with Bitwarden Passkey (\(credential.displayAccount))"
                )
            }
            let result = try WebAuthnBridge.signAssertion(for: req, credential: credential)
            pendingWebAuthnPrompt = nil
            managedTabs[req.tabID]?.resolveWebAuthnRequest(
                requestId: req.id,
                resultJSON: "{\"payload\":\(result.responsePayloadJSON)}"
            )
            showToast("Signed in with Bitwarden Passkey")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func approveWebAuthnCreate() async {
        guard case .create(let req) = pendingWebAuthnPrompt else { return }
        guard let cli = resolvedBitwardenCLIPath, let session = bitwardenSessionToken, isBitwardenUnlocked else {
            bitwardenErrorMessage = BitwardenError.notUnlocked.localizedDescription
            return
        }
        isBitwardenBusy = true
        bitwardenErrorMessage = nil
        defer { isBitwardenBusy = false }
        do {
            if bitwardenSettings.requireTouchIDForPasskeys {
                try await BitwardenKeychain.authenticateWithBiometrics(
                    reason: "Create and save Passkey for \(req.rpId) in Bitwarden"
                )
            }
            let reg = try WebAuthnBridge.createPasskey(for: req)
            let existing = bitwardenItems.first { item in
                item.matchesHost(req.rpId)
                    && (req.userName.isEmpty || (item.login?.username?.lowercased() == req.userName.lowercased()))
            }
            let savedItem = try await BitwardenBridge.savePasskey(
                cliPath: cli,
                session: session,
                credential: reg.bitwardenCredential,
                origin: req.origin,
                existingItem: existing
            )
            if let idx = bitwardenItems.firstIndex(where: { $0.id == savedItem.id }) {
                bitwardenItems[idx] = savedItem
            } else {
                bitwardenItems.insert(savedItem, at: 0)
            }
            pendingWebAuthnPrompt = nil
            managedTabs[req.tabID]?.resolveWebAuthnRequest(
                requestId: req.id,
                resultJSON: "{\"payload\":\(reg.responsePayloadJSON)}"
            )
            showToast("Saved new Passkey to Bitwarden")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
        }
    }

    public func fallbackWebAuthnToSystem() {
        guard let prompt = pendingWebAuthnPrompt else { return }
        pendingWebAuthnPrompt = nil
        managedTabs[prompt.tabID]?.resolveWebAuthnRequest(requestId: prompt.id, resultJSON: #"{"fallback":true}"#)
    }

    public func cancelWebAuthnPrompt() {
        guard let prompt = pendingWebAuthnPrompt else { return }
        pendingWebAuthnPrompt = nil
        managedTabs[prompt.tabID]?.resolveWebAuthnRequest(
            requestId: prompt.id,
            resultJSON: #"{"error":"The operation was cancelled by the user.","errorName":"NotAllowedError"}"#
        )
    }

    private func handleCredentialsSubmitted(url: String, host: String, title: String, username: String, password: String) {
        guard bitwardenSettings.isEnabled,
              bitwardenSettings.promptToSavePasswords,
              isBitwardenUnlocked else { return }

        // Skip prompt if exact host + username + password is already stored in Bitwarden
        let alreadySaved = bitwardenItems.contains { item in
            item.matchesHost(host)
                && (item.login?.password == password)
                && (username.isEmpty || item.login?.username?.lowercased() == username.lowercased())
        }
        guard !alreadySaved else { return }

        pendingSavePasswordPrompt = PendingSavePasswordPrompt(
            urlString: url,
            host: host,
            title: title,
            username: username,
            password: password
        )
    }

    public func confirmSavePasswordToBitwarden() async {
        guard let prompt = pendingSavePasswordPrompt,
              let cli = resolvedBitwardenCLIPath,
              let session = bitwardenSessionToken else {
            pendingSavePasswordPrompt = nil
            return
        }
        isBitwardenBusy = true
        defer { isBitwardenBusy = false }
        do {
            let item = try await BitwardenBridge.createPasswordItem(
                cliPath: cli,
                session: session,
                name: prompt.host,
                urlString: prompt.urlString,
                username: prompt.username,
                password: prompt.password
            )
            bitwardenItems.insert(item, at: 0)
            pendingSavePasswordPrompt = nil
            showToast("Saved login for \(prompt.host) to Bitwarden")
        } catch {
            bitwardenErrorMessage = error.localizedDescription
            showToast("Failed to save login to Bitwarden")
        }
    }

    public func dismissSavePasswordPrompt() {
        pendingSavePasswordPrompt = nil
    }

    // MARK: - Persistence

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let snapshot = PersistedBrowserState(
            spaces: spaces,
            activeSpaceID: activeSpaceID,
            isSidebarVisible: isSidebarVisible,
            sidebarWidth: Double(sidebarWidth),
            adBlockSettings: adBlockSettings,
            darkModeSettings: darkModeSettings,
            appearanceSettings: appearanceSettings,
            translationSettings: translationSettings,
            powerSettings: powerSettings,
            experimentalSettings: experimentalSettings,
            bitwardenSettings: bitwardenSettings,
            siteZoomLevels: siteZoomLevels
        )
        let url = stateFileURL
        let item = DispatchWorkItem {
            Self.saveState(snapshot, to: url)
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    public func saveImmediately() {
        let snapshot = PersistedBrowserState(
            spaces: spaces,
            activeSpaceID: activeSpaceID,
            isSidebarVisible: isSidebarVisible,
            sidebarWidth: Double(sidebarWidth),
            adBlockSettings: adBlockSettings,
            darkModeSettings: darkModeSettings,
            appearanceSettings: appearanceSettings,
            translationSettings: translationSettings,
            powerSettings: powerSettings,
            experimentalSettings: experimentalSettings,
            bitwardenSettings: bitwardenSettings,
            siteZoomLevels: siteZoomLevels
        )
        Self.saveState(snapshot, to: stateFileURL)
        Self.saveHistory(history, to: historyFileURL)
    }

    private func scheduleHistorySave() {
        historySaveWorkItem?.cancel()
        let snapshot = history
        let url = historyFileURL
        let item = DispatchWorkItem {
            Self.saveHistory(snapshot, to: url)
        }
        historySaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    private static func loadHistory(from url: URL) -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([HistoryEntry].self, from: data)) ?? []
    }

    private static func saveHistory(_ entries: [HistoryEntry], to url: URL) {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func defaultStateFileURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Arch", isDirectory: true)
            .appendingPathComponent("state.json")
    }

    private static func loadState(from url: URL) -> PersistedBrowserState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(PersistedBrowserState.self, from: data)
    }

    private static func saveState(_ state: PersistedBrowserState, to url: URL) {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func makeDefaultSpaces() -> [Space] {
        let mainFolder = TabFolder(name: "Main", isExpanded: false)
        let personalTabs = [
            BrowserTab(title: "YouTube", urlString: "https://www.youtube.com", isFavorite: true),
            BrowserTab(title: "GitHub", urlString: "https://github.com", isFavorite: true),
            BrowserTab(title: "Wikipedia", urlString: "https://www.wikipedia.org", isPinned: true),
            BrowserTab(title: "Apple Developer", urlString: "https://developer.apple.com", isPinned: true, folderID: mainFolder.id),
            BrowserTab(title: "Google", urlString: "https://www.google.com")
        ]
        let personal = Space(
            name: "Space 1",
            iconName: "sparkles",
            primaryColor: RGBAColor.presets[0].primary,
            secondaryColor: RGBAColor.presets[0].secondary,
            folders: [mainFolder],
            tabs: personalTabs,
            activeTabID: personalTabs.last?.id
        )

        let workTabs = [
            BrowserTab(title: "Swift.org", urlString: "https://www.swift.org", isPinned: true),
            BrowserTab(title: "WebKit", urlString: "https://webkit.org")
        ]
        let work = Space(
            name: "Work",
            iconName: "briefcase.fill",
            primaryColor: RGBAColor.presets[2].primary,
            secondaryColor: RGBAColor.presets[2].secondary,
            folders: [],
            tabs: workTabs,
            activeTabID: workTabs.last?.id
        )

        return [personal, work]
    }
}
