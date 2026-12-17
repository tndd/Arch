import Foundation
import SwiftUI

public struct RGBAColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    public var isDark: Bool {
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        return luminance < 0.55
    }

    public static let presets: [(name: String, primary: RGBAColor, secondary: RGBAColor)] = [
        ("Arc Graphite", RGBAColor(red: 0.13, green: 0.13, blue: 0.16), RGBAColor(red: 0.17, green: 0.18, blue: 0.22)),
        ("Midnight Indigo", RGBAColor(red: 0.14, green: 0.16, blue: 0.28), RGBAColor(red: 0.22, green: 0.17, blue: 0.36)),
        ("Forest Pine", RGBAColor(red: 0.11, green: 0.24, blue: 0.21), RGBAColor(red: 0.17, green: 0.33, blue: 0.26)),
        ("Sunset Coral", RGBAColor(red: 0.44, green: 0.18, blue: 0.24), RGBAColor(red: 0.58, green: 0.29, blue: 0.24)),
        ("Ocean Slate", RGBAColor(red: 0.11, green: 0.22, blue: 0.34), RGBAColor(red: 0.14, green: 0.34, blue: 0.44)),
        ("Warm Sand", RGBAColor(red: 0.85, green: 0.80, blue: 0.72), RGBAColor(red: 0.77, green: 0.70, blue: 0.62)),
        ("Lavender Mist", RGBAColor(red: 0.76, green: 0.73, blue: 0.88), RGBAColor(red: 0.68, green: 0.76, blue: 0.90))
    ]
}

public struct HistoryEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var visitedAt: Date
    public var spaceID: UUID?

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        visitedAt: Date = Date(),
        spaceID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.visitedAt = visitedAt
        self.spaceID = spaceID
    }

    public var url: URL? {
        URL(string: urlString)
    }

    public var displayHost: String {
        URLResolver.host(for: url) ?? urlString
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? displayHost : trimmed
    }
}

public struct TabFolder: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var iconName: String
    public var isExpanded: Bool
    public var parentFolderID: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "folder",
        isExpanded: Bool = true,
        parentFolderID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.isExpanded = isExpanded
        self.parentFolderID = parentFolderID
    }
}

public struct BrowserTab: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var urlString: String
    /// Original URL remembered when pinned/favorited so Arc-style reset works.
    public var pinnedURLString: String?
    public var isPinned: Bool
    public var isFavorite: Bool
    /// When set, this pinned tab belongs inside a Space folder.
    public var folderID: UUID?
    public var createdAt: Date
    public var lastAccessedAt: Date

    public init(
        id: UUID = UUID(),
        title: String = "New Tab",
        urlString: String = "https://www.google.com",
        pinnedURLString: String? = nil,
        isPinned: Bool = false,
        isFavorite: Bool = false,
        folderID: UUID? = nil,
        createdAt: Date = Date(),
        lastAccessedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.pinnedURLString = pinnedURLString ?? ((isPinned || isFavorite) ? urlString : nil)
        self.isPinned = isPinned || (folderID != nil)
        self.isFavorite = isFavorite
        self.folderID = folderID
        self.createdAt = createdAt
        self.lastAccessedAt = lastAccessedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, urlString, pinnedURLString, isPinned, isFavorite, folderID, createdAt, lastAccessedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        urlString = try c.decode(String.self, forKey: .urlString)
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        folderID = try c.decodeIfPresent(UUID.self, forKey: .folderID)
        pinnedURLString = try c.decodeIfPresent(String.self, forKey: .pinnedURLString)
            ?? ((isPinned || isFavorite) ? urlString : nil)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastAccessedAt = try c.decodeIfPresent(Date.self, forKey: .lastAccessedAt) ?? Date()
    }

    public var url: URL? {
        URL(string: urlString)
    }

    public var homeURL: URL? {
        URL(string: pinnedURLString ?? urlString)
    }

    public var displayHost: String {
        URLResolver.host(for: url) ?? urlString
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return displayHost.isEmpty ? "New Tab" : displayHost
    }

    public var canResetToPinnedURL: Bool {
        guard (isPinned || isFavorite), let pinned = pinnedURLString, !pinned.isEmpty else {
            return false
        }
        return pinned != urlString
    }
}

