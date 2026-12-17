import SwiftUI

private enum CommandSuggestion: Identifiable {
    case openURL(input: String, displayURL: String)
    case searchWeb(query: String)
    case switchTab(space: Space, tab: BrowserTab)
    case action(id: String, title: String, icon: String, run: @MainActor () -> Void)

    var id: String {
        switch self {
        case .openURL(let input, _): return "url:\(input)"
        case .searchWeb(let query): return "search:\(query)"
        case .switchTab(_, let tab): return "tab:\(tab.id.uuidString)"
        case .action(let id, _, _, _): return "action:\(id)"
        }
    }
}

public struct CommandBarView: View {
    @Bindable public var store: BrowserStore
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isInputFocused: Bool

    private static let maxVisibleSuggestions = 5
    private static let arcSelectionBlue = Color(.sRGB, red: 0.30, green: 0.34, blue: 0.96, opacity: 1.0)

    public init(store: BrowserStore) {
        self.store = store
    }

    private var targetFolderID: UUID? {
        if case .newTabInFolder(let folderID) = store.commandBarMode {
            return folderID
        }
        return nil
    }

    private var suggestions: [CommandSuggestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        // Built-in command palette mode when starting with ">"
        if trimmed.hasPrefix(">") {
            let filter = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces).lowercased()
            let actions = builtInActions()
            let matched = filter.isEmpty ? actions : actions.filter { item in
                if case .action(_, let title, _, _) = item {
                    return title.lowercased().contains(filter)
                }
                return false
            }
            return Array(matched.prefix(Self.maxVisibleSuggestions))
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

        // Matching open tabs across Spaces (prioritizing active Space and recently accessed)
        if targetFolderID == nil {
            let lower = trimmed.lowercased()
            let sortedSpaces = store.spaces.sorted { a, _ in a.id == store.activeSpaceID }
            for space in sortedSpaces {
                let tabs = space.tabs.sorted { $0.lastAccessedAt > $1.lastAccessedAt }
                for tab in tabs {
                    if lower.isEmpty
                        || tab.displayTitle.lowercased().contains(lower)
                        || tab.urlString.lowercased().contains(lower) {
                        items.append(.switchTab(space: space, tab: tab))
                    }
                }
            }
        }

        // Keep initial list calm & low cognitive load: strictly cap at 5 items
        return Array(items.prefix(Self.maxVisibleSuggestions))
    }

    private func builtInActions() -> [CommandSuggestion] {
        [
            .action(id: "pin-tab", title: "Pin / Unpin Active Tab (⌘D)", icon: "pin.fill") {
                store.togglePinActiveTab()
            },
            .action(id: "new-folder", title: "New Folder (⌘⇧F)", icon: "folder.badge.plus") {
                store.presentNewFolderSheet(parentFolderID: nil)
            },
            .action(id: "toggle-dark", title: "Toggle Forced Dark Mode (⌘⇧D)", icon: "moon.fill") {
                store.toggleDarkModeQuick()
            },
            .action(id: "toggle-adblock", title: "Toggle Ad Blocker for Site (⌘⇧B)", icon: "shield.lefthalf.filled") {
                store.toggleAdBlockForCurrentSite()
            },
            .action(id: "toggle-history", title: "Toggle Browsing History (⌘Y)", icon: "clock.arrow.circlepath") {
                store.toggleHistoryDrawer()
            },
            .action(id: "open-safari", title: "Open in Safari — DRM Handoff (⌘⇧O)", icon: "safari") {
                store.openCurrentInSafari()
            },
            .action(id: "toggle-sidebar", title: "Toggle Sidebar (⌘S)", icon: "sidebar.left") {
                store.toggleSidebar()
            },
            .action(id: "copy-url", title: "Copy Current URL (⌘⇧C)", icon: "link") {
                store.copyCurrentURL()
            },
            .action(id: "clear-today", title: "Clear Today Tabs (⌘⇧K)", icon: "sparkles") {
                store.clearTodayTabs()
            },
            .action(id: "new-space", title: "Create New Space (⌘⇧N)", icon: "plus.square.on.square") {
                store.editingSpaceID = nil
                store.isSpaceEditorPresented = true
            }
        ]
    }

    private var placeholderText: String {
        switch store.commandBarMode {
        case .newTab:
            return "Search or Enter URL..."
        case .editCurrentURL:
            return "Search or Enter URL..."
        case .newTabInFolder(let folderID):
            let name = store.activeSpace.folders.first(where: { $0.id == folderID })?.name ?? "Folder"
            return "New tab in \(name)..."
        }
    }

    public var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture {
                    dismiss()
                }

            VStack(spacing: 0) {
                // Arc-style single-row search input
                HStack(spacing: 11) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)

                    TextField(placeholderText, text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15, weight: .regular))
                        .focused($isInputFocused)
                        .onSubmit {
                            executeSelected()
                        }
                        .onChange(of: query) { _, _ in
                            selectedIndex = 0
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                if !suggestions.isEmpty {
                    Divider()
                        .opacity(0.45)

                    VStack(spacing: 3) {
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
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
            }
            .frame(width: 560)
            .background(
                Color(.sRGB, red: 0.11, green: 0.11, blue: 0.13, opacity: 0.96),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.white.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.42), radius: 28, y: 14)
            .environment(\.colorScheme, .dark)
            .padding(.top, 148)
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
                Image(systemName: "globe")
                    .font(.system(size: 13.5))
                    .foregroundStyle(isSelected ? .white : .secondary)
                    .frame(width: 20, height: 20)

                Text(displayURL)
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .white : .primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 8)

                trailingPill(label: store.commandBarMode == .editCurrentURL ? "Go to URL" : "Open URL", isSelected: isSelected)

            case .searchWeb(let text):
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .foregroundStyle(isSelected ? .white : .secondary)
                    .frame(width: 20, height: 20)

                Text(text)
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .white : .primary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: 8)

                trailingPill(label: "Search Google", isSelected: isSelected)

            case .switchTab(_, let tab):
                FaviconView(
                    host: URLResolver.host(for: tab.url),
                    fallbackText: tab.displayTitle,
                    size: 16,
                    isDarkBackground: true
                )
                .frame(width: 20, height: 20)

                Text(tab.displayTitle)
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .white : .primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                trailingPill(label: "Switch to Tab", isSelected: isSelected)

            case .action(_, let title, let icon, _):
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(isSelected ? .white : .secondary)
                    .frame(width: 20, height: 20)

                Text(title)
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .white : .primary.opacity(0.9))
                    .lineLimit(1)

                Spacer(minLength: 8)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Self.arcSelectionBlue : .clear)
        )
    }

    private func trailingPill(label: String, isSelected: Bool) -> some View {
        HStack(spacing: 7) {
            Text(label)
                .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                .foregroundStyle(isSelected ? .white.opacity(0.95) : .secondary.opacity(0.8))

            Image(systemName: "arrow.right")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(isSelected ? Self.arcSelectionBlue : .secondary)
                .frame(width: 20, height: 20)
                .background(
                    isSelected ? Color.white : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 5)
                )
        }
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
        case .action(_, _, _, let run):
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
