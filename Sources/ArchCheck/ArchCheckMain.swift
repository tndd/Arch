import AppKit
import ArchCore
import CoreGraphics
import CryptoKit
import Foundation
@preconcurrency import WebKit

@main
struct ArchCheck {
    static func main() async {
        var passed = 0
        var failed = 0

        func check(_ name: String, _ condition: @autoclosure () -> Bool) {
            if condition() {
                passed += 1
                print("  [PASS] \(name)")
            } else {
                failed += 1
                print("  [FAIL] \(name)")
            }
        }

        print("Running ArchCore verification...")

        // 1. URL Resolution
        check("Explicit https URL", URLResolver.resolve("https://apple.com")?.absoluteString == "https://apple.com")
        check("Domain auto-https", URLResolver.resolve("github.com/apple/swift")?.absoluteString == "https://github.com/apple/swift")
        check("Localhost auto-http", URLResolver.resolve("localhost:3000")?.absoluteString == "http://localhost:3000")
        check("IPv4 auto-http", URLResolver.resolve("127.0.0.1:8080/api")?.absoluteString == "http://127.0.0.1:8080/api")
        let searchURL = URLResolver.resolve("swift webkit browser")
        check("Search query fallback", searchURL?.host == "www.google.com" && searchURL?.path == "/search")
        check("Host normalization strips www", URLResolver.host(for: URL(string: "https://www.example.com/path")) == "example.com")

        // 2. AdBlock Rules & Custom Filters
        var adSettings = AdBlockSettings()
        adSettings.disabledDomains = ["example.com"]
        adSettings.customFilters = """
        ! Comment line
        ||custom-ad.test^
        ##.custom-banner
        news.test##.promo-box
        """
        let compiled = AdBlockEngine.buildRules(from: adSettings)
        check("AdBlock builds >50 rules", compiled.ruleCount > 50)
        check("AdBlock parses global cosmetic filter", compiled.cosmeticSelectors.contains(".custom-banner"))
        check("AdBlock parses domain cosmetic filter", compiled.domainCosmeticSelectors["news.test"]?.contains(".promo-box") == true)
        check("AdBlock parses ||domain^ custom rule", compiled.contentRuleListJSON.contains("custom-ad\\\\.test"))
        check("AdBlock encodes unless-domain whitelist", compiled.contentRuleListJSON.contains("*example.com"))
        check("AdBlock whitelist check active", adSettings.isActive(forHost: "other.com") == true)
        check("AdBlock whitelist check disabled", adSettings.isActive(forHost: "example.com") == false)

        // 3. Real WebKit WKContentRuleList compilation check (including YouTube specialized rules)
        let (ruleList, _) = await AdBlockEngine.compileContentRuleList(from: adSettings)
        check("WebKit WKContentRuleListStore compiles rules without error", ruleList != nil)

        let ytScript = AdBlockEngine.cosmeticUserScriptSource(settings: adSettings, compiled: compiled)
        check("AdBlock script includes YouTube json-prune & instant skip", ytScript.contains("adPlacements") && ytScript.contains("ytp-skip-ad-button"))
        check("YouTube AdBlocker avoids idle 120ms polling and uses MutationObserver", !ytScript.contains("setInterval(handleYouTubePlayerAd, 120)") && ytScript.contains("MutationObserver") && ytScript.contains("visibilitychange"))
        check("AdBlock avoids tripping YouTube anti-adblock network canaries", !compiled.contentRuleListJSON.contains("ctier=L") && !compiled.contentRuleListJSON.contains("log_event") && compiled.contentRuleListJSON.contains("*youtube.com"))
        check("YouTube AdBlocker avoids #player-ads honeypot and includes uBO anti-stall hooks", !compiled.contentRuleListJSON.contains("#player-ads") && ytScript.contains("onAbnormalityDetected") && ytScript.contains("onSnackbarMessage") && ytScript.contains("get_watch"))

        // 4. Dark Mode CSS & Per-Site Overrides
        var darkSettings = DarkModeSettings()
        darkSettings.global.isEnabled = true
        darkSettings.global.brightness = 110
        darkSettings.global.contrast = 95
        darkSettings.global.sepia = 15
        darkSettings.global.grayscale = 10
        darkSettings.global.customCSS = "a { color: #8ab4f8 !important; }"

        let css = DarkModeEngine.buildCSS(for: darkSettings.global)
        check("DarkMode CSS contains invert filter", css.contains("invert("))
        check("DarkMode CSS applies contrast slider", css.contains("contrast(0.95)"))
        check("DarkMode CSS applies sepia slider", css.contains("sepia(0.15)"))
        check("DarkMode CSS applies grayscale slider", css.contains("grayscale(0.10)"))
        check("DarkMode CSS appends custom CSS", css.contains("a { color: #8ab4f8 !important; }"))

        var override = darkSettings.global
        override.isEnabled = false
        darkSettings.siteOverrides["dark-native.example"] = override
        check("DarkMode site override disables site", darkSettings.effectiveConfig(forHost: "dark-native.example").isEnabled == false)
        check("DarkMode global stays active for other sites", darkSettings.effectiveConfig(forHost: "light.example").isEnabled == true)
        check("DarkMode disabled site emits empty CSS", DarkModeEngine.buildCSS(for: override).isEmpty)

        // 5. DRM Service Detection
        check("DRM detects Netflix", MediaCompatibility.detectDRMService(for: URL(string: "https://www.netflix.com/watch/123"))?.serviceName == "Netflix")
        check("DRM detects Amazon Prime Video path", MediaCompatibility.detectDRMService(for: URL(string: "https://www.amazon.co.jp/gp/video/detail/B001"))?.serviceName == "Amazon Prime Video")
        check("DRM ignores normal Amazon shopping", MediaCompatibility.detectDRMService(for: URL(string: "https://www.amazon.co.jp/dp/B001")) == nil)
        check("DRM ignores normal websites", MediaCompatibility.detectDRMService(for: URL(string: "https://github.com")) == nil)

        // 6. BrowserStore Spaces, Cmd+D Pinning, Folders, Sleep-on-close, and Persistence
        let storeOK = await MainActor.run { () -> Bool in
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-check-\(UUID().uuidString)", isDirectory: true)
            let tempURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: tempURL, enableWebKitCompilation: false)
            let initialCount = store.spaces.count
            let newSpace = store.createSpace(
                name: "Dev",
                iconName: "terminal.fill",
                primaryColor: RGBAColor.presets[1].primary,
                secondaryColor: RGBAColor.presets[1].secondary
            )
            let tab = store.openTab(url: URL(string: "https://swift.org")!)
            // Cmd+D pin
            store.togglePinActiveTab()
            let pinnedOK = store.activeSpace.topLevelPinnedTabs.contains(where: { $0.id == tab.id && $0.pinnedURLString == "https://swift.org" })

            // Folder creation & moving tab into folder
            let folder = store.createFolder(name: "AI")
            let subFolder = store.createFolder(name: "Models", parentFolderID: folder.id)
            store.moveTab(tab.id, toFolderID: subFolder.id)
            let movedIntoSubfolder = store.activeSpace.tabs(inFolder: subFolder.id).contains(where: { $0.id == tab.id })

            // Cmd+W on pinned tab should keep tab in sidebar (sleep, not delete)
            store.closeActiveTab()
            let keptInSidebarAfterClose = store.activeSpace.tabs.contains(where: { $0.id == tab.id })

            // Deleting subfolder lifts tab to parent folder
            store.deleteFolder(id: subFolder.id)
            let liftedToParent = store.activeSpace.tabs(inFolder: folder.id).contains(where: { $0.id == tab.id })

            // History recording & persistence
            store.recordHistory(title: "Swift.org", urlString: "https://swift.org")
            store.recordHistory(title: "YouTube", urlString: "https://www.youtube.com/watch?v=123")
            let historyRecorded = store.history.count == 2 && store.history.first?.title == "YouTube"

            // Appearance settings & per-site zoom persistence
            store.updateAppearance {
                $0.sidebarFontSize = 15.0
                $0.uiScale = 1.15
                $0.favoriteColumns = 3
            }
            let zoomTab = store.openTab(url: URL(string: "https://example.org")!)
            store.selectTab(zoomTab.id)
            store.zoomInActiveTab()
            let zoomedIn = abs(store.activePageZoom - 1.1) < 0.001

            // Drag-and-drop reordering across Favorites, Folders, and Today
            let fav1 = store.openTab(url: URL(string: "https://a.example")!, isFavorite: true)
            let fav2 = store.openTab(url: URL(string: "https://b.example")!, isFavorite: true)
            store.reorderOrMoveTab(fav1.id, onto: fav2.id)
            let favOrder = store.activeSpace.favoriteTabs.map(\.id)
            let favReordered = favOrder == [fav2.id, fav1.id]

            let folderA = store.createFolder(name: "FolderA")
            let folderB = store.createFolder(name: "FolderB")
            store.reorderFolder(folderA.id, onto: folderB.id)
            let rootFolderNames = store.activeSpace.childFolders(of: nil).map(\.name)
            let folderReordered = (rootFolderNames.firstIndex(of: "FolderB") ?? 99) < (rootFolderNames.firstIndex(of: "FolderA") ?? 0)

            // Promote Today tab into Favorite via drop onto fav2
            let todayTab = store.openTab(url: URL(string: "https://c.example")!)
            store.reorderOrMoveTab(todayTab.id, onto: fav2.id)
            let promotedToFavorite = store.activeSpace.favoriteTabs.contains(where: { $0.id == todayTab.id })

            // Persist custom sidebar width
            store.setSidebarWidth(292)

            // Space archiving & restoration
            let archiveTarget = store.createSpace(
                name: "ArchiveMe",
                iconName: "book.fill",
                primaryColor: RGBAColor.presets[0].primary,
                secondaryColor: RGBAColor.presets[0].secondary
            )
            store.archiveSpace(archiveTarget.id)
            let archivedOK = store.archivedSpaces.contains(where: { $0.id == archiveTarget.id })
                && !store.activeSpaces.contains(where: { $0.id == archiveTarget.id })
            store.unarchiveSpace(archiveTarget.id, activate: false)
            let unarchivedOK = store.activeSpaces.contains(where: { $0.id == archiveTarget.id })
                && !store.archivedSpaces.contains(where: { $0.id == archiveTarget.id })
            // Keep one archived space for persistence verification, then restore active space to newSpace
            store.archiveSpace(archiveTarget.id)
            store.selectSpace(newSpace.id)

            store.saveImmediately()

            let reloaded = BrowserStore(stateFileURL: tempURL, enableWebKitCompilation: false)
            return initialCount >= 2
                && pinnedOK
                && movedIntoSubfolder
                && keptInSidebarAfterClose
                && liftedToParent
                && historyRecorded
                && zoomedIn
                && favReordered
                && folderReordered
                && promotedToFavorite
                && archivedOK
                && unarchivedOK
                && reloaded.spaces.count == initialCount + 2
                && reloaded.archivedSpaces.contains(where: { $0.name == "ArchiveMe" })
                && reloaded.activeSpaceID == newSpace.id
                && reloaded.activeSpace.folders.contains(where: { $0.name == "AI" })
                && reloaded.activeSpace.tabs(inFolder: folder.id).first?.urlString == "https://swift.org"
                && reloaded.history.count == 2
                && reloaded.appearanceSettings.sidebarFontSize == 15.0
                && reloaded.appearanceSettings.uiScale == 1.15
                && reloaded.appearanceSettings.favoriteColumns == 3
                && abs(reloaded.effectivePageZoom(forHost: "example.org") - 1.1) < 0.001
                && abs(reloaded.sidebarWidth - 292) < 0.1
        }
        check("BrowserStore Cmd+D Pin, Folders, Drag Reorder, History, Zoom, Appearance, and Persistence", storeOK)

