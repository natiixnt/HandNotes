import Foundation
import SwiftUI
import Combine

/// Manages persistence of notebooks, folders, and all related state.
/// Notebooks are saved as JSON files in the app's Application Support directory.
@MainActor
class NotebookStore: ObservableObject {
    @Published var notebooks: [Notebook] = []
    @Published var folders: [Folder] = []
    @Published var selectedNotebookID: UUID?
    @Published var selectedFolderID: UUID?
    @Published var currentPageIndex: Int = 0
    @Published var searchText: String = ""
    @Published var defaultTemplate: PageTemplate = .blank
    @Published var editingTextOverlayID: UUID?

    private var saveSubject = PassthroughSubject<Void, Never>()
    private var cancellables = Set<AnyCancellable>()

    var filteredNotebooks: [Notebook] {
        let base: [Notebook]
        if let folderID = selectedFolderID,
           let folder = findFolder(id: folderID) {
            base = notebooks.filter { folder.notebookIDs.contains($0.id) }
        } else {
            base = notebooks
        }
        if searchText.isEmpty { return base }
        return base.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    /// Returns notebooks not assigned to any folder.
    var unfolderedNotebooks: [Notebook] {
        let allFolderNotebookIDs = allNotebookIDsInFolders(folders)
        return notebooks.filter { !allFolderNotebookIDs.contains($0.id) }
    }

    var selectedNotebook: Notebook? {
        get {
            guard let id = selectedNotebookID else { return nil }
            return notebooks.first { $0.id == id }
        }
        set {
            guard let newValue = newValue,
                  let index = notebooks.firstIndex(where: { $0.id == newValue.id }) else { return }
            notebooks[index] = newValue
        }
    }

    var currentPage: Page? {
        get {
            guard let notebook = selectedNotebook,
                  currentPageIndex >= 0,
                  currentPageIndex < notebook.pages.count else { return nil }
            return notebook.pages[currentPageIndex]
        }
        set {
            guard let newValue = newValue,
                  let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
                  currentPageIndex >= 0,
                  currentPageIndex < notebooks[notebookIndex].pages.count else { return }
            notebooks[notebookIndex].pages[currentPageIndex] = newValue
            notebooks[notebookIndex].modifiedAt = Date()
        }
    }

    private var storageURL: URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        let appDir = appSupport.appendingPathComponent("CarNotes", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        return appDir
    }

    init() {
        loadNotebooks()
        loadFolders()
        setupAutoSave()
    }

    private func setupAutoSave() {
        saveSubject
            .debounce(for: .seconds(2), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                self?.saveNotebooks()
                self?.saveFolders()
            }
            .store(in: &cancellables)
    }

    func triggerAutoSave() {
        let enabled = UserDefaults.standard.object(forKey: "autoSaveEnabled") as? Bool ?? true
        guard enabled else { return }
        saveSubject.send()
    }

    // MARK: - Notebook Operations

    func createNotebook(name: String = "Untitled Notebook", template: PageTemplate? = nil) {
        let colors: [(Double, Double, Double)] = [
            (0.259, 0.459, 0.976),
            (0.914, 0.263, 0.208),
            (0.180, 0.800, 0.443),
            (0.945, 0.620, 0.082),
            (0.608, 0.318, 0.878),
            (0.086, 0.627, 0.522)
        ]
        let color = colors.randomElement() ?? colors[0]
        let pageTemplate = template ?? defaultTemplate
        let notebook = Notebook(
            name: name,
            pages: [Page(template: pageTemplate)],
            coverColorRed: color.0,
            coverColorGreen: color.1,
            coverColorBlue: color.2
        )
        notebooks.insert(notebook, at: 0)
        selectedNotebookID = notebook.id
        currentPageIndex = 0
        saveNotebooks()
    }

    func createWhiteboard(name: String = "Whiteboard") {
        let notebook = Notebook(
            name: name,
            pages: [Page(template: .blank)],
            coverColorRed: 0.95,
            coverColorGreen: 0.95,
            coverColorBlue: 0.95,
            isWhiteboardMode: true
        )
        notebooks.insert(notebook, at: 0)
        selectedNotebookID = notebook.id
        currentPageIndex = 0
        saveNotebooks()
    }

    func deleteNotebook(id: UUID) {
        notebooks.removeAll { $0.id == id }
        // Remove from any folders
        removeFolderNotebookID(id, from: &folders)
        if selectedNotebookID == id {
            selectedNotebookID = notebooks.first?.id
            currentPageIndex = 0
        }
        saveNotebooks()
        saveFolders()
    }

    func renameNotebook(id: UUID, newName: String) {
        guard let index = notebooks.firstIndex(where: { $0.id == id }) else { return }
        notebooks[index].name = newName
        notebooks[index].modifiedAt = Date()
        saveNotebooks()
    }

    func selectNotebook(id: UUID) {
        selectedNotebookID = id
        currentPageIndex = 0
    }

    // MARK: - Folder Operations

    func createFolder(name: String = "New Folder", parentID: UUID? = nil) {
        let folder = Folder(name: name)
        if let parentID = parentID {
            addSubfolder(folder, toParent: parentID, in: &folders)
        } else {
            folders.append(folder)
        }
        saveFolders()
    }

    func deleteFolder(id: UUID) {
        removeFolderRecursive(id: id, from: &folders)
        saveFolders()
    }

    func renameFolder(id: UUID, newName: String) {
        renameFolderRecursive(id: id, newName: newName, in: &folders)
        saveFolders()
    }

    func moveNotebookToFolder(notebookID: UUID, folderID: UUID?) {
        // Remove from all folders first
        removeFolderNotebookID(notebookID, from: &folders)
        // Add to target folder
        if let folderID = folderID {
            addNotebookToFolder(notebookID: notebookID, folderID: folderID, in: &folders)
        }
        saveFolders()
    }

    private func findFolder(id: UUID) -> Folder? {
        findFolderRecursive(id: id, in: folders)
    }

    private func findFolderRecursive(id: UUID, in folders: [Folder]) -> Folder? {
        for folder in folders {
            if folder.id == id { return folder }
            if let found = findFolderRecursive(id: id, in: folder.subfolders) { return found }
        }
        return nil
    }

    private func addSubfolder(_ folder: Folder, toParent parentID: UUID, in folders: inout [Folder]) {
        for i in folders.indices {
            if folders[i].id == parentID {
                folders[i].subfolders.append(folder)
                return
            }
            addSubfolder(folder, toParent: parentID, in: &folders[i].subfolders)
        }
    }

    private func removeFolderRecursive(id: UUID, from folders: inout [Folder]) {
        folders.removeAll { $0.id == id }
        for i in folders.indices {
            removeFolderRecursive(id: id, from: &folders[i].subfolders)
        }
    }

    private func renameFolderRecursive(id: UUID, newName: String, in folders: inout [Folder]) {
        for i in folders.indices {
            if folders[i].id == id {
                folders[i].name = newName
                folders[i].modifiedAt = Date()
                return
            }
            renameFolderRecursive(id: id, newName: newName, in: &folders[i].subfolders)
        }
    }

    private func removeFolderNotebookID(_ notebookID: UUID, from folders: inout [Folder]) {
        for i in folders.indices {
            folders[i].notebookIDs.removeAll { $0 == notebookID }
            removeFolderNotebookID(notebookID, from: &folders[i].subfolders)
        }
    }

    private func addNotebookToFolder(notebookID: UUID, folderID: UUID, in folders: inout [Folder]) {
        for i in folders.indices {
            if folders[i].id == folderID {
                if !folders[i].notebookIDs.contains(notebookID) {
                    folders[i].notebookIDs.append(notebookID)
                }
                return
            }
            addNotebookToFolder(notebookID: notebookID, folderID: folderID, in: &folders[i].subfolders)
        }
    }

    private func allNotebookIDsInFolders(_ folders: [Folder]) -> Set<UUID> {
        var ids = Set<UUID>()
        for folder in folders {
            ids.formUnion(folder.notebookIDs)
            ids.formUnion(allNotebookIDsInFolders(folder.subfolders))
        }
        return ids
    }

    // MARK: - Page Operations

    func addPage(template: PageTemplate? = nil) {
        guard let index = notebooks.firstIndex(where: { $0.id == selectedNotebookID }) else { return }
        let pageTemplate = template ?? notebooks[index].pages.last?.template ?? defaultTemplate
        let newPage = Page(template: pageTemplate)
        notebooks[index].pages.append(newPage)
        notebooks[index].modifiedAt = Date()
        currentPageIndex = notebooks[index].pages.count - 1
        saveNotebooks()
    }

    func deletePage(at pageIndex: Int) {
        guard let index = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              notebooks[index].pages.count > 1 else { return }
        notebooks[index].pages.remove(at: pageIndex)
        notebooks[index].modifiedAt = Date()
        if currentPageIndex >= notebooks[index].pages.count {
            currentPageIndex = notebooks[index].pages.count - 1
        }
        saveNotebooks()
    }

    func setPageTemplate(_ template: PageTemplate) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].template = template
        notebooks[notebookIndex].modifiedAt = Date()
        triggerAutoSave()
    }

    func goToNextPage() {
        guard let notebook = selectedNotebook,
              currentPageIndex < notebook.pages.count - 1 else { return }
        currentPageIndex += 1
    }

    func goToPreviousPage() {
        guard currentPageIndex > 0 else { return }
        currentPageIndex -= 1
    }

    // MARK: - Page Transform Operations

    func clearPageDrawing() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].drawingData = Data()
        notebooks[notebookIndex].modifiedAt = Date()
        triggerAutoSave()
    }

    func clearPageOverlays() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].textOverlays.removeAll()
        notebooks[notebookIndex].pages[currentPageIndex].imageOverlays.removeAll()
        notebooks[notebookIndex].pages[currentPageIndex].shapeOverlays.removeAll()
        notebooks[notebookIndex].modifiedAt = Date()
        triggerAutoSave()
    }

    func clearEntirePage() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let template = notebooks[notebookIndex].pages[currentPageIndex].template
        notebooks[notebookIndex].pages[currentPageIndex].drawingData = Data()
        notebooks[notebookIndex].pages[currentPageIndex].textOverlays.removeAll()
        notebooks[notebookIndex].pages[currentPageIndex].imageOverlays.removeAll()
        notebooks[notebookIndex].pages[currentPageIndex].shapeOverlays.removeAll()
        notebooks[notebookIndex].pages[currentPageIndex].template = template
        notebooks[notebookIndex].modifiedAt = Date()
        triggerAutoSave()
    }

    func flipDrawingHorizontal() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        var drawing = page.drawing
        let pageWidth = page.template == .blank && selectedNotebook?.isWhiteboardMode == true ? 3000.0 : 612.0
        let transform = CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -pageWidth, y: 0)
        drawing.transform(using: transform)
        notebooks[notebookIndex].pages[currentPageIndex].drawing = drawing
        triggerAutoSave()
    }

    func flipDrawingVertical() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        var drawing = page.drawing
        let pageHeight = page.template == .blank && selectedNotebook?.isWhiteboardMode == true ? 3000.0 : 792.0
        let transform = CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -pageHeight)
        drawing.transform(using: transform)
        notebooks[notebookIndex].pages[currentPageIndex].drawing = drawing
        triggerAutoSave()
    }

    func duplicatePage() {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let source = notebooks[notebookIndex].pages[currentPageIndex]
        var copy = source
        copy.id = UUID()
        copy.createdAt = Date()
        copy.modifiedAt = Date()
        notebooks[notebookIndex].pages.insert(copy, at: currentPageIndex + 1)
        notebooks[notebookIndex].modifiedAt = Date()
        currentPageIndex += 1
        saveNotebooks()
    }

    // MARK: - Text Overlay Operations

    func addTextOverlay() {
        addTextOverlay(at: CGPoint(x: 100, y: 100))
    }

    func addTextOverlay(at position: CGPoint) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let overlay = TextOverlay(
            x: position.x - 100,
            y: position.y - 20,
            width: 200,
            height: 40
        )
        notebooks[notebookIndex].pages[currentPageIndex].textOverlays.append(overlay)
        editingTextOverlayID = overlay.id
        triggerAutoSave()
    }

    func updateTextOverlay(_ overlay: TextOverlay) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        if let overlayIndex = page.textOverlays.firstIndex(where: { $0.id == overlay.id }) {
            notebooks[notebookIndex].pages[currentPageIndex].textOverlays[overlayIndex] = overlay
            triggerAutoSave()
        }
    }

    func deleteTextOverlay(id: UUID) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].textOverlays.removeAll { $0.id == id }
        triggerAutoSave()
    }

    func duplicateTextOverlay(_ overlay: TextOverlay) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        var copy = overlay
        copy.id = UUID()
        copy.x += 20
        copy.y += 20
        notebooks[notebookIndex].pages[currentPageIndex].textOverlays.append(copy)
        triggerAutoSave()
    }

    // MARK: - Image Overlay Operations

    func addImageOverlay(imageData: Data) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let overlay = ImageOverlay(imageData: imageData)
        notebooks[notebookIndex].pages[currentPageIndex].imageOverlays.append(overlay)
        triggerAutoSave()
    }

    func updateImageOverlay(_ overlay: ImageOverlay) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        if let overlayIndex = page.imageOverlays.firstIndex(where: { $0.id == overlay.id }) {
            notebooks[notebookIndex].pages[currentPageIndex].imageOverlays[overlayIndex] = overlay
            triggerAutoSave()
        }
    }

    func deleteImageOverlay(id: UUID) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].imageOverlays.removeAll { $0.id == id }
        triggerAutoSave()
    }

    // MARK: - Shape Overlay Operations

    func addShapeOverlay(_ shape: ShapeOverlay) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].shapeOverlays.append(shape)
        triggerAutoSave()
    }

    func updateShapeOverlay(_ shape: ShapeOverlay) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        if let overlayIndex = page.shapeOverlays.firstIndex(where: { $0.id == shape.id }) {
            notebooks[notebookIndex].pages[currentPageIndex].shapeOverlays[overlayIndex] = shape
            triggerAutoSave()
        }
    }

    func deleteShapeOverlay(id: UUID) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].shapeOverlays.removeAll { $0.id == id }
        triggerAutoSave()
    }

    // MARK: - Audio Recording Operations

    func addAudioRecording(_ recording: AudioRecording) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].audioRecordings.append(recording)
        triggerAutoSave()
    }

    func updateAudioRecording(_ recording: AudioRecording) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        let page = notebooks[notebookIndex].pages[currentPageIndex]
        if let recIndex = page.audioRecordings.firstIndex(where: { $0.id == recording.id }) {
            notebooks[notebookIndex].pages[currentPageIndex].audioRecordings[recIndex] = recording
            triggerAutoSave()
        }
    }

    func deleteAudioRecording(id: UUID) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }),
              currentPageIndex < notebooks[notebookIndex].pages.count else { return }
        notebooks[notebookIndex].pages[currentPageIndex].audioRecordings.removeAll { $0.id == id }
        triggerAutoSave()
    }

    // MARK: - Persistence

    private func notebooksFileURL() -> URL {
        storageURL.appendingPathComponent("notebooks.json")
    }

    private func foldersFileURL() -> URL {
        storageURL.appendingPathComponent("folders.json")
    }

    func saveNotebooks() {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(notebooks)
            try data.write(to: notebooksFileURL(), options: .atomic)
        } catch {
            print("Failed to save notebooks: \(error.localizedDescription)")
        }
    }

    func saveFolders() {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(folders)
            try data.write(to: foldersFileURL(), options: .atomic)
        } catch {
            print("Failed to save folders: \(error.localizedDescription)")
        }
    }

    func loadNotebooks() {
        let fileURL = notebooksFileURL()
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            notebooks = try decoder.decode([Notebook].self, from: data)
            if let first = notebooks.first {
                selectedNotebookID = first.id
            }
        } catch {
            print("Failed to load notebooks: \(error.localizedDescription)")
        }
    }

    func loadFolders() {
        let fileURL = foldersFileURL()
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            folders = try decoder.decode([Folder].self, from: data)
        } catch {
            print("Failed to load folders: \(error.localizedDescription)")
        }
    }

    // MARK: - Import pages from PDF data

    func importPDFPages(_ pdfPages: [Data]) {
        guard let notebookIndex = notebooks.firstIndex(where: { $0.id == selectedNotebookID }) else { return }
        for pageData in pdfPages {
            let page = Page(imageOverlays: [ImageOverlay(imageData: pageData, x: 0, y: 0, width: 612, height: 792)])
            notebooks[notebookIndex].pages.append(page)
        }
        notebooks[notebookIndex].modifiedAt = Date()
        currentPageIndex = notebooks[notebookIndex].pages.count - 1
        saveNotebooks()
    }
}
