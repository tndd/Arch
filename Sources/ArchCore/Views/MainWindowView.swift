import SwiftUI
@preconcurrency import Translation

public struct MainWindowView: View {
    @Bindable public var store: BrowserStore

    public init(store: BrowserStore) {
        self.store = store
    }

    private var activeRuntime: TabRuntimeState? {
        guard let tab = store.activeTab else { return nil }
        return store.runtimeState(for: tab.id)
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            // Arc-style Space theme gradient background frame
            LinearGradient(
                colors: [
                    store.activeSpace.primaryColor.color,
                    store.activeSpace.secondaryColor.color
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                WindowDragRegionView()
                    .frame(height: max(10, CGFloat(store.appearanceSettings.bezelThickness)))
                    .ignoresSafeArea(.container, edges: .top)
            }

            HStack(spacing: 0) {
                if store.isSidebarVisible {
                    SidebarView(store: store)
                        .transition(.move(edge: .leading).combined(with: .opacity))

                    // Native AppKit resize divider (mouseDownCanMoveWindow = false)
                    SidebarResizeHandleView(
                        width: Binding(
                            get: { store.sidebarWidth },
                            set: { store.setSidebarWidth($0) }
                        ),
                        minWidth: 180,
                        maxWidth: 380
                    )
                    .frame(width: 6)
                }

                // Web content canvas with Arc's ultra-thin bezel (6pt top/right/bottom)
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        if let drm = store.activeDRMService {
                            drmNoticeBanner(for: drm)
                        }

                        if store.activeTabTranslationStatus != .idle {
                            translationBanner(for: store.activeTabTranslationStatus)
                        }

                        if let managed = store.activeManagedTab {
                            WebViewContainer(managedTab: managed)
                        } else {
                            emptyCanvasView
                        }
                    }

                    // Slim top progress bar
                    if let runtime = activeRuntime, runtime.isLoading {
                        GeometryReader { geo in
                            Rectangle()
                                .fill(Color.accentColor)
                                .frame(width: geo.size.width * max(0.08, runtime.estimatedProgress), height: 2)
                                .animation(.easeOut(duration: 0.15), value: runtime.estimatedProgress)
                        }
                        .frame(height: 2)
                    }

                    // Floating sidebar reveal button when sidebar is collapsed
                    if !store.isSidebarVisible {
                        HStack {
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    store.toggleSidebar()
                                }
                            } label: {
                                Image(systemName: "sidebar.left")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(6)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 28)
                            .padding(.leading, 10)
                            .help("Show Sidebar (⌘S)")

                            Spacer()
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.20), radius: 6, y: 1)
                .padding(.top, CGFloat(store.appearanceSettings.bezelThickness))
                .padding(.bottom, CGFloat(store.appearanceSettings.bezelThickness))
                .padding(.trailing, CGFloat(store.appearanceSettings.bezelThickness))
                .padding(.leading, store.isSidebarVisible ? 0 : CGFloat(store.appearanceSettings.bezelThickness))
            }
            .ignoresSafeArea(.container, edges: .top)

            // Arc-style History slide-out drawer from the left edge
            if store.isHistoryDrawerPresented {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.24)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                store.isHistoryDrawerPresented = false
                            }
                        }

                    HistoryDrawerView(store: store)
                        .ignoresSafeArea(.container, edges: .top)
                        .transition(.move(edge: .leading))
                }
                .zIndex(15)
            }

            if store.isCommandBarPresented {
                CommandBarView(store: store)
                    .transition(.opacity)
                    .zIndex(20)
            }

            if let toast = store.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThickMaterial, in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                        .padding(.bottom, 22)
                }
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
                .zIndex(30)
            }
        }
        .background(WindowChromeConfigurator())
        .sheet(isPresented: $store.isSpaceEditorPresented) {
            SpaceEditorSheet(store: store)
        }
        .sheet(isPresented: $store.isFolderEditorPresented) {
            FolderEditorSheet(store: store)
        }
        .translationTask(store.translationConfiguration) { session in
            await store.runPendingTranslation(using: session)
        }
        .frame(minWidth: 860, minHeight: 580)
        .animation(.easeInOut(duration: 0.18), value: store.isHistoryDrawerPresented)
        .animation(.easeInOut(duration: 0.16), value: store.isCommandBarPresented)
        .animation(.easeInOut(duration: 0.18), value: store.toastMessage)
    }

    private func translationBanner(for status: PageTranslationStatus) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "translate")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.blue)

            switch status {
            case .idle:
                EmptyView()
            case .extracting:
                ProgressView()
                    .controlSize(.mini)
                Text("Analyzing page text for local translation…")
                    .font(.system(size: 11.5))
            case .translating(let completed, let total, let src, let dst):
                ProgressView()
                    .controlSize(.mini)
                Text("Translating on-device (\(src.uppercased()) → \(dst.uppercased())) \(completed)/\(total)…")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
            case .translated(let src, let dst, _):
                Text("Translated on-device: \(PageTranslationEngine.languageDisplayName(for: src)) → \(PageTranslationEngine.languageDisplayName(for: dst))")
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
            case .failed(let message):
                Text("Translation failed: \(message)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 6)

            if case .translated = status {
                Button("Show Original") {
                    store.restoreOriginalActiveTab()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }

            if case .failed = status {
                Button("Retry") {
                    store.requestPageTranslation()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Button {
                store.dismissTranslationBannerForActiveTab()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Hide Banner")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial)
    }

    private func drmNoticeBanner(for match: DRMServiceMatch) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "play.tv")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)

            Text("\(match.serviceName) uses DRM video protection. If playback fails in WKWebView, hand off to Safari or Chrome:")
                .font(.system(size: 11.5))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            Button("Open in Safari") {
                store.openCurrentInSafari()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)

            if let chromeName = MediaCompatibility.installedChromeName() {
                Button("Open in \(chromeName)") {
                    store.openCurrentInChromium()
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            Button {
                store.dismissDRMBannerForCurrentSite()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Dismiss for \(match.domain)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial)
    }

    private var emptyCanvasView: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            VStack(spacing: 14) {
                Image(systemName: store.activeSpace.iconName)
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(.secondary)
                Text(store.activeSpace.name)
                    .font(.title2.weight(.semibold))
                Text("Press ⌘T to open a tab or ⌘D to pin tabs into your sidebar.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Open Command Bar (⌘T)") {
                    store.presentCommandBar(mode: .newTab)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}