        // 7. Favicon HTML <link rel="icon"> discovery & alpha-preserving monochrome tinting
        let sampleHTML = """
        <html><head>
          <link rel="icon" type="image/png" href="/legacy.png">
          <link rel="icon" type="image/svg+xml" media="(prefers-color-scheme: light)" href="/favicon-light.svg">
          <link rel="icon" type="image/svg+xml" media="(prefers-color-scheme: dark)" href="/favicon-dark.svg">
        </head></html>
        """
        let darkCandidates = FaviconImageProcessor.extractIconURLs(
            fromHTML: sampleHTML,
            baseURL: URL(string: "https://github.com")!,
            isDarkBackground: true
        )
        check("Favicon HTML extractor prioritizes dark SVG icon", darkCandidates.first?.absoluteString == "https://github.com/favicon-dark.svg")

        let faviconOK: Bool = {
            // Transparent canvas with dark monochrome circle (like GitHub's favicon.svg)
            let size = NSSize(width: 64, height: 64)
            let img = NSImage(size: size)
            img.lockFocus()
            NSColor.clear.setFill()
            NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
            NSColor(srgbRed: 0.14, green: 0.16, blue: 0.18, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: NSRect(x: 16, y: 16, width: 32, height: 32)).fill()
            img.unlockFocus()

            let adapted = FaviconImageProcessor.adapt(img, isDarkBackground: true)
            var rect = CGRect(x: 0, y: 0, width: 64, height: 64)
            guard let cg = adapted.cgImage(forProposedRect: &rect, context: nil, hints: nil),
                  let data = cg.dataProvider?.data as Data? else {
                return false
            }
            let bytesPerRow = cg.bytesPerRow
            let cornerAlpha = data[3]
            let centerOffset = 32 * bytesPerRow + 32 * 4
            let centerR = data[centerOffset]
            let centerA = data[centerOffset + 3]
            return cornerAlpha < 10 && centerR > 230 && centerA > 230
        }()
        check("FaviconImageProcessor cleanly tints transparent dark monochrome icon to white", faviconOK)

