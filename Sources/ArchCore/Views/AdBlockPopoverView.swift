import SwiftUI

public struct AdBlockPopoverView: View {
    @Bindable public var store: BrowserStore
    @State private var draftFilters: String = ""
    @State private var showCustomFilters: Bool = false

    public init(store: BrowserStore) {
        self.store = store
    }

    private var activeHost: String? {
        store.activeHost
    }

    private var isActiveOnSite: Bool {
        store.adBlockSettings.isActive(forHost: activeHost)
    }

    private var blockedOnPage: Int {
        guard let tab = store.activeTab else { return 0 }
        return store.runtimeState(for: tab.id)?.blockedCount ?? 0
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header & Power Button
            HStack(spacing: 12) {
                Button {
                    if activeHost != nil {
                        store.toggleAdBlockForCurrentSite()
                    } else {
                        store.updateAdBlockSettings { $0.isEnabled.toggle() }
                    }
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(
                            isActiveOnSite ? Color.green : Color.gray.opacity(0.6),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .help(activeHost != nil ? "Toggle Ad Blocker for \(activeHost!)" : "Toggle Ad Blocker globally")

                VStack(alignment: .leading, spacing: 2) {
                    Text("Arch Ad Blocker")
                        .font(.headline)
                    if let host = activeHost {
                        Text(isActiveOnSite ? "Active on \(host)" : "Paused on \(host)")
                            .font(.caption)
                            .foregroundStyle(isActiveOnSite ? .green : .secondary)
                    } else {
                        Text(store.adBlockSettings.isEnabled ? "Protection enabled" : "Protection paused")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(blockedOnPage)")
                        .font(.title3.monospacedDigit().bold())
                    Text("Hidden")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            // Global Master Switch & Filter Categories
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Global Ad Blocker", isOn: Binding(
                    get: { store.adBlockSettings.isEnabled },
                    set: { value in store.updateAdBlockSettings { $0.isEnabled = value } }
                ))
                .font(.subheadline.weight(.medium))

                Group {
                    Toggle("Ad Networks & Banners", isOn: Binding(
                        get: { store.adBlockSettings.blockAds },
                        set: { value in store.updateAdBlockSettings { $0.blockAds = value } }
                    ))
                    Toggle("Trackers & Analytics", isOn: Binding(
                        get: { store.adBlockSettings.blockTrackers },
                        set: { value in store.updateAdBlockSettings { $0.blockTrackers = value } }
                    ))
                    Toggle("Cookie Banners & Annoyances", isOn: Binding(
                        get: { store.adBlockSettings.blockAnnoyances },
                        set: { value in store.updateAdBlockSettings { $0.blockAnnoyances = value } }
                    ))
                }
                .font(.callout)
                .disabled(!store.adBlockSettings.isEnabled)
            }

            HStack {
                Text("WebKit native rules: \(store.compiledRuleCount)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(showCustomFilters ? "Hide Custom Filters" : "Custom Filters…") {
                    showCustomFilters.toggle()
                }
                .font(.caption)
                .buttonStyle(.link)
            }

            if showCustomFilters {
                VStack(alignment: .leading, spacing: 6) {
                    Text("uBlock / ABP style (||domain.com^ or ##.selector)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    TextEditor(text: $draftFilters)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(height: 110)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                        )

                    HStack {
                        Spacer()
                        Button("Apply & Reload") {
                            store.updateAdBlockSettings({ $0.customFilters = draftFilters }, reloadActive: true)
                            store.showToast("Updated AdBlock filters")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 310)
        .onAppear {
            draftFilters = store.adBlockSettings.customFilters
        }
    }
}
