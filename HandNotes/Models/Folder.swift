import Foundation

/// Represents a folder that can contain notebooks and sub-folders.
struct Folder: Identifiable, Codable {
    var id: UUID
    var name: String
    var subfolders: [Folder]
    var notebookIDs: [UUID]
    var createdAt: Date
    var modifiedAt: Date
    var colorRed: Double
    var colorGreen: Double
    var colorBlue: Double

    init(
        id: UUID = UUID(),
        name: String = "New Folder",
        subfolders: [Folder] = [],
        notebookIDs: [UUID] = [],
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        colorRed: Double = 0.5,
        colorGreen: Double = 0.5,
        colorBlue: Double = 0.7
    ) {
        self.id = id
        self.name = name
        self.subfolders = subfolders
        self.notebookIDs = notebookIDs
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.colorRed = colorRed
        self.colorGreen = colorGreen
        self.colorBlue = colorBlue
    }

    var notebookCount: Int {
        notebookIDs.count + subfolders.reduce(0) { $0 + $1.notebookCount }
    }
}
