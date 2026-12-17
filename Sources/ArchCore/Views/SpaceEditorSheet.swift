import SwiftUI

public struct SpaceEditorSheet: View {
    @Bindable public var store: BrowserStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var iconName: String = "sparkles"
    @State private var selectedPresetIndex: Int = 0

    private let iconOptions = [
        "sparkles", "briefcase.fill", "globe", "hammer.fill",
        "book.fill", "music.note", "gamecontroller.fill", "terminal.fill",
        "flame.fill", "leaf.fill", "heart.fill", "bolt.fill"
    ]

    public init(store: BrowserStore) {
        self.store = store
    }

    private var editingSpace: Space? {
        guard let id = store.editingSpaceID else { return nil }
        return store.spaces.first(where: { $0.id == id })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editingSpace == nil ? "New Space" : "Edit Space")
                .font(.title3.bold())

            Text("Each Space gets its own isolated WKWebsiteDataStore (cookies & login sessions).")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("Name")
                    .font(.caption.weight(.semibold))
                TextField("e.g. Research, Work, Personal", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Icon")
                    .font(.caption.weight(.semibold))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(iconOptions, id: \.self) { icon in
                        Button {
                            iconName = icon
                        } label: {
                            Image(systemName: icon)
                                .font(.system(size: 15))
                                .frame(width: 34, height: 34)
                                .background(
                                    iconName == icon ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(iconName == icon ? Color.accentColor : .clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Theme Color")
                    .font(.caption.weight(.semibold))
                HStack(spacing: 10) {
                    ForEach(Array(RGBAColor.presets.enumerated()), id: \.offset) { idx, preset in
                        Button {
                            selectedPresetIndex = idx
                        } label: {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [preset.primary.color, preset.secondary.color],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle()
                                        .stroke(.white, lineWidth: selectedPresetIndex == idx ? 2.5 : 0)
                                )
                                .shadow(radius: 2)
                        }
                        .buttonStyle(.plain)
                        .help(preset.name)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(editingSpace == nil ? "Create Space" : "Save") {
                    let preset = RGBAColor.presets[selectedPresetIndex]
                    if let existing = editingSpace {
                        store.updateSpace(
                            id: existing.id,
                            name: name,
                            iconName: iconName,
                            primaryColor: preset.primary,
                            secondaryColor: preset.secondary
                        )
                    } else {
                        store.createSpace(
                            name: name,
                            iconName: iconName,
                            primaryColor: preset.primary,
                            secondaryColor: preset.secondary
                        )
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            if let existing = editingSpace {
                name = existing.name
                iconName = existing.iconName
                if let matchIdx = RGBAColor.presets.firstIndex(where: { $0.primary == existing.primaryColor }) {
                    selectedPresetIndex = matchIdx
                }
            }
        }
    }
}
