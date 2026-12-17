import SwiftUI

private enum CommandSuggestion: Identifiable {
    case openURL(input: String, displayURL: String)
    case searchWeb(query: String)
    case switchTab(space: Space, tab: BrowserTab)
    case action(id: String, title: String, subtitle: String, icon: String, run: @MainActor () -> Void)

    var id: String {
        switch self {
        case .openURL(let input, _): return "url:\(input)"
        case .searchWeb(let query): return "search:\(query)"
        case .switchTab(_, let tab): return "tab:\(tab.id.uuidString)"
        case .action(let id, _, _, _, _): return "action:\(id)"
        }
    }
}

public struct CommandBarView: View {
    @Bindable public var store: BrowserStore
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isInputFocused: Bool

    public init(store: BrowserStore) {
        self.store = store
    }

    private var targetFolderID: UUID? {
        if case .newTabInFolder(let folderID) = store.commandBarMode {
            return folderID
        }
        return nil
    }

    private var modeBadgeText: String {
        switch store.commandBarMode {
        case .newTab:
            return "NEW TAB"
        case .editCurrentURL:
            return "CURRENT TAB"
        case .newTabInFolder(let folderID):
            let name = store.activeSpace.folders.first(where: { $0.id == folderID })?.name ?? "FOLDER"
            return "IN \(name.uppercased())"
        }
    }

    private var suggestions: [CommandSuggestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        // Built-in command palette mode when starting with ">"
        if trimmed.hasPrefix(">") {
            let filter = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces).lowercased()
            let actions = builtInActions()
            if filter.isEmpty { return actions }
            return actions.filter { item in
                if case .action(_, let title, let subtitle, _, _) = item {
                    return title.lowercased().contains(filter) || subtitle.lowercased().contains(filter)
                }
                return false
            }
        }

        var items: [CommandSuggestion] = []

        if !trimmed.isEmpty {
            if let resolved = URLResolver.resolve(trimmed) {
                let isSearch = resolved.host?.contains("google.com") == true && resolved.path == "/search"
                if isSearch {
                    items.append(.searchWeb(query: trimmed))
                } else {
                    items.append(.openURL(input: trimmed, displayURL: resolved.absoluteString))
                }
            }
        }

        // Matching open tabs across all Spaces
        if targetFolderID == nil {
            let lower = trimmed.lowercased()
            for space in store.spaces {
                for tab in space.tabs {
                    if lower.isEmpty
                        || tab.displayTitle.lowercased().contains(lower)
                        || tab.urlString.lowercased().contains(lower) {
                        items.append(.switchTab(space: space, tab: tab))
                    }
                }
            }
        }

        if trimmed.isEmpty && targetFolderID == nil {
            items.append(contentsOf: builtInActions().prefix(3))
        }

