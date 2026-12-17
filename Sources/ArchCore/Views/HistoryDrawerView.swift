import SwiftUI

public struct HistoryDrawerView: View {
    @Bindable public var store: BrowserStore
    @State private var searchQuery: String = ""
    @State private var hoveredEntryID: UUID?
    @FocusState private var isSearchFocused: Bool

    public init(store: BrowserStore) {
        self.store = store
    }

    private var filteredEntries: [HistoryEntry] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.history }
        return store.history.filter {
            $0.displayTitle.lowercased().contains(q)
                || $0.urlString.lowercased().contains(q)
        }
    }

    private var groupedEntries: [(title: String, items: [HistoryEntry])] {
        let calendar = Calendar.current
        var today: [HistoryEntry] = []
        var yesterday: [HistoryEntry] = []
        var earlier: [HistoryEntry] = []

        for item in filteredEntries {
            if calendar.isDateInToday(item.visitedAt) {
                today.append(item)
            } else if calendar.isDateInYesterday(item.visitedAt) {
                yesterday.append(item)
            } else {
                earlier.append(item)
            }
        }

        var groups: [(String, [HistoryEntry])] = []
        if !today.isEmpty { groups.append(("Today", today)) }
        if !yesterday.isEmpty { groups.append(("Yesterday", yesterday)) }
        if !earlier.isEmpty { groups.append(("Earlier", earlier)) }
        return groups
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text("History")
                    .font(.system(size: 14, weight: .semibold))

                Spacer()

                if !store.history.isEmpty {
                    Button("Clear") {
                        store.clearHistory()
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.isHistoryDrawerPresented = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Close History (Esc)")
            }
            .padding(.horizontal, 14)
            .padding(.top, 34)
            .padding(.bottom, 10)

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                TextField("Search history…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .focused($isSearchFocused)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            Divider()

            if groupedEntries.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "clock")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(searchQuery.isEmpty ? "No browsing history yet" : "No matching history")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(groupedEntries, id: \.title) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.top, 6)

                                ForEach(group.items) { entry in
                                    historyRow(entry)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(width: 320)
        .background(.ultraThickMaterial)
        .overlay(alignment: .trailing) {
            Divider()
        }
        .shadow(color: .black.opacity(0.28), radius: 18, x: 4)
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onKeyPress(.escape) {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.isHistoryDrawerPresented = false
            }
            return .handled
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        let isHovered = hoveredEntryID == entry.id

        return HStack(spacing: 10) {
            FaviconView(
                host: URLResolver.host(for: entry.url),
                fallbackText: entry.displayTitle,
                size: 16
            )

            VStack(alignment: .leading, spacing: 1.5) {
                Text(entry.displayTitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(entry.displayHost)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isHovered {
                Button {
                    store.deleteHistoryEntry(entry.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Remove from History")
            } else {
                Text(entry.visitedAt, format: .dateTime.hour().minute())
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isHovered ? Color.primary.opacity(0.08) : .clear)
        )
        .padding(.horizontal, 6)
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            if let url = entry.url {
                store.openTab(url: url, activate: true)
                withAnimation(.easeInOut(duration: 0.18)) {
                    store.isHistoryDrawerPresented = false
                }
            }
        }
        .onHover { hovering in
            hoveredEntryID = hovering ? entry.id : (hoveredEntryID == entry.id ? nil : hoveredEntryID)
        }
        .contextMenu {
            Button("Open in New Tab") {
                if let url = entry.url {
                    store.openTab(url: url, activate: true)
                }
            }
            Button("Copy URL") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.urlString, forType: .string)
                store.showToast("Copied URL")
            }
            Divider()
            Button("Remove from History", role: .destructive) {
                store.deleteHistoryEntry(entry.id)
            }
        }
    }
}