public struct Space: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var iconName: String
    public var primaryColor: RGBAColor
    public var secondaryColor: RGBAColor
    /// Unique identifier for WKWebsiteDataStore(forIdentifier:) to isolate cookies/storage per Space.
    public var profileID: UUID
    public var folders: [TabFolder]
    public var tabs: [BrowserTab]
    public var activeTabID: UUID?
    /// When true, the Space is archived (hidden from the bottom switcher, WebViews unloaded, preserved in Library).
    public var isArchived: Bool
    public var archivedAt: Date?
    /// When true, the Pinned tabs & folders section under the Space header is collapsed.
    public var isPinnedSectionCollapsed: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        iconName: String = "globe",
        primaryColor: RGBAColor = RGBAColor.presets[0].primary,
        secondaryColor: RGBAColor = RGBAColor.presets[0].secondary,
        profileID: UUID = UUID(),
        folders: [TabFolder] = [],
        tabs: [BrowserTab] = [],
        activeTabID: UUID? = nil,
        isArchived: Bool = false,
        archivedAt: Date? = nil,
        isPinnedSectionCollapsed: Bool = false
    ) {
        self.id = id
        self.name = name
        self.iconName = iconName
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.profileID = profileID
        self.folders = folders
        self.tabs = tabs
        self.activeTabID = activeTabID ?? tabs.first?.id
        self.isArchived = isArchived
        self.archivedAt = archivedAt
        self.isPinnedSectionCollapsed = isPinnedSectionCollapsed
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, iconName, primaryColor, secondaryColor, profileID, folders, tabs, activeTabID, isArchived, archivedAt, isPinnedSectionCollapsed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "globe"
        primaryColor = try c.decodeIfPresent(RGBAColor.self, forKey: .primaryColor) ?? RGBAColor.presets[0].primary
        secondaryColor = try c.decodeIfPresent(RGBAColor.self, forKey: .secondaryColor) ?? RGBAColor.presets[0].secondary
        profileID = try c.decodeIfPresent(UUID.self, forKey: .profileID) ?? UUID()
        folders = try c.decodeIfPresent([TabFolder].self, forKey: .folders) ?? []
        tabs = try c.decodeIfPresent([BrowserTab].self, forKey: .tabs) ?? []
        activeTabID = try c.decodeIfPresent(UUID.self, forKey: .activeTabID)
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        archivedAt = try c.decodeIfPresent(Date.self, forKey: .archivedAt)
        isPinnedSectionCollapsed = try c.decodeIfPresent(Bool.self, forKey: .isPinnedSectionCollapsed) ?? false
    }

    public var favoriteTabs: [BrowserTab] {
        tabs.filter { $0.isFavorite }
    }

    /// Top-level pinned tabs (not inside any folder)
    public var topLevelPinnedTabs: [BrowserTab] {
        tabs.filter { $0.isPinned && !$0.isFavorite && $0.folderID == nil }
    }

    /// All pinned tabs (including those inside folders)
    public var pinnedTabs: [BrowserTab] {
        tabs.filter { $0.isPinned && !$0.isFavorite }
    }

    public var todayTabs: [BrowserTab] {
        tabs.filter { !$0.isPinned && !$0.isFavorite }
    }

    public func childFolders(of parentID: UUID?) -> [TabFolder] {
        folders.filter { $0.parentFolderID == parentID }
    }

    public func tabs(inFolder folderID: UUID) -> [BrowserTab] {
        tabs.filter { $0.isPinned && !$0.isFavorite && $0.folderID == folderID }
    }

    /// Flattened visual order for Cmd+1...9 and Cmd+Opt+Up/Down navigation.
    public var orderedVisibleTabs: [BrowserTab] {
        var result: [BrowserTab] = []
        result.append(contentsOf: favoriteTabs)

        if !isPinnedSectionCollapsed {
            result.append(contentsOf: topLevelPinnedTabs)

            func collectFolder(_ folder: TabFolder) {
                guard folder.isExpanded else { return }
                result.append(contentsOf: tabs(inFolder: folder.id))
                for sub in childFolders(of: folder.id) {
                    collectFolder(sub)
                }
            }
            for rootFolder in childFolders(of: nil) {
                collectFolder(rootFolder)
            }
        }
        result.append(contentsOf: todayTabs)
        return result
    }
}