        return Array(items.prefix(9))
    }

    private func builtInActions() -> [CommandSuggestion] {
        [
            .action(
                id: "pin-tab",
                title: "Pin / Unpin Active Tab",
                subtitle: "Move active tab to or from Pinned shelf (⌘D)",
                icon: "pin.fill"
            ) {
                store.togglePinActiveTab()
            },
            .action(
                id: "new-folder",
                title: "New Folder",
                subtitle: "Create a folder in \(store.activeSpace.name) (⌘⇧F)",
                icon: "folder.badge.plus"
            ) {
                store.presentNewFolderSheet(parentFolderID: nil)
            },
            .action(
                id: "toggle-dark",
                title: "Toggle Forced Dark Mode",
                subtitle: "Switch Dark Reader mode on/off (⌘⇧D)",
                icon: "moon.fill"
            ) {
                store.toggleDarkModeQuick()
            },
            .action(
                id: "toggle-adblock",
                title: "Toggle Ad Blocker for Current Site",
                subtitle: "Pause or resume ad blocking on current domain (⌘⇧B)",
                icon: "shield.lefthalf.filled"
            ) {
                store.toggleAdBlockForCurrentSite()
            },
            .action(
                id: "open-safari",
                title: "Open Current Page in Safari (DRM Handoff)",
                subtitle: "Hand off DRM video or Safari-only pages (⌘⇧O)",
                icon: "safari"
            ) {
                store.openCurrentInSafari()
            },
            .action(
                id: "toggle-history",
                title: "Toggle Browsing History",
                subtitle: "Slide out the History panel from the left (⌘Y)",
                icon: "clock.arrow.circlepath"
            ) {
                store.toggleHistoryDrawer()
            },
            .action(
                id: "toggle-sidebar",
                title: "Toggle Sidebar",
                subtitle: "Show or hide the vertical sidebar (⌘S)",
                icon: "sidebar.left"
            ) {
                store.toggleSidebar()
            },
            .action(
                id: "copy-url",
                title: "Copy Current URL",
                subtitle: "Copy active tab URL to clipboard (⌘⇧C)",
                icon: "link"
            ) {
                store.copyCurrentURL()
            },
            .action(
                id: "clear-today",
                title: "Clear Today Tabs",
                subtitle: "Close all unpinned tabs in the current Space (⌘⇧K)",
                icon: "sparkles"
            ) {
                store.clearTodayTabs()
            },
            .action(
                id: "new-space",
                title: "Create New Space",
                subtitle: "Add a Space with its own isolated cookie profile (⌘⇧N)",
                icon: "plus.square.on.square"
            ) {
                store.editingSpaceID = nil
                store.isSpaceEditorPresented = true
            }
        ]
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture {
                    dismiss()
                }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: store.commandBarMode == .editCurrentURL ? "globe" : "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(
                        store.commandBarMode == .editCurrentURL
                            ? "Edit URL or search…"
                            : "Search, enter URL, or type > for commands…",
                        text: $query
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 17, weight: .regular))
                    .focused($isInputFocused)
                    .onSubmit {
                        executeSelected()
                    }
                    .onChange(of: query) { _, _ in
                        selectedIndex = 0
                    }

                    Text(modeBadgeText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                if !suggestions.isEmpty {
                    Divider()

                    VStack(spacing: 2) {
                        ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                            suggestionRow(suggestion, isSelected: index == selectedIndex)
                                .contentShape(RoundedRectangle(cornerRadius: 8))
                                .onTapGesture {
                                    selectedIndex = index
                                    executeSelected()
                                }
                                .onHover { hovering in
                                    if hovering {
                                        selectedIndex = index
                                    }
                                }
                        }
                    }
                    .padding(8)
                }
            }
            .frame(width: 600)
            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 30, y: 14)
            .padding(.top, 90)
        }
        .onAppear {
            if store.commandBarMode == .editCurrentURL {
                query = store.activeURLString
            } else {
                query = ""
            }
            selectedIndex = 0
            DispatchQueue.main.async {
                isInputFocused = true
            }
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !suggestions.isEmpty {
                selectedIndex = (selectedIndex - 1 + suggestions.count) % suggestions.count
            }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if !suggestions.isEmpty {
                selectedIndex = (selectedIndex + 1) % suggestions.count
            }
            return .handled
        }
    }

    @ViewBuilder
    private func suggestionRow(_ suggestion: CommandSuggestion, isSelected: Bool) -> some View {
        HStack(spacing: 10) {
            switch suggestion {
            case .openURL(_, let displayURL):
                Image(systemName: "arrow.right.circle.fill")
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text(displayURL)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)
                    Text(store.commandBarMode == .editCurrentURL ? "Navigate current tab" : "Open in new tab")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            case .searchWeb(let text):
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 1) {
                    Text(text)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)
                    Text("Search Google")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            case .switchTab(let space, let tab):
                FaviconView(host: URLResolver.host(for: tab.url), fallbackText: tab.displayTitle, size: 15)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tab.displayTitle)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(1)
                    Text("\(space.name) — \(tab.displayHost)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text("Switch")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            case .action(_, let title, let subtitle, let icon, _):
                Image(systemName: icon)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .medium))
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.22) : .clear)
        )
    }

    private func executeSelected() {
        let items = suggestions
        guard !items.isEmpty else {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                openByCurrentMode(trimmed)
            }
            dismiss()
            return
        }

        let safeIdx = max(0, min(selectedIndex, items.count - 1))
        let chosen = items[safeIdx]
        switch chosen {
        case .openURL(let input, _):
            openByCurrentMode(input)
        case .searchWeb(let text):
            openByCurrentMode(text)
        case .switchTab(let space, let tab):
            store.selectTab(tab.id, inSpaceID: space.id)
        case .action(_, _, _, _, let run):
            run()
        }
        dismiss()
    }

    private func openByCurrentMode(_ input: String) {
        switch store.commandBarMode {
        case .newTab:
            store.openInputInNewTab(input)
        case .editCurrentURL:
            store.navigateActiveTab(to: input)
        case .newTabInFolder(let folderID):
            store.openInputInNewTab(input, folderID: folderID)
        }
    }

    private func dismiss() {
        store.isCommandBarPresented = false
    }
}
