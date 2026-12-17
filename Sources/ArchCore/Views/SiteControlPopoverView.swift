import SwiftUI

public struct SiteControlPopoverView: View {
    @Bindable public var store: BrowserStore
    @State private var activeTab: SectionTab = .overview

    private enum SectionTab: String, CaseIterable, Identifiable {
        case overview = "Site"
        case adBlock = "AdBlock"
        case darkMode = "Dark"
        var id: String { rawValue }
    }

    public init(store: BrowserStore) {
        self.store = store
    }

    private var activeHost: String? {
        store.activeHost
    }

    private var isAdBlockActive: Bool {
        store.adBlockSettings.isActive(forHost: activeHost)
    }

    private var isDarkModeActive: Bool {
        store.darkModeSettings.effectiveConfig(forHost: activeHost).isEnabled
    }

    private var blockedOnPage: Int {
        guard let tab = store.activeTab else { return 0 }
        return store.runtimeState(for: tab.id)?.blockedCount ?? 0
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Segmented Switcher (Site Control Center + Extensions)
            Picker("", selection: $activeTab) {
                ForEach(SectionTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider()

            switch activeTab {
            case .overview:
                overviewContent
            case .adBlock:
                AdBlockPopoverView(store: store)
            case .darkMode:
                DarkModePopoverView(store: store)
            }
        }
        .frame(width: 316)
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Site Header
            HStack(spacing: 10) {
                FaviconView(
                    host: activeHost,
                    fallbackText: store.activeTab?.displayTitle ?? "A",
                    size: 20
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text(activeHost ?? "No Active Site")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(store.activeURLString.hasPrefix("https://") ? "Secure connection (HTTPS)" : (store.activeURLString.isEmpty ? "Open a webpage" : "Standard connection"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            // Quick Site Actions
            HStack(spacing: 8) {
                Button {
                    store.copyCurrentURL()
                } label: {
                    Label("Copy URL", systemImage: "link")
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.activeURLString.isEmpty)

                Button {
                    store.openCurrentInSafari()
                } label: {
                    Label("Open in Safari", systemImage: "safari")
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(store.activeURL == nil)
            }

            // Page Zoom Quick Control
            HStack(spacing: 8) {
                Text("Page Zoom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.zoomOutActiveTab()
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 22, height: 18)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Zoom Out (⌘-)")

                Button("\(Int((store.activePageZoom * 100).rounded()))%") {
                    store.resetZoomActiveTab()
                }
                .font(.caption.monospacedDigit())
                .buttonStyle(.borderless)
                .frame(minWidth: 42)
                .help("Reset Zoom (⌘0)")

                Button {
                    store.zoomInActiveTab()
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 22, height: 18)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Zoom In (⌘+)")
            }

            Divider()

            Text("EXTENSIONS")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)

            // Ad Blocker Extension Row
            HStack(spacing: 10) {
                Image(systemName: isAdBlockActive ? "shield.lefthalf.filled" : "shield.slash")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isAdBlockActive ? .green : .secondary)
                    .frame(width: 26, height: 26)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Arch Ad Blocker")
                        .font(.system(size: 12.5, weight: .medium))
                    Text(isAdBlockActive ? "Active • \(blockedOnPage) blocked on page" : "Paused on this site")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { isAdBlockActive },
                    set: { _ in store.toggleAdBlockForCurrentSite() }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)

                Button {
                    activeTab = .adBlock
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Configure Ad Blocker")
            }

            // Forced Dark Mode Extension Row
            HStack(spacing: 10) {
                Image(systemName: isDarkModeActive ? "moon.fill" : "moon")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isDarkModeActive ? .yellow : .secondary)
                    .frame(width: 26, height: 26)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

                VStack(alignment: .leading, spacing: 1) {
                    Text("Forced Dark Mode")
                        .font(.system(size: 12.5, weight: .medium))
                    Text(isDarkModeActive ? "Active (Dark Reader mode)" : "Off")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { isDarkModeActive },
                    set: { _ in store.toggleDarkModeQuick() }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)

                Button {
                    activeTab = .darkMode
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Adjust Dark Mode sliders")
            }

            // Local On-Device Page Translation Row
            translationControlRow
        }
        .padding(14)
    }

    private var translationControlRow: some View {
        let status = store.activeTabTranslationStatus
        let isTranslated: Bool = {
            if case .translated = status { return true }
            return false
        }()
        let isBusy: Bool = {
            switch status {
            case .extracting, .translating: return true
            default: return false
            }
        }()

        return HStack(spacing: 10) {
            Image(systemName: "translate")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(isTranslated ? .blue : .secondary)
                .frame(width: 26, height: 26)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 1) {
                Text("Local Translate")
                    .font(.system(size: 12.5, weight: .medium))
                Picker("", selection: Binding(
                    get: { store.appearanceSettings.translationTargetLanguage },
                    set: { code in store.updateAppearance { $0.translationTargetLanguage = code } }
                )) {
                    ForEach(TranslationLanguageOption.supportedTargets) { lang in
                        Text(lang.displayName).tag(lang.code)
                    }
                }
                .labelsHidden()
                .controlSize(.mini)
                .frame(maxWidth: 140, alignment: .leading)
            }

            Spacer()

            if isBusy {
                ProgressView()
                    .controlSize(.small)
            } else if isTranslated {
                Button("Original") {
                    store.restoreOriginalActiveTab()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Button("Translate") {
                    store.requestPageTranslation()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(store.activeURL == nil)
            }
        }
    }
}
