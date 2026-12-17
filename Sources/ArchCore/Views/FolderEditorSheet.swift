import SwiftUI

public struct FolderEditorSheet: View {
    @Bindable public var store: BrowserStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @FocusState private var isFieldFocused: Bool

    public init(store: BrowserStore) {
        self.store = store
    }

    private var editingFolder: TabFolder? {
        guard let id = store.editingFolderID else { return nil }
        return store.activeSpace.folders.first(where: { $0.id == id })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(editingFolder == nil ? "New Folder" : "Rename Folder")
                .font(.title3.bold())

            TextField("Folder name (e.g. Main, AI, Desk)", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isFieldFocused)
                .onSubmit {
                    commit()
                }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(editingFolder == nil ? "Create" : "Rename") {
                    commit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 300)
        .onAppear {
            if let existing = editingFolder {
                name = existing.name
            } else {
                name = ""
            }
            DispatchQueue.main.async {
                isFieldFocused = true
            }
        }
    }

    private func commit() {
        if let existing = editingFolder {
            store.renameFolder(id: existing.id, name: name)
        } else {
            store.createFolder(name: name, parentFolderID: store.newFolderParentID)
        }
        dismiss()
    }
}