        // 8. Legacy AppearanceSettings (120% scale) migrates cleanly to new 100% baseline + 15pt font
        let legacyJSON = #"{"sidebarFontSize":14.0,"uiScale":1.2,"favoriteColumns":2,"bezelThickness":6.0}"#
        let migratedAppearance = try? JSONDecoder().decode(AppearanceSettings.self, from: Data(legacyJSON.utf8))
        check(
            "AppearanceSettings migrates legacy 120% scale to new 100% baseline and 15pt default",
            migratedAppearance?.uiScale == 1.0 && migratedAppearance?.sidebarFontSize == 15.0
        )

        // 9. OverlayScrollbarEngine generates floating Shadow DOM scrollbar & cleanup script
        let enabledSB = OverlayScrollbarEngine.scriptSource(isEnabled: true)
        let disabledSB = OverlayScrollbarEngine.scriptSource(isEnabled: false)
        check(
            "OverlayScrollbarEngine emits Shadow DOM overlay and cleanup scripts",
            enabledSB.contains("attachShadow") && enabledSB.contains("scrollbar-width: none") && disabledSB.contains("remove()")
        )

        // 10. On-device language detection & DOM translation patch generation
        let enDetected = PageTranslationEngine.detectLanguageCode(from: [
            ExtractedTextSegment(id: "0", text: "Welcome to the Swift programming language documentation for macOS.")
        ])
        let jaDetected = PageTranslationEngine.detectLanguageCode(from: [
            ExtractedTextSegment(id: "0", text: "これはmacOS向けのネイティブブラウザアプリケーションです。")
        ])
        let patchJS = PageTranslationEngine.applyTranslationsJS([(id: "0", translated: "こんにちは")])
        check(
            "PageTranslationEngine detects languages locally and builds DOM patch JS",
            enDetected == "en" && jaDetected == "ja" && patchJS.contains("こんにちは")
        )

