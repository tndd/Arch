import SwiftUI

public struct DarkModePopoverView: View {
    @Bindable public var store: BrowserStore
    @State private var scope: Scope = .site
    @State private var showCustomCSS: Bool = false

    private enum Scope: String, CaseIterable, Identifiable {
        case site = "This Site"
        case global = "Global"
        var id: String { rawValue }
    }

    public init(store: BrowserStore) {
        self.store = store
    }

    private var activeHost: String? {
        store.activeHost
    }

    private var isEditingSite: Bool {
        scope == .site && activeHost != nil
    }

    private var currentConfig: DarkModeSiteConfig {
        if isEditingSite {
            return store.darkModeSettings.effectiveConfig(forHost: activeHost)
        }
        return store.darkModeSettings.global
    }

    private func mutateCurrent(_ transform: @escaping (inout DarkModeSiteConfig) -> Void) {
        if isEditingSite {
            store.updateDarkModeForCurrentSite(transform)
        } else {
            store.updateDarkModeGlobal(transform)
        }
    }

    private var isVisuallyActive: Bool {
        currentConfig.isActive(systemIsDark: store.isSystemDarkMode)
    }

    private var activationSummary: String {
        switch currentConfig.activation {
        case .off:
            return "Forced Dark Mode is off"
        case .auto:
            return store.isSystemDarkMode
                ? "Follows macOS appearance — active (System Dark)"
                : "Follows macOS appearance — paused (System Light)"
        case .on:
            return "Always active regardless of macOS appearance"
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(
                        "Forced Dark Mode",
                        systemImage: currentConfig.activation == .auto
                            ? "circle.lefthalf.filled"
                            : (isVisuallyActive ? "moon.fill" : "moon")
                    )
                    .font(.headline)
                    Spacer()
                }

                Picker("Activation", selection: Binding(
                    get: { currentConfig.activation },
                    set: { value in mutateCurrent { $0.activation = value } }
                )) {
                    ForEach(DarkModeActivation.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(activationSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let host = activeHost {
                VStack(alignment: .leading, spacing: 6) {
                    Picker("Scope", selection: $scope) {
                        Text(host).tag(Scope.site)
                        Text("Global").tag(Scope.global)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if scope == .site && store.darkModeSettings.hasOverride(forHost: host) {
                        HStack {
                            Text("Using site-specific settings")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Reset to Global") {
                                store.resetDarkModeOverrideForCurrentSite()
                            }
                            .font(.caption2)
                            .buttonStyle(.link)
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Mode")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Picker("Mode", selection: Binding(
                        get: { currentConfig.strategy },
                        set: { value in mutateCurrent { $0.strategy = value } }
                    )) {
                        ForEach(DarkModeStrategy.allCases) { strategy in
                            Text(strategy.rawValue).tag(strategy)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                }

                sliderRow(
                    title: "Brightness",
                    value: currentConfig.brightness,
                    range: 50...150,
                    unit: "%"
                ) { newValue in
                    mutateCurrent { $0.brightness = newValue }
                }

                sliderRow(
                    title: "Contrast",
                    value: currentConfig.contrast,
                    range: 50...150,
                    unit: "%"
                ) { newValue in
                    mutateCurrent { $0.contrast = newValue }
                }

                sliderRow(
                    title: "Sepia",
                    value: currentConfig.sepia,
                    range: 0...100,
                    unit: "%"
                ) { newValue in
                    mutateCurrent { $0.sepia = newValue }
                }

                sliderRow(
                    title: "Grayscale",
                    value: currentConfig.grayscale,
                    range: 0...100,
                    unit: "%"
                ) { newValue in
                    mutateCurrent { $0.grayscale = newValue }
                }
            }
            .disabled(!currentConfig.isEnabled)
            .opacity(currentConfig.isEnabled ? 1.0 : 0.5)

            HStack {
                Button("Reset Sliders") {
                    mutateCurrent {
                        $0.brightness = 100
                        $0.contrast = 100
                        $0.sepia = 0
                        $0.grayscale = 0
                    }
                }
                .font(.caption)
                .buttonStyle(.borderless)

                Spacer()

                Button(showCustomCSS ? "Hide Custom CSS" : "Custom CSS…") {
                    showCustomCSS.toggle()
                }
                .font(.caption)
                .buttonStyle(.link)
            }

            if showCustomCSS {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Injected immediately when Dark Mode is active:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    TextEditor(text: Binding(
                        get: { currentConfig.customCSS },
                        set: { newValue in mutateCurrent { $0.customCSS = newValue } }
                    ))
                    .font(.system(size: 11, design: .monospaced))
                    .frame(height: 80)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                }
            }
        }
        .padding(16)
        .frame(width: 310)
        .onAppear {
            scope = activeHost != nil ? .site : .global
        }
    }

    private func sliderRow(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        unit: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption)
                Spacer()
                Text("\(Int(value.rounded()))\(unit)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(
                    get: { value },
                    set: { onChange($0) }
                ),
                in: range,
                step: 1
            )
            .controlSize(.small)
        }
    }
}
