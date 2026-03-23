import SwiftUI

/// Sidebar showing folders and notebooks with search, create, rename, and delete.
struct SidebarView: View {
    @EnvironmentObject var store: NotebookStore
    @State private var renamingNotebookID: UUID?
    @State private var renameText = ""
    @State private var showNewNotebookAlert = false
    @State private var newNotebookName = ""
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var renamingFolderID: UUID?
    @State private var folderRenameText = ""

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                TextField("Search...", text: $store.searchText)
                    .textFieldStyle(.plain)
                    .font(.callout)
                if !store.searchText.isEmpty {
                    Button {
                        store.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(7)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 6)

            // Notebook list
            if store.notebooks.isEmpty && store.folders.isEmpty && store.searchText.isEmpty {
                // Empty state
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "book.closed")
                        .font(.system(size: 36, weight: .ultraLight))
                        .foregroundStyle(.quaternary)
                    Text("No notebooks yet")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button {
                        showNewNotebookAlert = true
                        newNotebookName = "Untitled Notebook"
                    } label: {
                        Label("New Notebook", systemImage: "plus")
                            .font(.callout)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(selection: Binding(
                    get: { store.selectedNotebookID },
                    set: { id in
                        if let id {
                            store.selectedFolderID = nil
                            store.selectNotebook(id: id)
                        }
                    }
                )) {
                    if !store.searchText.isEmpty {
                        Section("Results") {
                            ForEach(store.filteredNotebooks) { notebook in
                                notebookRow(notebook).tag(notebook.id)
                            }
                        }
                    } else {
                        if !store.folders.isEmpty {
                            Section("Folders") {
                                ForEach(store.folders) { folder in
                                    folderRow(folder)
                                }
                            }
                        }
                        Section(store.folders.isEmpty ? "Notebooks" : "Unfiled") {
                            ForEach(store.unfolderedNotebooks) { notebook in
                                notebookRow(notebook).tag(notebook.id)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }

            Divider()

            // Bottom bar
            HStack(spacing: 8) {
                Menu {
                    Button {
                        showNewNotebookAlert = true
                        newNotebookName = "Untitled Notebook"
                    } label: {
                        Label("New Notebook", systemImage: "doc.badge.plus")
                    }
                    Button {
                        store.createWhiteboard()
                    } label: {
                        Label("New Whiteboard", systemImage: "rectangle.expand.vertical")
                    }
                    Divider()
                    Button {
                        showNewFolderAlert = true
                        newFolderName = "New Folder"
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)

                Spacer()

                if !store.notebooks.isEmpty {
                    Text("\(store.notebooks.count) notebook\(store.notebooks.count == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .alert("New Notebook", isPresented: $showNewNotebookAlert) {
            TextField("Notebook name", text: $newNotebookName)
            Button("Create") {
                let name = newNotebookName.trimmingCharacters(in: .whitespacesAndNewlines)
                store.createNotebook(name: name.isEmpty ? "Untitled Notebook" : name)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a name for the new notebook.")
        }
        .alert("New Folder", isPresented: $showNewFolderAlert) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                store.createFolder(name: name.isEmpty ? "New Folder" : name)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a name for the new folder.")
        }
        .frame(minWidth: 220)
    }

    // MARK: - Folder Row

    @ViewBuilder
    private func folderRow(_ folder: Folder) -> some View {
        DisclosureGroup {
            let notebooks = store.notebooks.filter { folder.notebookIDs.contains($0.id) }
            ForEach(notebooks) { notebook in
                notebookRow(notebook).tag(notebook.id)
            }
            ForEach(folder.subfolders) { subfolder in
                AnyView(folderRow(subfolder))
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(Color(
                        red: folder.colorRed,
                        green: folder.colorGreen,
                        blue: folder.colorBlue
                    ))
                    .font(.callout)

                if renamingFolderID == folder.id {
                    TextField("Name", text: $folderRenameText)
                        .onSubmit {
                            let name = folderRenameText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !name.isEmpty { store.renameFolder(id: folder.id, newName: name) }
                            renamingFolderID = nil
                        }
                        .textFieldStyle(.plain)
                        .font(.callout.weight(.medium))
                } else {
                    Text(folder.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                }

                Spacer()

                if !folder.notebookIDs.isEmpty {
                    Text("\(folder.notebookIDs.count)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.secondary.opacity(0.1)))
                }
            }
            .contextMenu {
                Button("Rename") {
                    renamingFolderID = folder.id
                    folderRenameText = folder.name
                }
                Button("Add Subfolder") {
                    store.createFolder(name: "New Folder", parentID: folder.id)
                }
                Divider()
                Button("Delete", role: .destructive) {
                    store.deleteFolder(id: folder.id)
                }
            }
        }
    }

    // MARK: - Notebook Row

    @ViewBuilder
    private func notebookRow(_ notebook: Notebook) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(
                    red: notebook.coverColorRed,
                    green: notebook.coverColorGreen,
                    blue: notebook.coverColorBlue
                ))
                .frame(width: 6, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                if renamingNotebookID == notebook.id {
                    TextField("Name", text: $renameText)
                        .onSubmit { commitRename(id: notebook.id) }
                        .textFieldStyle(.plain)
                    .font(.callout.weight(.medium))
                } else {
                    HStack(spacing: 4) {
                        Text(notebook.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        if notebook.isWhiteboardMode {
                            Text("WB")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.4)))
                        }
                    }
                }

                HStack(spacing: 4) {
                    Text("\(notebook.pageCount) pg")
                    Text("\u{00B7}")
                    Text(formatDate(notebook.modifiedAt))
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Rename") {
                renamingNotebookID = notebook.id
                renameText = notebook.name
            }
            if !store.folders.isEmpty {
                Menu("Move to Folder") {
                    Button("Unfiled") {
                        store.moveNotebookToFolder(notebookID: notebook.id, folderID: nil)
                    }
                    Divider()
                    ForEach(store.folders) { folder in
                        Button(folder.name) {
                            store.moveNotebookToFolder(notebookID: notebook.id, folderID: folder.id)
                        }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) {
                store.deleteNotebook(id: notebook.id)
            }
        }
    }

    private func commitRename(id: UUID) {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { store.renameNotebook(id: id, newName: name) }
        renamingNotebookID = nil
    }

    private func formatDate(_ date: Date) -> String {
        let cal = Calendar.current
        let now = Date()
        if cal.isDateInToday(date) {
            let fmt = DateFormatter()
            fmt.timeStyle = .short
            fmt.dateStyle = .none
            return fmt.string(from: date)
        } else if cal.isDateInYesterday(date) {
            return "Yesterday"
        } else if let daysAgo = cal.dateComponents([.day], from: date, to: now).day, daysAgo < 7 {
            let fmt = DateFormatter()
            fmt.dateFormat = "EEEE"
            return fmt.string(from: date)
        } else {
            let fmt = DateFormatter()
            fmt.dateStyle = .short
            fmt.timeStyle = .none
            return fmt.string(from: date)
        }
    }
}