        var trSettings = TranslationSettings(targetLanguage: "ja", behavior: .prompt)
        trSettings.setRule(.alwaysTranslate, forHost: "news.ycombinator.com")
        trSettings.setRule(.neverTranslate, forHost: "github.com")
        check(
            "TranslationSettings enforces per-site Always/Never overrides over default behavior",
            trSettings.effectiveBehavior(forHost: "news.ycombinator.com") == .autoTranslate
                && trSettings.effectiveBehavior(forHost: "github.com") == .off
                && trSettings.effectiveBehavior(forHost: "example.com") == .prompt
        )

        // 11. PowerSettings persistence & idle background tab auto-sleep
        let powerOK = await Task { @MainActor () async -> Bool in
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-power-\(UUID().uuidString)", isDirectory: true)
            let tempURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: tempURL, enableWebKitCompilation: false)
            store.updatePowerSettings {
                $0.autoSleepIdleTabs = true
                $0.idleSleepMinutes = 10
                $0.pauseMediaInBackgroundTabs = true
                $0.sleepHiddenSpacesOnSwitch = true
            }

            let tab1 = store.openTab(url: URL(string: "https://example.com")!)
            _ = store.ensureManagedTab(for: tab1, in: store.activeSpace)
            let tab2 = store.openTab(url: URL(string: "https://swift.org")!)
            _ = store.ensureManagedTab(for: tab2, in: store.activeSpace)
            store.selectTab(tab2.id)

            // Backdate tab1 so it exceeds the 10-minute idle threshold while tab2 stays active
            let sIdx = store.activeSpaceIndex
            if let t1Idx = store.spaces[sIdx].tabs.firstIndex(where: { $0.id == tab1.id }) {
                store.spaces[sIdx].tabs[t1Idx].lastAccessedAt = Date().addingTimeInterval(-15 * 60)
            }

            let slept = await store.sleepIdleBackgroundTabs(now: Date(), respectPlayingMedia: false)
            let tab1Slept = !store.isTabLoaded(tab1.id)
            let tab2Kept = store.isTabLoaded(tab2.id)

