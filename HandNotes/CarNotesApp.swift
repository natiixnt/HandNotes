import SwiftUI

@main
struct CarNotesApp: App {
    @StateObject private var store = NotebookStore()

    var body: some Scene {
        WindowGroup("car") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 1000, minHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Notebook") {
                    store.createNotebook()
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("New Page") {
                    store.addPage()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("New Whiteboard") {
                    store.createWhiteboard()
                }
                .keyboardShortcut("n", modifiers: [.command, .option])

                Button("New Folder") {
                    store.createFolder()
                }
                .keyboardShortcut("n", modifiers: [.command, .option, .shift])
            }

            CommandGroup(after: .importExport) {
                Button("Export as PDF...") {
                    exportCurrentNotebook()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Export as Image...") {
                    exportCurrentPageAsImage()
                }

                Divider()

                Button("Import PDF...") {
                    importPDF()
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") {
                    NotificationCenter.default.post(name: .undoAction, object: nil)
                }
                .keyboardShortcut("z", modifiers: [.command])

                Button("Redo") {
                    NotificationCenter.default.post(name: .redoAction, object: nil)
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
            }

            CommandGroup(after: .toolbar) {
                Button("Add Text Box") {
                    NotificationCenter.default.post(name: .addTextBox, object: nil)
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

                Divider()

                Menu("Page Template") {
                    ForEach(PageTemplate.allCases, id: \.self) { template in
                        Button(template.rawValue) {
                            store.setPageTemplate(template)
                        }
                    }
                }
            }

            CommandGroup(after: .textEditing) {
                Button("Search Notes...") {
                    NotificationCenter.default.post(name: .searchNotes, object: nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            }
        }
    }

    private func exportCurrentNotebook() {
        guard let notebook = store.selectedNotebook else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(notebook.name).pdf"
        panel.begin { response in
            if response == .OK, let url = panel.url {
                PDFExporter.export(notebook: notebook, to: url)
            }
        }
    }

    private func exportCurrentPageAsImage() {
        guard let page = store.currentPage else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "page.png"
        panel.begin { response in
            if response == .OK, let url = panel.url {
                PDFExporter.exportPageAsImage(page, to: url)
            }
        }
    }

    private func importPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.begin { response in
            if response == .OK, let url = panel.url {
                let pages = PDFImporter.importPDF(from: url)
                Task { @MainActor in
                    if store.selectedNotebookID == nil {
                        store.createNotebook(name: url.deletingPathExtension().lastPathComponent)
                    }
                    store.importPDFPages(pages)
                }
            }
        }
    }
}

extension Notification.Name {
    static let undoAction = Notification.Name("CarNotes.undoAction")
    static let redoAction = Notification.Name("CarNotes.redoAction")
    static let searchNotes = Notification.Name("CarNotes.searchNotes")
    static let addTextBox = Notification.Name("CarNotes.addTextBox")
}
