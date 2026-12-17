import Foundation

public struct AdBlockSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var blockAds: Bool
    public var blockTrackers: Bool
    public var blockAnnoyances: Bool
    public var disabledDomains: Set<String>
    /// Simple uBlock/ABP-style custom rules (one per line):
    /// - `||ads.example.com^` -> block domain
    /// - `##.ad-banner` -> hide CSS selector
    /// - `example.com##.promo` -> hide CSS selector on specific domain
    /// - `! comment` -> ignored
    public var customFilters: String

    public init(
        isEnabled: Bool = true,
        blockAds: Bool = true,
        blockTrackers: Bool = true,
        blockAnnoyances: Bool = true,
        disabledDomains: Set<String> = [],
        customFilters: String = """
        ! Custom filters (uBlock / ABP style)
        ! Example: ||doubleclick.net^
        ! Example: ##.sponsored-content
        """
    ) {
        self.isEnabled = isEnabled
        self.blockAds = blockAds
        self.blockTrackers = blockTrackers
        self.blockAnnoyances = blockAnnoyances
        self.disabledDomains = disabledDomains
        self.customFilters = customFilters
    }

    public func isActive(forHost host: String?) -> Bool {
        guard isEnabled else { return false }
        guard let host = host?.lowercased(), !host.isEmpty else { return true }
        return !disabledDomains.contains(host)
    }
}

public enum DarkModeStrategy: String, Codable, CaseIterable, Identifiable, Sendable {
    case dynamic = "Dynamic"
    case filter = "Filter"

    public var id: String { rawValue }

    public var description: String {
        switch self {
        case .dynamic:
            return "Smart inversion with media/image protection & dark scrollbars"
        case .filter:
            return "Classic CSS invert + hue-rotate filter"
        }
    }
}

public struct DarkModeSiteConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var strategy: DarkModeStrategy
    /// 50...150 (100 = default)
    public var brightness: Double
    /// 50...150 (100 = default)
    public var contrast: Double
    /// 0...100 (0 = default)
    public var sepia: Double
    /// 0...100 (0 = default)
    public var grayscale: Double
    public var customCSS: String

    public init(
        isEnabled: Bool = false,
        strategy: DarkModeStrategy = .dynamic,
        brightness: Double = 100,
        contrast: Double = 100,
        sepia: Double = 0,
        grayscale: Double = 0,
        customCSS: String = ""
    ) {
        self.isEnabled = isEnabled
        self.strategy = strategy
        self.brightness = brightness
        self.contrast = contrast
        self.sepia = sepia
        self.grayscale = grayscale
        self.customCSS = customCSS
    }
}

public struct DarkModeSettings: Codable, Equatable, Sendable {
    public var global: DarkModeSiteConfig
    public var siteOverrides: [String: DarkModeSiteConfig]

    public init(
        global: DarkModeSiteConfig = DarkModeSiteConfig(isEnabled: false),
        siteOverrides: [String: DarkModeSiteConfig] = [:]
    ) {
        self.global = global
        self.siteOverrides = siteOverrides
    }

    public func effectiveConfig(forHost host: String?) -> DarkModeSiteConfig {
        guard let host = host?.lowercased(), !host.isEmpty,
              let override = siteOverrides[host] else {
            return global
        }
        return override
    }

    public func hasOverride(forHost host: String?) -> Bool {
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        return siteOverrides[host] != nil
    }
}

public struct AppearanceSettings: Codable, Equatable, Sendable {
    public static let currentCalibrationVersion = 2

    /// Sidebar tab/folder label font size in points (default 15.0pt, range 11...20).
    public var sidebarFontSize: Double
    /// Global sidebar UI density/size multiplier (1.0 = 100% calibrated to previous 120% look).
    public var uiScale: Double
    /// Number of columns in the Favorites tile grid (2, 3, or 4).
    public var favoriteColumns: Int
    /// Outer bezel thickness around the web canvas in points (default 6pt).
    public var bezelThickness: Double
    /// Default web page zoom factor (1.0 = 100%, range 0.5...3.0).
    public var defaultPageZoom: Double
    /// Use floating overlay scrollbars instead of dedicated scrollbar lanes on web pages.
    public var useOverlayScrollbars: Bool
    /// Default target language code for on-device page translation (e.g. "ja", "en").
    public var translationTargetLanguage: String
    /// Tracks UI scale calibration migrations so old saved states automatically adopt the new 100% baseline.
    public var calibrationVersion: Int

    public init(
        sidebarFontSize: Double = 15.0,
        uiScale: Double = 1.0,
        favoriteColumns: Int = 2,
        bezelThickness: Double = 6.0,
        defaultPageZoom: Double = 1.0,
        useOverlayScrollbars: Bool = true,
        translationTargetLanguage: String = "ja",
        calibrationVersion: Int = AppearanceSettings.currentCalibrationVersion
    ) {
        self.sidebarFontSize = sidebarFontSize
        self.uiScale = uiScale
        self.favoriteColumns = favoriteColumns
        self.bezelThickness = bezelThickness
        self.defaultPageZoom = defaultPageZoom
        self.useOverlayScrollbars = useOverlayScrollbars
        self.translationTargetLanguage = translationTargetLanguage
        self.calibrationVersion = calibrationVersion
    }

    private enum CodingKeys: String, CodingKey {
        case sidebarFontSize, uiScale, favoriteColumns, bezelThickness, defaultPageZoom, useOverlayScrollbars, translationTargetLanguage, calibrationVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let savedVersion = try c.decodeIfPresent(Int.self, forKey: .calibrationVersion) ?? 1
        let decodedFont = try c.decodeIfPresent(Double.self, forKey: .sidebarFontSize) ?? 15.0
        let decodedScale = try c.decodeIfPresent(Double.self, forKey: .uiScale) ?? 1.0

        if savedVersion < Self.currentCalibrationVersion {
            // Migrate legacy saved scale so the previous 120% feel becomes the new 100% baseline
            // and adopt the new 15pt default sidebar font size.
            let migratedScale = abs(decodedScale - 1.2) < 0.05 ? 1.0 : max(0.75, min(1.30, (decodedScale / 1.2 * 20).rounded() / 20))
            self.uiScale = migratedScale
            self.sidebarFontSize = decodedFont <= 14.5 ? 15.0 : decodedFont
        } else {
            self.uiScale = decodedScale
            self.sidebarFontSize = decodedFont
        }

        self.favoriteColumns = try c.decodeIfPresent(Int.self, forKey: .favoriteColumns) ?? 2
        self.bezelThickness = try c.decodeIfPresent(Double.self, forKey: .bezelThickness) ?? 6.0
        self.defaultPageZoom = try c.decodeIfPresent(Double.self, forKey: .defaultPageZoom) ?? 1.0
        self.useOverlayScrollbars = try c.decodeIfPresent(Bool.self, forKey: .useOverlayScrollbars) ?? true
        self.translationTargetLanguage = try c.decodeIfPresent(String.self, forKey: .translationTargetLanguage) ?? "ja"
        self.calibrationVersion = Self.currentCalibrationVersion
    }
}

