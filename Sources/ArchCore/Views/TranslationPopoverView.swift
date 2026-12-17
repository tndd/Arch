import SwiftUI

public struct TranslationPopoverView: View {
    @Bindable public var store: BrowserStore
    @State private var selectedSource: String = "en"
    @State private var selectedTarget: String = "ja"

    public init(store: BrowserStore) {
        self.store = store
    }

    private var activeHost: String? {
        store.activeHost
    }

    private var status: PageTranslationStatus {
        store.activeTabTranslationStatus
    }

    private var isTranslated: Bool {
        if case .translated = status { return true }
        return false
    }

    private var isBusy: Bool {
        switch status {
        case .extracting, .translating: return true
        default: return false
        }
    }

    private var headerTitle: String {
        switch status {
        case .idle:
            return "このページを翻訳しますか？"
        case .extracting:
            return "ページを解析中…"
        case .translating(let completed, let total, _, _):
            return "翻訳中… (\(completed)/\(total))"
        case .translated:
            return "このページは翻訳済みです"
        case .failed:
            return "翻訳できませんでした"
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header row + gear menu for per-site & default behavior settings
            HStack(spacing: 8) {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(headerTitle)
                    .font(.system(size: 14.5, weight: .semibold))
                Spacer()
                settingsGearMenu
            }

            if case .failed(let message) = status {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }

            // Source language picker
            VStack(alignment: .leading, spacing: 5) {
                Text("翻訳元")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("", selection: $selectedSource) {
                    ForEach(TranslationLanguageOption.supportedTargets) { lang in
                        Text(lang.displayName).tag(lang.code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
            }

            // Target language picker
            VStack(alignment: .leading, spacing: 5) {
                Text("翻訳先")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker("", selection: $selectedTarget) {
                    ForEach(TranslationLanguageOption.supportedTargets) { lang in
                        Text(lang.displayName).tag(lang.code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
            }

            // Bottom action buttons (Cancel / Translate or Show Original / Retranslate)
            HStack(spacing: 8) {
                Spacer()

                if isTranslated {
                    Button("原文に戻す") {
                        store.restoreOriginalActiveTab()
                        store.isTranslationPopoverPresented = false
                    }
                    .buttonStyle(.bordered)

                    Button("再翻訳") {
                        store.updateTranslationSettings { $0.targetLanguage = selectedTarget }
                        store.requestPageTranslation(
                            sourceLanguageCode: selectedSource,
                            targetLanguageCode: selectedTarget
                        )
                        store.isTranslationPopoverPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isBusy)
                } else {
                    Button("キャンセル") {
                        store.cancelTranslationPrompt()
                    }
                    .buttonStyle(.bordered)

                    Button("翻訳") {
                        store.updateTranslationSettings { $0.targetLanguage = selectedTarget }
                        store.requestPageTranslation(
                            sourceLanguageCode: selectedSource,
                            targetLanguageCode: selectedTarget
                        )
                        store.isTranslationPopoverPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isBusy || selectedSource.lowercased() == selectedTarget.lowercased())
                }
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 310)
        .onAppear {
            syncInitialLanguages()
        }
    }

    private var settingsGearMenu: some View {
        let currentRule = store.translationSettings.rule(forHost: activeHost)

        return Menu {
            if let host = activeHost {
                Section("\(host) の設定") {
                    Button {
                        store.setSiteTranslationRule(.alwaysTranslate, forHost: host)
                    } label: {
                        Label(
                            "常に翻訳する",
                            systemImage: currentRule == .alwaysTranslate ? "checkmark" : ""
                        )
                    }
                    Button {
                        store.setSiteTranslationRule(.neverTranslate, forHost: host)
                    } label: {
                        Label(
                            "このサイトは翻訳しない",
                            systemImage: currentRule == .neverTranslate ? "checkmark" : ""
                        )
                    }
                    if currentRule != .inheritDefault {
                        Button("デフォルト設定に戻す") {
                            store.setSiteTranslationRule(.inheritDefault, forHost: host)
                        }
                    }
                }
            }

            Section("全体の動作モード") {
                ForEach(TranslationBehavior.allCases) { mode in
                    Button {
                        store.updateTranslationSettings { $0.behavior = mode }
                        store.showToast("Translation mode: \(mode.rawValue)")
                    } label: {
                        Label(
                            mode.label,
                            systemImage: store.translationSettings.behavior == mode ? "checkmark" : ""
                        )
                    }
                }
            }
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Translation Options")
    }

    private func syncInitialLanguages() {
        let target = store.translationSettings.targetLanguage
        selectedTarget = TranslationLanguageOption.supportedTargets.contains(where: { $0.code == target }) ? target : "ja"

        if let detected = store.activeTabDetectedLanguage,
           TranslationLanguageOption.supportedTargets.contains(where: { $0.code.lowercased() == detected.lowercased() }),
           let match = TranslationLanguageOption.supportedTargets.first(where: { $0.code.lowercased() == detected.lowercased() }) {
            selectedSource = match.code
        } else {
            selectedSource = (selectedTarget == "en") ? "ja" : "en"
        }
    }
}
