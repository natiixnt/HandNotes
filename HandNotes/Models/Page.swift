import Foundation
import SwiftUI
import PencilKit
import AppKit

/// Represents a single page within a notebook.
/// Each page contains a PencilKit drawing and optional text and image overlays.

struct CodableColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    var nsColor: NSColor {
        NSColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    init(nsColor: NSColor) {
        let converted = nsColor.usingColorSpace(.sRGB) ?? nsColor
        self.red = Double(converted.redComponent)
        self.green = Double(converted.greenComponent)
        self.blue = Double(converted.blueComponent)
        self.alpha = Double(converted.alphaComponent)
    }
}

enum TextAlignment_: String, Codable, CaseIterable {
    case leading, center, trailing

    var swiftUIAlignment: SwiftUI.TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var frameAlignment: SwiftUI.Alignment {
        switch self {
        case .leading: return .topLeading
        case .center: return .top
        case .trailing: return .topTrailing
        }
    }
}

struct TextOverlay: Identifiable, Codable {
    var id: UUID
    var text: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var fontSize: Double
    var fontColor: CodableColor
    var fontName: String
    var isBold: Bool
    var isItalic: Bool
    var isUnderline: Bool
    var isStrikethrough: Bool
    var textAlignment: TextAlignment_
    var backgroundColor: CodableColor?
    var rotation: Double
    var opacity: Double
    var isLocked: Bool

    init(
        id: UUID = UUID(),
        text: String = "",
        x: Double = 100,
        y: Double = 100,
        width: Double = 200,
        height: Double = 60,
        fontSize: Double = 16,
        fontColor: CodableColor = CodableColor(red: 0, green: 0, blue: 0, alpha: 1),
        fontName: String = "System",
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderline: Bool = false,
        isStrikethrough: Bool = false,
        textAlignment: TextAlignment_ = .leading,
        backgroundColor: CodableColor? = nil,
        rotation: Double = 0,
        opacity: Double = 1.0,
        isLocked: Bool = false
    ) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.fontSize = fontSize
        self.fontColor = fontColor
        self.fontName = fontName
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderline = isUnderline
        self.isStrikethrough = isStrikethrough
        self.textAlignment = textAlignment
        self.backgroundColor = backgroundColor
        self.rotation = rotation
        self.opacity = opacity
        self.isLocked = isLocked
    }

    // Custom decoding for backwards compatibility with existing data
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        width = try container.decode(Double.self, forKey: .width)
        height = try container.decode(Double.self, forKey: .height)
        fontSize = try container.decode(Double.self, forKey: .fontSize)
        fontColor = try container.decode(CodableColor.self, forKey: .fontColor)
        fontName = try container.decodeIfPresent(String.self, forKey: .fontName) ?? "System"
        isBold = try container.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        isItalic = try container.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        isUnderline = try container.decodeIfPresent(Bool.self, forKey: .isUnderline) ?? false
        isStrikethrough = try container.decodeIfPresent(Bool.self, forKey: .isStrikethrough) ?? false
        textAlignment = try container.decodeIfPresent(TextAlignment_.self, forKey: .textAlignment) ?? .leading
        backgroundColor = try container.decodeIfPresent(CodableColor.self, forKey: .backgroundColor)
        rotation = try container.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        opacity = try container.decodeIfPresent(Double.self, forKey: .opacity) ?? 1.0
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
    }
}

struct ImageOverlay: Identifiable, Codable {
    var id: UUID
    var imageData: Data
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(
        id: UUID = UUID(),
        imageData: Data,
        x: Double = 100,
        y: Double = 100,
        width: Double = 300,
        height: Double = 200
    ) {
        self.id = id
        self.imageData = imageData
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Represents an audio recording attached to a page.
struct AudioRecording: Identifiable, Codable {
    var id: UUID
    var fileName: String
    var duration: TimeInterval
    var transcription: String?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        fileName: String,
        duration: TimeInterval = 0,
        transcription: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.fileName = fileName
        self.duration = duration
        self.transcription = transcription
        self.createdAt = createdAt
    }
}

/// Represents a drawn shape overlay on a page.
struct ShapeOverlay: Identifiable, Codable {
    var id: UUID
    var shapeType: String // "rectangle", "circle", "triangle", "line", "arrow", "star"
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var strokeColor: CodableColor
    var fillColor: CodableColor?
    var strokeWidth: Double
    var rotation: Double

    init(
        id: UUID = UUID(),
        shapeType: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        strokeColor: CodableColor = CodableColor(red: 0, green: 0, blue: 0, alpha: 1),
        fillColor: CodableColor? = nil,
        strokeWidth: Double = 2.0,
        rotation: Double = 0
    ) {
        self.id = id
        self.shapeType = shapeType
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.strokeWidth = strokeWidth
        self.rotation = rotation
    }
}

struct Page: Identifiable, Codable {
    var id: UUID
    var drawingData: Data
    var textOverlays: [TextOverlay]
    var imageOverlays: [ImageOverlay]
    var shapeOverlays: [ShapeOverlay]
    var audioRecordings: [AudioRecording]
    var template: PageTemplate
    var createdAt: Date
    var modifiedAt: Date

    init(
        id: UUID = UUID(),
        drawingData: Data = Data(),
        textOverlays: [TextOverlay] = [],
        imageOverlays: [ImageOverlay] = [],
        shapeOverlays: [ShapeOverlay] = [],
        audioRecordings: [AudioRecording] = [],
        template: PageTemplate = .blank,
        createdAt: Date = Date(),
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.drawingData = drawingData
        self.textOverlays = textOverlays
        self.imageOverlays = imageOverlays
        self.shapeOverlays = shapeOverlays
        self.audioRecordings = audioRecordings
        self.template = template
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    var drawing: PKDrawing {
        get {
            (try? PKDrawing(data: drawingData)) ?? PKDrawing()
        }
        set {
            drawingData = newValue.dataRepresentation()
            modifiedAt = Date()
        }
    }
}
