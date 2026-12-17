import SwiftUI

public struct SidebarView: View {
    @Bindable public var store: BrowserStore
    @State private var hoveredTabID: UUID?
    @State private var hoveredFolderID: UUID?
    @State private var isSpaceHeaderHovered: Bool = false
    @State private var isSiteControlPresented: Bool = false
    @State private var isPinnedDropTargeted: Bool = false
    @State private var isTodayDropTargeted: Bool = false

    public init(store: BrowserStore) {
        self.store = store
    }

    private var appearance: AppearanceSettings {
        store.appearanceSettings
    }

    private var fontSize: CGFloat {
        CGFloat(appearance.sidebarFontSize)
    }

    private var uiScale: CGFloat {
        // Calibrated so 1.0 (100%) equals the previous 120% comfortable size
        CGFloat(appearance.uiScale) * 1.2
    }

    private var isDarkTheme: Bool {
        store.activeSpace.primaryColor.isDark
    }

    private var primaryText: Color {
        isDarkTheme ? .white.opacity(0.92) : .black.opacity(0.88)
    }

    private var secondaryText: Color {
        isDarkTheme ? .white.opacity(0.56) : .black.opacity(0.54)
    }

    private var surfaceFill: Color {
        isDarkTheme ? .white.opacity(0.09) : .black.opacity(0.065)
    }

    private var activeSurfaceFill: Color {
        isDarkTheme ? .white.opacity(0.20) : .white.opacity(0.75)
    }

    private var activeRuntime: TabRuntimeState? {
        guard let tab = store.activeTab else { return nil }
        return store.runtimeState(for: tab.id)
    }

    public var body: some View {
        VStack(spacing: 8 * uiScale) {
            compactHeaderBar
            urlBarButton

            // GeometryReader ensures empty space below tabs fills the ScrollView height
            // so right-clicking anywhere on empty sidebar space opens the context menu (New Folder, etc.).
            GeometryReader { scrollGeo in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8 * uiScale) {
                        if !store.activeSpace.favoriteTabs.isEmpty {
                            favoritesGrid
                                .padding(.top, 2)
                        }

                        spaceHeaderRow
                        pinnedSection
                        todayDivider
                        newTabButton
                        todaySection

                        Spacer(minLength: 24)
                    }
                    .frame(minHeight: scrollGeo.size.height, alignment: .top)
                    .contentShape(Rectangle())
                    .contextMenu {
                        sidebarEmptyAreaContextMenu
                    }
                }
            }

