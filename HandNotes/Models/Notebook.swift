import Foundation

/// Represents a notebook containing multiple pages.
struct Notebook: Identifiable, Codable {
    var id: UUID
    var name: String
    var pages: [Page]
    var createdAt: Date
    var modifiedAt: Date
    var coverColorRed: Double
    var coverColorGreen: Double
    var coverColorBlue: Double
    var isWhiteboardMode: Bool

    init(
        id: UUID = UUID(),
        name: String = "Untitled Notebook",
        pages: [Page] = [Page()],
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        coverColorRed: Double = 0.259,
        coverColorGreen: Double = 0.459,
        coverColorBlue: Double = 0.976,
        isWhiteboardMode: Bool = false
    ) {
        self.id = id
        self.name = name
        self.pages = pages
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.coverColorRed = coverColorRed
        self.coverColorGreen = coverColorGreen
        self.coverColorBlue = coverColorBlue
        self.isWhiteboardMode = isWhiteboardMode
    }

    var pageCount: Int {
        pages.count
    }
}
