import SwiftUI

public struct SettingsView: View {
    @Bindable public var store: BrowserStore

    public init(store: BrowserStore) {
        self.store = store
    }

    public var body: some View {
        TabView {
            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }

            ScrollView {
                AdBlockPopoverView(store: store)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            }
            .tabItem {
                Label("Ad Blocker", systemImage: "shield.lefthalf.filled")
            }

            ScrollView {
                DarkModePopoverView(store: store)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
            }
            .tabItem {
                Label("Dark Mode", systemImage: "moon.fill")
            }
        }
        .frame(width: 460, height: 420)
    }

    private var appearanceTab: some View {
        Form {
            Section("Sidebar Typography & Density") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Sidebar Font Size")
                        Spacer()
                        Text("\(String(format: "%.1f", store.appearanceSettings.sidebarFontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { store.appearanceSettings.sidebarFontSize },
                            set: { val in store.updateAppearance { $0.sidebarFontSize = val } }
                        ),
                        in: 11.0...20.0,
                        step: 0.5
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("UI Size")
                        Spacer()
                        Text("\(Int((store.appearanceSettings.uiScale * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { store.appearanceSettings.uiScale },
                            set: { val in store.updateAppearance { $0.uiScale = val } }
                        ),
                        in: 0.75...1.30,
                        step: 0.05
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Default Page Zoom")
                        Spacer()
                        Text("\(Int((store.appearanceSettings.defaultPageZoom * 100).rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { store.appearanceSettings.defaultPageZoom },
                            set: { val in store.updateAppearance { $0.defaultPageZoom = val } }
                        ),
                        in: 0.50...2.00,
                        step: 0.05
                    )
                }
            }

            Section("Layout") {
                Picker("Favorites Columns", selection: Binding(
                    get: { store.appearanceSettings.favoriteColumns },
                    set: { cols in store.updateAppearance { $0.favoriteColumns = cols } }
                )) {
                    Text("2 Columns").tag(2)
                    Text("3 Columns").tag(3)
                    Text("4 Columns").tag(4)
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Window Frame Bezel")
                        Spacer()
                        Text("\(Int(store.appearanceSettings.bezelThickness.rounded())) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { store.appearanceSettings.bezelThickness },
                            set: { val in store.updateAppearance { $0.bezelThickness = val } }
                        ),
                        in: 3.0...10.0,
                        step: 1.0
                    )
                }

                Toggle("Floating Overlay Scrollbars", isOn: Binding(
                    get: { store.appearanceSettings.useOverlayScrollbars },
                    set: { enabled in store.updateAppearance { $0.useOverlayScrollbars = enabled } }
                ))

                Picker("Translate To (On-Device)", selection: Binding(
                    get: { store.appearanceSettings.translationTargetLanguage },
                    set: { code in store.updateAppearance { $0.translationTargetLanguage = code } }
                )) {
                    ForEach(TranslationLanguageOption.supportedTargets) { lang in
                        Text(lang.displayName).tag(lang.code)
                    }
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Defaults") {
                        store.resetAppearanceToDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(.vertical, 4)
    }
}