            store.saveImmediately()
            let reloaded = BrowserStore(stateFileURL: tempURL, enableWebKitCompilation: false)
            return slept == 1
                && tab1Slept
                && tab2Kept
                && reloaded.powerSettings.idleSleepMinutes == 10
                && reloaded.powerSettings.pauseMediaInBackgroundTabs == true
                && reloaded.powerSettings.sleepHiddenSpacesOnSwitch == true
        }.value
        check("PowerSettings persists and auto-sleeps idle background tabs without affecting active tab", powerOK)

        // 12. Phase A rendering pipeline checks: opaque WebView/host layer, hardware cornerCurve, Equatable container, folder icon cache
        let pipelineOK = await MainActor.run { () -> Bool in
            let host = OpaqueWebHostNSView(cornerRadius: 8)
            let hostOpaque = host.isOpaque
                && host.layer?.isOpaque == true
                && host.layer?.cornerRadius == 8
                && host.layer?.cornerCurve == .continuous
                && host.layer?.masksToBounds == true

            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-phase-a-\(UUID().uuidString)", isDirectory: true)
            let tempURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: tempURL, enableWebKitCompilation: false)
            let tab = store.openTab(url: URL(string: "https://example.com")!)
            let managed = store.ensureManagedTab(for: tab, in: store.activeSpace)
            let webViewOpaque = managed.webView.isOpaque

            let c1 = WebViewContainer(managedTab: managed, cornerRadius: 8)
            let c2 = WebViewContainer(managedTab: managed, cornerRadius: 8)
            let c3 = WebViewContainer(managedTab: managed, cornerRadius: 0)
            let equatableOK = (c1 == c2) && (c1 != c3)

            let img1 = ArcFolderIconCache.shared.image(isOpen: false, size: 20)
            let img2 = ArcFolderIconCache.shared.image(isOpen: false, size: 20)
            let cacheOK = (img1 === img2) && img1.size.width == 20

            return hostOpaque && webViewOpaque && equatableOK && cacheOK
        }
        check("Phase A rendering pipeline: opaque WebView + CALayer continuous corners + Equatable container + cached folder icon", pipelineOK)

        // 13. Phase B isolated WebKitSPI runtime probe, Crash-Loop Safe Mode watchdog, and ExperimentalEngineSettings persistence
        let (coreSPIsPresent, safeModeOK, spiSettingsOK) = await MainActor.run { () -> (Bool, Bool, Bool) in
            let probe = WebKitSPI.probeAllCapabilities()
            let availableSymbols = Set(probe.filter(\.isAvailable).map(\.symbol))
            let coreSPIsPresent = availableSymbols.contains("_setHiddenPageDOMTimerThrottlingAutoIncreases:")
                && availableSymbols.contains("_suspendPage:")
                && availableSymbols.contains("_resumePage:")
                && availableSymbols.contains("_pauseAllAnimationsWithCompletionHandler:")
                && availableSymbols.contains("ShouldTakeNearSuspendedAssertions")
                && availableSymbols.contains("ForceWebGLUsesLowPower")
                && availableSymbols.contains("_setResourceUsageOverlayVisible:")
                && availableSymbols.contains("_setCompositingBordersVisible:")

            // Verify Crash-Loop Safe Mode watchdog triggers after 2 consecutive incomplete launches and clears on reset
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-phase-b-\(UUID().uuidString)", isDirectory: true)
            let sentinelURL = tempDir.appendingPathComponent("spi_boot_sentinel.json")
            let stateURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let guardObj = SPISafeModeGuard.shared
            guardObj.beginLaunchSession(sentinelURL: sentinelURL, forceSafeMode: false, stabilityDelaySeconds: 0, crashThreshold: 2)
            let boot1Normal = !guardObj.isSafeModeActive
            guardObj.beginLaunchSession(sentinelURL: sentinelURL, forceSafeMode: false, stabilityDelaySeconds: 0, crashThreshold: 2)
            let boot2Normal = !guardObj.isSafeModeActive
            guardObj.beginLaunchSession(sentinelURL: sentinelURL, forceSafeMode: false, stabilityDelaySeconds: 0, crashThreshold: 2)
            let boot3SafeMode = guardObj.isSafeModeActive
            guardObj.resetSafeMode()
            let clearedOK = !guardObj.isSafeModeActive

            // Verify ExperimentalEngineSettings persistence & live application to WKWebView
            let store = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            store.updateExperimentalSettings {
                $0.inactiveSchedulingPolicy = .throttle
                $0.enableDeepPageSuspend = true
                $0.prefer60FPS = false
                $0.showResourceUsageOverlay = true
            }
            let tab = store.openTab(url: URL(string: "https://example.com")!)
            let managed = store.ensureManagedTab(for: tab, in: store.activeSpace)
            let diag = managed.spiDiagnostics()
            let prefApplied = managed.webView.configuration.preferences.inactiveSchedulingPolicy == .throttle

            store.saveImmediately()
            let reloaded = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            let persistedOK = reloaded.experimentalSettings.inactiveSchedulingPolicy == .throttle
                && reloaded.experimentalSettings.enableDeepPageSuspend == true
                && reloaded.experimentalSettings.prefer60FPS == false
                && reloaded.experimentalSettings.showResourceUsageOverlay == true

            return (
                coreSPIsPresent,
                boot1Normal && boot2Normal && boot3SafeMode && clearedOK,
                prefApplied && persistedOK && diag.webProcessPID >= 0
            )
        }
        check("Phase B WebKitSPI runtime probe detects all core macOS 15 SPIs & _WKFeatures", coreSPIsPresent)
        check("Phase B Crash-Loop Safe Mode watchdog engages after 2 incomplete boots and resets cleanly", safeModeOK)
        check("Phase B ExperimentalEngineSettings applies to WKWebView and persists cleanly", spiSettingsOK)

        // 14. Bitwarden Passkey WebAuthn P-256 create + assertion signature verification & RFC 6238 TOTP
        let (webAuthnOK, totpOK, bwModelOK) = { () -> (Bool, Bool, Bool) in
            let createReq = WebAuthnCreateRequest(
                id: "req-create-1",
                tabID: UUID(),
                origin: "https://github.com",
                rpId: "github.com",
                rpName: "GitHub",
                challengeBase64URL: Data("test-challenge-create".utf8).base64URLEncodedString(),
                userIdBase64URL: Data("user-123".utf8).base64URLEncodedString(),
                userName: "tau@example.com",
                userDisplayName: "Tau"
            )
            let webAuthnPassed: Bool = {
                guard let reg = try? WebAuthnBridge.createPasskey(for: createReq) else { return false }
                let getReq = WebAuthnGetRequest(
                    id: "req-get-1",
                    tabID: createReq.tabID,
                    origin: "https://github.com",
                    rpId: "github.com",
                    challengeBase64URL: Data("test-challenge-get".utf8).base64URLEncodedString(),
                    allowCredentialIDs: [reg.credentialIDBase64URL]
                )
                guard let assertion = try? WebAuthnBridge.signAssertion(for: getReq, credential: reg.bitwardenCredential),
                      let payloadData = assertion.responsePayloadJSON.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
                      let resp = json["response"] as? [String: Any],
                      let sigB64 = resp["signature"] as? String,
                      let authB64 = resp["authenticatorData"] as? String,
                      let clientB64 = resp["clientDataJSON"] as? String,
                      let sigData = Data(base64URLEncoded: sigB64),
                      let authData = Data(base64URLEncoded: authB64),
                      let clientData = Data(base64URLEncoded: clientB64),
                      let pkcs8 = Data(base64URLEncoded: reg.bitwardenCredential.keyValue),
                      let privKey = try? CryptoKit.P256.Signing.PrivateKey(derRepresentation: pkcs8),
                      let ecdsaSig = try? CryptoKit.P256.Signing.ECDSASignature(derRepresentation: sigData) else {
                    return false
                }
                var signedBlob = authData
                signedBlob.append(Data(CryptoKit.SHA256.hash(data: clientData)))
                return privKey.publicKey.isValidSignature(ecdsaSig, for: signedBlob)
                    && reg.bitwardenCredential.rpId == "github.com"
                    && reg.bitwardenCredential.keyCurve == "P-256"
            }()

            // RFC 6238 official SHA-1 test vector: secret "12345678901234567890" (Base32 GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ) at t=59 => 287082 (6 digits)
            let totpCode = TOTPGenerator.generate(
                from: "otpauth://totp/Test?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&digits=6&period=30",
                now: Date(timeIntervalSince1970: 59)
            )
            let totpPassed = (totpCode?.digits == "287082")

            let item = BitwardenVaultItem(
                id: "item-1",
                name: "GitHub",
                login: BitwardenLogin(uris: [BitwardenURI(uri: "https://github.com/login")], username: "tau")
            )
            let matchPassed = item.matchesHost("github.com")
                && item.matchesHost("gist.github.com")
                && !item.matchesHost("gitlab.com")

            return (webAuthnPassed, totpPassed, matchPassed)
        }()
        check("WebAuthnBridge generates valid Bitwarden PKCS#8 P-256 Passkey & cryptographically verifiable assertion", webAuthnOK)
        check("TOTPGenerator matches RFC 6238 test vector", totpOK)
        check("BitwardenVaultItem domain & subdomain host matching works accurately", bwModelOK)

        // 15. SecureClipboard concealed & transient pasteboard markers + key.fill SF Symbol validity
        let clipboardOK = await MainActor.run { () -> Bool in
            let pb = NSPasteboard.general
            let prev = pb.string(forType: .string)
            SecureClipboard.copySecret("test-secret-xyz", clearAfterSeconds: 0)
            let types = pb.types ?? []
            let hasConcealed = types.contains(SecureClipboard.concealedType)
            let hasTransient = types.contains(SecureClipboard.transientType)
            let readBack = pb.string(forType: .string) == "test-secret-xyz"
            pb.clearContents()
            if let prev { pb.setString(prev, forType: .string) }
            let keyIconExists = NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil) != nil
            return hasConcealed && hasTransient && readBack && keyIconExists
        }
        check("SecureClipboard sets ConcealedType/TransientType pasteboard flags and key.fill SF Symbol exists", clipboardOK)

        // 16. DarkModeActivation Auto (Follow System) CSS generation & legacy JSON migration
        let darkAutoOK: Bool = {
            let autoCfg = DarkModeSiteConfig(activation: .auto, strategy: .dynamic)
            let autoCSS = DarkModeEngine.buildCSS(for: autoCfg)
            let hasMediaQuery = autoCSS.contains("@media (prefers-color-scheme: dark)")
            let activeDark = autoCfg.isActive(systemIsDark: true) == true
            let inactiveLight = autoCfg.isActive(systemIsDark: false) == false

            let legacyJSON = #"{"isEnabled":true,"strategy":"Dynamic","brightness":95,"contrast":105,"sepia":0,"grayscale":0,"customCSS":""}"#
            let migrated = try? JSONDecoder().decode(DarkModeSiteConfig.self, from: Data(legacyJSON.utf8))
            let migratedOK = migrated?.activation == .on && migrated?.brightness == 95

            return hasMediaQuery && activeDark && inactiveLight && migratedOK
        }()
        check("DarkModeActivation.auto wraps CSS in prefers-color-scheme:dark and migrates legacy JSON", darkAutoOK)

        // 17. Space collapsible Pinned section persistence & orderedVisibleTabs filtering
        let spaceCollapseOK = await MainActor.run { () -> Bool in
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-collapse-\(UUID().uuidString)", isDirectory: true)
            let stateURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            let pinnedTab = store.openTab(url: URL(string: "https://apple.com")!, isPinned: true)
            let todayTab = store.openTab(url: URL(string: "https://example.com")!, isPinned: false)
            let visibleBefore = store.activeSpace.orderedVisibleTabs.map(\.id)
            store.toggleActiveSpacePinnedCollapsed()
            let visibleAfter = store.activeSpace.orderedVisibleTabs.map(\.id)
            store.saveImmediately()
            let reloaded = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            return visibleBefore.contains(pinnedTab.id)
                && !visibleAfter.contains(pinnedTab.id)
                && visibleAfter.contains(todayTab.id)
                && reloaded.activeSpace.isPinnedSectionCollapsed == true
        }
        check("Space.isPinnedSectionCollapsed hides pinned tabs from orderedVisibleTabs and persists", spaceCollapseOK)

        // 18. Isolated WKContentWorld.defaultClient stealth check & suspended WKWebView reload safety
        let (stealthOK, suspendedReloadOK) = await Task { @MainActor () -> (Bool, Bool) in
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-stealth-\(UUID().uuidString)", isDirectory: true)
            let stateURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            let tab = BrowserTab(title: "Stealth Test", urlString: "")
            store.spaces[store.activeSpaceIndex].tabs.append(tab)
            let managed = store.ensureManagedTab(for: tab, in: store.activeSpace)
            var didFinish = false
            managed.onDidFinishLoad = { _, _ in didFinish = true }
            managed.webView.loadHTMLString("<html><body><input type='email'><input type='password'></body></html>", baseURL: URL(string: "https://accounts.google.com"))
            let deadline = Date().addingTimeInterval(2.0)
            while !didFinish && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(50))
            }

            let pageProbe = try? await managed.evaluateJSInPageWorld(
                "JSON.stringify({ webkit: typeof window.webkit, archGlobals: Object.keys(window).filter(k => k.startsWith('__arch')).length, customUA: navigator.userAgent })"
            )
            let stealth = (pageProbe?.contains("\"webkit\":\"undefined\"") == true)
                && (pageProbe?.contains("\"archGlobals\":0") == true)
                && (pageProbe?.contains("Safari/605.1.15") == true)
                && (managed.webView.customUserAgent ?? "").isEmpty
            if !stealth {
                print("    [DEBUG] pageProbe = \(pageProbe ?? "nil")")
            }

            // Suspend page and ensure ManagedWebTab.reload() resumes cleanly instead of throwing NSInternalInconsistencyException
            let didSuspend = await WebKitSPI.suspendPage(managed.webView)
            managed.reload()
            try? await Task.sleep(for: .milliseconds(250))
            let resumed = !WebKitSPI.isPageSuspended(managed.webView)
            return (stealth, didSuspend && resumed)
        }.value
        check("ManagedWebTab hides window.webkit & __arch* globals from .page world with native Safari UA", stealthOK)
        check("ManagedWebTab.reload() safely resumes a suspended WKWebView instead of crashing", suspendedReloadOK)

        // 19. Favicon dominant accent color extraction (YouTube-style red vs monochrome nil) & login form presence detection
        let (accentColorOK, loginDetectOK) = await Task { @MainActor () -> (Bool, Bool) in
            // Build a 32x32 red tile (YouTube-like) and a 32x32 monochrome dark glyph
            func makeTestImage(color: NSColor) -> NSImage {
                let img = NSImage(size: NSSize(width: 32, height: 32))
                img.lockFocus()
                NSColor.clear.setFill()
                NSRect(x: 0, y: 0, width: 32, height: 32).fill()
                color.setFill()
                NSBezierPath(roundedRect: NSRect(x: 6, y: 8, width: 20, height: 16), xRadius: 4, yRadius: 4).fill()
                img.unlockFocus()
                return img
            }
            let redAccent = FaviconImageProcessor.dominantAccentColor(
                from: makeTestImage(color: NSColor(srgbRed: 1.0, green: 0.05, blue: 0.05, alpha: 1.0)),
                isDarkBackground: true
            )
            let monoAccent = FaviconImageProcessor.dominantAccentColor(
                from: makeTestImage(color: NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1.0)),
                isDarkBackground: true
            )
            let accentOK = (redAccent != nil) && (monoAccent == nil)

            // Verify contextual login-input detection in WKContentWorld.defaultClient
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("arch-login-detect-\(UUID().uuidString)", isDirectory: true)
            let stateURL = tempDir.appendingPathComponent("state.json")
            defer { try? FileManager.default.removeItem(at: tempDir) }

            let store = BrowserStore(stateFileURL: stateURL, enableWebKitCompilation: false)
            let tab = BrowserTab(title: "Login Test", urlString: "")
            store.spaces[store.activeSpaceIndex].tabs.append(tab)
            let managed = store.ensureManagedTab(for: tab, in: store.activeSpace)
            managed.webView.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
            managed.webView.loadHTMLString(
                "<html><body><form><input type='email' autocomplete='username' style='width:200px;height:30px'><input type='password' style='width:200px;height:30px'></form></body></html>",
                baseURL: URL(string: "https://example.com/login")
            )
            let deadline = Date().addingTimeInterval(2.5)
            while !managed.runtime.hasLoginInput && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(50))
            }
            let detectedLogin = managed.runtime.hasLoginInput

            // Navigate to a non-login page and verify hasLoginInput resets to false
            managed.webView.loadHTMLString(
                "<html><body><h1>Article</h1><p>Just reading news.</p></body></html>",
                baseURL: URL(string: "https://example.com/article")
            )
            let deadline2 = Date().addingTimeInterval(1.5)
            while managed.runtime.hasLoginInput && Date() < deadline2 {
                try? await Task.sleep(for: .milliseconds(50))
            }
            let clearedOnArticle = !managed.runtime.hasLoginInput

            return (accentOK, detectedLogin && clearedOnArticle)
        }.value
        check("FaviconImageProcessor extracts dominant accent color for colorful icons and returns nil for monochrome", accentColorOK)
        check("ManagedWebTab detects login/password inputs dynamically for contextual URL bar Key icon", loginDetectOK)

        print("Summary: \(passed) passed, \(failed) failed")
        if failed > 0 {
            Foundation.exit(1)
        }
    }
}