            bottomArcBar
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .frame(width: store.sidebarWidth)
        .foregroundStyle(primaryText)
    }

    // MARK: - Ultra-compact Single-Line Header (Arc-style: Traffic Lights + ← → ↻ + Sidebar Toggle)

    private var compactHeaderBar: some View {
        HStack(spacing: 3) {
            // Reserve horizontal space for macOS traffic lights on the same line
            Color.clear
                .frame(width: 68, height: 22)

            Spacer(minLength: 4)

            headerIconButton(
                systemName: "arrow.left",
                disabled: !(activeRuntime?.canGoBack ?? false),
                help: "Back (⌘[)"
            ) {
                store.goBack()
            }

            headerIconButton(
                systemName: "arrow.right",
                disabled: !(activeRuntime?.canGoForward ?? false),
                help: "Forward (⌘])"
            ) {
                store.goForward()
            }

            headerIconButton(
                systemName: (activeRuntime?.isLoading ?? false) ? "xmark" : "arrow.clockwise",
                help: "Reload (⌘R)"
            ) {
                store.reloadOrStop()
            }

            headerIconButton(
                systemName: "sidebar.left",
                help: "Hide Sidebar (⌘S)"
            ) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    store.toggleSidebar()
                }
            }
        }
        .frame(height: 24)
    }

    private func headerIconButton(
        systemName: String,
        disabled: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5 * uiScale, weight: .medium))
                .foregroundStyle(disabled ? secondaryText.opacity(0.32) : secondaryText)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - URL Pill with Integrated Arc Site Control Center (AdBlock + DarkMode housed on the right)

    private var urlBarButton: some View {
        let isAdBlockActive = store.adBlockSettings.isActive(forHost: store.activeHost)
        let isDarkActive = store.darkModeSettings.effectiveConfig(forHost: store.activeHost).isEnabled
        let blockedCount = activeRuntime?.blockedCount ?? 0

        return HStack(spacing: 6) {
            Text(store.activeHost ?? (store.activeURLString.isEmpty ? "Search or enter URL..." : store.activeURLString))
                .font(.system(size: max(11, fontSize - 0.5), weight: .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(store.activeURLString.isEmpty ? secondaryText : primaryText.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    store.presentCommandBar(mode: .editCurrentURL)
                }

            if !store.activeURLString.isEmpty {
                Button {
                    store.copyCurrentURL()
                } label: {
                    Image(systemName: "link")
                        .font(.system(size: 11 * uiScale))
                        .foregroundStyle(secondaryText)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Copy URL (⌘⇧C)")
            }

            // Arc-style Site Control Center button housing Ad Blocker & Forced Dark Mode
            Button {
                isSiteControlPresented.toggle()
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11.5 * uiScale, weight: .medium))
                        .foregroundStyle(
                            (isSiteControlPresented || isDarkActive)
                                ? primaryText
                                : secondaryText
                        )
                        .frame(width: 22, height: 20)
                        .background(
                            isSiteControlPresented ? activeSurfaceFill : .clear,
                            in: RoundedRectangle(cornerRadius: 5)
                        )
                        .contentShape(Rectangle())

                    if isDarkActive || (isAdBlockActive && blockedCount > 0) {
                        Circle()
                            .fill(isDarkActive ? Color.yellow : Color.green)
                            .frame(width: 5, height: 5)
                            .offset(x: -1, y: 1)
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Site Control Center (Ad Blocker & Dark Mode)")
            .popover(isPresented: $isSiteControlPresented, arrowEdge: .trailing) {
                SiteControlPopoverView(store: store)
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 6.5 * uiScale)
        .background(surfaceFill, in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Configurable Arc-style Icon Favorites Grid (2 / 3 / 4 columns)

    private var favoritesGrid: some View {
        let colCount = max(2, min(4, appearance.favoriteColumns))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: colCount)
        let rawScale = CGFloat(appearance.uiScale)
        let tileHeight = (colCount >= 4 ? 36.0 : (colCount == 3 ? 40.0 : 44.0)) * rawScale
        // Match Arc's restrained favorite glyph size (~same to +1pt vs normal sidebar tab icons)
        let iconSize = (colCount >= 4 ? 15.0 : 17.0) * rawScale

        return LazyVGrid(columns: columns, spacing: 7) {
            ForEach(store.activeSpace.favoriteTabs) { tab in
                let isSelected = store.activeTab?.id == tab.id
                Button {
                    store.selectTab(tab.id)
                } label: {
                    FaviconView(
                        host: URLResolver.host(for: tab.url),
                        fallbackText: tab.displayTitle,
                        size: iconSize,
                        isDarkBackground: isDarkTheme
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: tileHeight)
                    .background(isSelected ? activeSurfaceFill : surfaceFill, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? primaryText.opacity(0.28) : .clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .help(tab.displayTitle)
                .draggable(tab.id.uuidString)
                .contextMenu {
                    tabContextMenu(tab)
                }
            }
        }
    }

    // MARK: - Space Header with Hover-Only Subtle Horizontal Ellipsis Menu

    private var spaceHeaderRow: some View {
        HStack(spacing: 5) {
            Text(store.activeSpace.name)
                .font(.system(size: max(11, fontSize - 1.5), weight: .semibold))
                .foregroundStyle(secondaryText)
                .lineLimit(1)

            Spacer()

            Menu {
                Button("New Folder… (⌘⇧F)") {
                    store.presentNewFolderSheet(parentFolderID: nil)
                }
                Button("Edit Space…") {
                    store.editingSpaceID = store.activeSpaceID
                    store.isSpaceEditorPresented = true
                }
                Button("New Space… (⌘⇧N)") {
                    store.editingSpaceID = nil
                    store.isSpaceEditorPresented = true
                }
                if !store.activeSpace.todayTabs.isEmpty {
                    Divider()
                    Button("Clear Today Tabs (⌘⇧K)") {
                        store.clearTodayTabs()
                    }
                }
                if store.spaces.count > 1 {
                    Divider()
                    Button("Delete Space", role: .destructive) {
                        store.deleteSpace(store.activeSpaceID)
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 11.5 * uiScale, weight: .semibold))
                    .foregroundStyle(secondaryText)
                    .frame(width: 22, height: 18)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .opacity(isSpaceHeaderHovered ? 0.85 : 0.0)
            .animation(.easeInOut(duration: 0.14), value: isSpaceHeaderHovered)
            .help("Space Options")
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .contentShape(Rectangle())
        .onHover { hovering in
            isSpaceHeaderHovered = hovering
        }
    }

    private var pinnedSection: some View {
        let topPinned = store.activeSpace.topLevelPinnedTabs
        let rootFolders = store.activeSpace.childFolders(of: nil)

        return VStack(alignment: .leading, spacing: 2) {
            ForEach(topPinned) { tab in
                tabRow(tab, indentLevel: 0)
            }

            ForEach(rootFolders) { folder in
                FolderTreeView(
                    store: store,
                    folder: folder,
                    depth: 0,
                    fontSize: fontSize,
                    uiScale: uiScale,
                    hoveredTabID: $hoveredTabID,
                    hoveredFolderID: $hoveredFolderID,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                    surfaceFill: surfaceFill,
                    activeSurfaceFill: activeSurfaceFill,
                    tabRowBuilder: { tab, depth in
                        AnyView(tabRow(tab, indentLevel: depth))
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, minHeight: 6, alignment: .topLeading)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isPinnedDropTargeted ? Color.accentColor.opacity(0.8) : .clear, lineWidth: 1.5)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let idString = items.first, let tabID = UUID(uuidString: idString) else { return false }
            store.moveTab(tabID, toFolderID: nil)
            return true
        } isTargeted: { targeted in
            isPinnedDropTargeted = targeted
        }
    }

    // MARK: - Divider, New Tab, and Today Tabs

    private var todayDivider: some View {
        HStack(spacing: 6) {
            Rectangle()
                .fill(secondaryText.opacity(0.22))
                .frame(height: 1)

            if !store.activeSpace.todayTabs.isEmpty {
                Button("Clear") {
                    store.clearTodayTabs()
                }
                .font(.system(size: max(10, fontSize - 2.5), weight: .medium))
                .foregroundStyle(secondaryText)
                .buttonStyle(.plain)
                .help("Clear unpinned Today tabs (⌘⇧K)")
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 2)
    }

    private var newTabButton: some View {
        Button {
            store.presentCommandBar(mode: .newTab)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 12 * uiScale, weight: .semibold))
                Text("New Tab")
                    .font(.system(size: fontSize, weight: .regular))
                Spacer()
            }
            .foregroundStyle(secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 6 * uiScale)
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var todaySection: some View {
        VStack(spacing: 2) {
            ForEach(store.activeSpace.todayTabs) { tab in
                tabRow(tab, indentLevel: 0)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 24, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isTodayDropTargeted ? Color.accentColor.opacity(0.8) : .clear, lineWidth: 1.5)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let idString = items.first, let tabID = UUID(uuidString: idString) else { return false }
            if let tab = store.activeSpace.tabs.first(where: { $0.id == tabID }), tab.isPinned {
                store.togglePin(tabID: tabID)
            }
            return true
        } isTargeted: { targeted in
            isTodayDropTargeted = targeted
        }
    }

    // MARK: - Empty Sidebar Area Context Menu

    @ViewBuilder
    private var sidebarEmptyAreaContextMenu: some View {
        Button("New Folder… (⌘⇧F)") {
            store.presentNewFolderSheet(parentFolderID: nil)
        }
        Button("New Tab (⌘T)") {
            store.presentCommandBar(mode: .newTab)
        }
        Divider()
        if !store.activeSpace.todayTabs.isEmpty {
            Button("Clear Today Tabs (⌘⇧K)") {
                store.clearTodayTabs()
            }
            Divider()
        }
        Button("Edit Space \"\(store.activeSpace.name)\"…") {
            store.editingSpaceID = store.activeSpaceID
            store.isSpaceEditorPresented = true
        }
        Button("New Space… (⌘⇧N)") {
            store.editingSpaceID = nil
            store.isSpaceEditorPresented = true
        }
    }

    // MARK: - Tab Row

    private func tabRow(_ tab: BrowserTab, indentLevel: Int) -> some View {
        let isSelected = store.activeTab?.id == tab.id
        let isHovered = hoveredTabID == tab.id
        let runtime = store.runtimeState(for: tab.id)
        let isLoaded = store.isTabLoaded(tab.id)
        let iconDim = 16.0 * uiScale

        return HStack(spacing: 8) {
            if runtime?.isLoading == true {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: iconDim, height: iconDim)
            } else {
                FaviconView(
                    host: URLResolver.host(for: runtime?.url ?? tab.url),
                    fallbackText: tab.displayTitle,
                    size: iconDim,
                    isDarkBackground: isDarkTheme
                )
                .opacity((tab.isPinned && !isLoaded && !isSelected) ? 0.72 : 1.0)
            }

            Text(runtime?.title.isEmpty == false ? (runtime?.title ?? tab.displayTitle) : tab.displayTitle)
                .font(.system(size: fontSize, weight: isSelected ? .medium : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(
                    isSelected
                        ? primaryText
                        : primaryText.opacity((tab.isPinned && !isLoaded) ? 0.68 : 0.86)
                )

            Spacer(minLength: 4)

            if isHovered || isSelected {
                if tab.canResetToPinnedURL {
                    Button {
                        store.resetTabToPinnedURL(tabID: tab.id)
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10 * uiScale, weight: .semibold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help("Return to pinned URL")
                }

                Button {
                    if tab.isPinned && isLoaded {
                        store.closeOrSleepTab(tab.id)
                    } else {
                        store.deleteTab(tab.id)
                    }
                } label: {
                    Image(systemName: (tab.isPinned && isLoaded) ? "minus" : "xmark")
                        .font(.system(size: 10 * uiScale, weight: .bold))
                        .foregroundStyle(secondaryText)
                        .frame(width: 18, height: 18)
                        .background(primaryText.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .help((tab.isPinned && isLoaded) ? "Unload Tab (⌘W)" : "Remove Tab")
            }
        }
        .padding(.leading, CGFloat(8 + indentLevel * 14))
        .padding(.trailing, 7)
        .padding(.vertical, 6.5 * uiScale)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? activeSurfaceFill : (isHovered ? surfaceFill.opacity(0.7) : .clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            store.selectTab(tab.id)
        }
        .onHover { hovering in
            hoveredTabID = hovering ? tab.id : (hoveredTabID == tab.id ? nil : hoveredTabID)
        }
        .draggable(tab.id.uuidString)
        .contextMenu {
            tabContextMenu(tab)
        }
    }

    @ViewBuilder
    private func tabContextMenu(_ tab: BrowserTab) -> some View {
        Button(tab.isPinned ? "Unpin Tab (⌘D)" : "Pin Tab (⌘D)") {
            store.togglePin(tabID: tab.id)
        }
        Button(tab.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
            store.toggleFavorite(tabID: tab.id)
        }

        Menu("Move to Folder") {
            if tab.folderID != nil {
                Button("Top Level (Pinned)") {
                    store.moveTab(tab.id, toFolderID: nil)
                }
                Divider()
            }
            ForEach(store.activeSpace.folders) { folder in
                Button(folder.name) {
                    store.moveTab(tab.id, toFolderID: folder.id)
                }
            }
            if !store.activeSpace.folders.isEmpty {
                Divider()
            }
            Button("New Folder…") {
                store.presentNewFolderSheet(parentFolderID: nil)
            }
        }

        if tab.canResetToPinnedURL {
            Button("Reset to Pinned URL") {
                store.resetTabToPinnedURL(tabID: tab.id)
            }
        }

        Divider()

        Button("Copy URL") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(tab.urlString, forType: .string)
            store.showToast("Copied URL")
        }

        Button("Open in Safari") {
            if let url = tab.url {
                _ = MediaCompatibility.openInSafari(url)
            }
        }

        Divider()

        if tab.isPinned || tab.isFavorite {
            if store.isTabLoaded(tab.id) {
                Button("Unload Tab (Sleep)") {
                    store.closeOrSleepTab(tab.id)
                }
            }
            Button("Delete Permanently", role: .destructive) {
                store.deleteTab(tab.id)
            }
        } else {
            Button("Close Tab", role: .destructive) {
                store.deleteTab(tab.id)
            }
        }
    }

    // MARK: - Bottom Bar (Left: History Drawer, Center: Centered Spaces, Right: New Space +)

    private var bottomArcBar: some View {
        ZStack {
            // Centered Space Switcher
            HStack(spacing: 5) {
                ForEach(store.spaces) { space in
                    let isSelected = space.id == store.activeSpaceID
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.selectSpace(space.id)
                        }
                    } label: {
                        if isSelected {
                            Image(systemName: space.iconName)
                                .font(.system(size: 11.5 * uiScale, weight: .semibold))
                                .foregroundStyle(primaryText)
                                .frame(width: 22, height: 22)
                                .background(activeSurfaceFill.opacity(0.75), in: RoundedRectangle(cornerRadius: 6))
                        } else {
                            Circle()
                                .fill(secondaryText.opacity(0.65))
                                .frame(width: 5.5, height: 5.5)
                                .frame(width: 16, height: 22)
                                .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                    .help("\(space.name) (Isolated Cookies)")
                    .contextMenu {
                        Button("Edit Space…") {
                            store.editingSpaceID = space.id
                            store.isSpaceEditorPresented = true
                        }
                        if store.spaces.count > 1 {
                            Divider()
                            Button("Delete Space", role: .destructive) {
                                store.deleteSpace(space.id)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)

            // Left (History Drawer) & Right (New Space +)
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.toggleHistoryDrawer()
                    }
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 12.5 * uiScale, weight: .medium))
                        .foregroundStyle(store.isHistoryDrawerPresented ? primaryText : secondaryText)
                        .frame(width: 24, height: 22)
                        .background(
                            store.isHistoryDrawerPresented ? activeSurfaceFill : .clear,
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("History (⌘Y)")

                Spacer()

                Button {
                    store.editingSpaceID = nil
                    store.isSpaceEditorPresented = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12.5 * uiScale, weight: .medium))
                        .foregroundStyle(secondaryText)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New Space (⌘⇧N)")
            }
        }
        .frame(height: 24)
        .padding(.horizontal, 2)
    }
}

private struct FolderTreeView: View {
    @Bindable var store: BrowserStore
    let folder: TabFolder
    let depth: Int
    let fontSize: CGFloat
    let uiScale: CGFloat
    @Binding var hoveredTabID: UUID?
    @Binding var hoveredFolderID: UUID?
    let primaryText: Color
    let secondaryText: Color
    let surfaceFill: Color
    let activeSurfaceFill: Color
    let tabRowBuilder: (BrowserTab, Int) -> AnyView

    @State private var isDropTargeted: Bool = false

    private var isHovered: Bool {
        hoveredFolderID == folder.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: folder.isExpanded ? "folder.fill" : "folder")
                    .font(.system(size: 13 * uiScale))
                    .foregroundStyle(secondaryText)
                    .frame(width: 16 * uiScale, height: 16 * uiScale)

                Text(folder.name)
                    .font(.system(size: fontSize, weight: .regular))
                    .lineLimit(1)
                    .foregroundStyle(primaryText.opacity(0.88))

                Spacer(minLength: 4)

                if isHovered {
                    Button {
                        store.presentCommandBar(mode: .newTabInFolder(folder.id))
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10.5 * uiScale, weight: .semibold))
                            .foregroundStyle(secondaryText)
                            .frame(width: 17, height: 17)
                    }
                    .buttonStyle(.plain)
                    .help("New Tab in \(folder.name)")
                }
            }
            .padding(.leading, CGFloat(8 + depth * 14))
            .padding(.trailing, 7)
            .padding(.vertical, 6.5 * uiScale)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isDropTargeted ? Color.accentColor.opacity(0.28) : (isHovered ? surfaceFill.opacity(0.7) : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isDropTargeted ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.14)) {
                    store.toggleFolderExpanded(id: folder.id)
                }
            }
            .onHover { hovering in
                hoveredFolderID = hovering ? folder.id : (hoveredFolderID == folder.id ? nil : hoveredFolderID)
            }
            .dropDestination(for: String.self) { items, _ in
                guard let idString = items.first, let tabID = UUID(uuidString: idString) else { return false }
                store.moveTab(tabID, toFolderID: folder.id)
                return true
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }
            .contextMenu {
                Button("New Tab in Folder…") {
                    store.presentCommandBar(mode: .newTabInFolder(folder.id))
                }
                Button("New Subfolder…") {
                    store.presentNewFolderSheet(parentFolderID: folder.id)
                }
                Button("Rename Folder…") {
                    store.presentRenameFolderSheet(folderID: folder.id)
                }
                Divider()
                Button("Delete Folder", role: .destructive) {
                    store.deleteFolder(id: folder.id)
                }
            }

            if folder.isExpanded {
                let childTabs = store.activeSpace.tabs(inFolder: folder.id)
                let childFolders = store.activeSpace.childFolders(of: folder.id)

                if childTabs.isEmpty && childFolders.isEmpty {
                    Text("Empty folder — drag tabs here")
                        .font(.system(size: max(10, fontSize - 2.5)))
                        .foregroundStyle(secondaryText.opacity(0.55))
                        .padding(.leading, CGFloat(28 + depth * 14))
                        .padding(.vertical, 3)
                } else {
                    ForEach(childTabs) { tab in
                        tabRowBuilder(tab, depth + 1)
                    }
                    ForEach(childFolders) { sub in
                        FolderTreeView(
                            store: store,
                            folder: sub,
                            depth: depth + 1,
                            fontSize: fontSize,
                            uiScale: uiScale,
                            hoveredTabID: $hoveredTabID,
                            hoveredFolderID: $hoveredFolderID,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            surfaceFill: surfaceFill,
                            activeSurfaceFill: activeSurfaceFill,
                            tabRowBuilder: tabRowBuilder
                        )
                    }
                }
            }
        }
    }
}
