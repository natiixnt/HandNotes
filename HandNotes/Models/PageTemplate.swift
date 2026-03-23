import Foundation
import AppKit

/// Defines the background template type for a page.
enum PageTemplate: String, Codable, CaseIterable {
    case blank = "Blank"
    case lined = "Lined"
    case graph = "Graph"
    case dotted = "Dotted"
    case cornell = "Cornell"
    case music = "Music"
    case isometric = "Isometric"

    var icon: String {
        switch self {
        case .blank: return "rectangle"
        case .lined: return "line.3.horizontal"
        case .graph: return "grid"
        case .dotted: return "circle.grid.3x3"
        case .cornell: return "rectangle.split.2x1"
        case .music: return "music.note"
        case .isometric: return "cube.transparent"
        }
    }

    /// Renders the template background as an NSImage.
    func renderBackground(width: CGFloat = 612, height: CGFloat = 792) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height))
        image.lockFocus()

        guard let context = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        // White background
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        let lineColor = NSColor.systemGray.withAlphaComponent(0.25).cgColor
        let heavyLineColor = NSColor.systemGray.withAlphaComponent(0.4).cgColor
        context.setLineWidth(0.5)

        switch self {
        case .blank:
            break

        case .lined:
            let lineSpacing: CGFloat = 28
            let topMargin: CGFloat = 80
            context.setStrokeColor(lineColor)
            var y = topMargin
            while y < height - 40 {
                context.move(to: CGPoint(x: 40, y: y))
                context.addLine(to: CGPoint(x: width - 40, y: y))
                context.strokePath()
                y += lineSpacing
            }
            // Red margin line
            context.setStrokeColor(NSColor.systemRed.withAlphaComponent(0.3).cgColor)
            context.setLineWidth(1.0)
            context.move(to: CGPoint(x: 72, y: 40))
            context.addLine(to: CGPoint(x: 72, y: height - 40))
            context.strokePath()

        case .graph:
            let spacing: CGFloat = 20
            context.setStrokeColor(lineColor)
            // Vertical lines
            var x: CGFloat = 40
            while x < width - 39 {
                context.move(to: CGPoint(x: x, y: 40))
                context.addLine(to: CGPoint(x: x, y: height - 40))
                context.strokePath()
                x += spacing
            }
            // Horizontal lines
            var y: CGFloat = 40
            while y < height - 39 {
                context.move(to: CGPoint(x: 40, y: y))
                context.addLine(to: CGPoint(x: width - 40, y: y))
                context.strokePath()
                y += spacing
            }

        case .dotted:
            let spacing: CGFloat = 20
            context.setFillColor(NSColor.systemGray.withAlphaComponent(0.35).cgColor)
            var x: CGFloat = 40
            while x < width - 39 {
                var y: CGFloat = 40
                while y < height - 39 {
                    context.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
                    y += spacing
                }
                x += spacing
            }

        case .cornell:
            let lineSpacing: CGFloat = 28
            let topMargin: CGFloat = 80
            let cueColumnX: CGFloat = 170
            let summaryY: CGFloat = height - 140
            context.setStrokeColor(heavyLineColor)
            context.setLineWidth(1.0)
            // Title area separator
            context.move(to: CGPoint(x: 40, y: topMargin - 10))
            context.addLine(to: CGPoint(x: width - 40, y: topMargin - 10))
            context.strokePath()
            // Cue column
            context.move(to: CGPoint(x: cueColumnX, y: topMargin - 10))
            context.addLine(to: CGPoint(x: cueColumnX, y: summaryY))
            context.strokePath()
            // Summary area
            context.move(to: CGPoint(x: 40, y: summaryY))
            context.addLine(to: CGPoint(x: width - 40, y: summaryY))
            context.strokePath()
            // Lines in main note area
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.5)
            var y = topMargin
            while y < summaryY {
                context.move(to: CGPoint(x: cueColumnX + 10, y: y))
                context.addLine(to: CGPoint(x: width - 40, y: y))
                context.strokePath()
                y += lineSpacing
            }

        case .music:
            let staffSpacing: CGFloat = 10
            let staffGroupSpacing: CGFloat = 80
            let topMargin: CGFloat = 80
            context.setStrokeColor(lineColor)
            var groupY = topMargin
            while groupY + 4 * staffSpacing < height - 60 {
                for i in 0..<5 {
                    let y = groupY + CGFloat(i) * staffSpacing
                    context.move(to: CGPoint(x: 60, y: y))
                    context.addLine(to: CGPoint(x: width - 40, y: y))
                    context.strokePath()
                }
                groupY += staffGroupSpacing
            }

        case .isometric:
            let spacing: CGFloat = 30
            context.setStrokeColor(lineColor)
            // Draw isometric grid lines at 60° angles
            let tan60 = tan(Double.pi / 3)
            // Lines going up-right
            var startX: CGFloat = -height
            while startX < width + height {
                let x1 = startX
                let y1: CGFloat = 0
                let x2 = startX + CGFloat(tan60) * height
                let y2 = height
                context.move(to: CGPoint(x: x1, y: y1))
                context.addLine(to: CGPoint(x: x2, y: y2))
                context.strokePath()
                startX += spacing
            }
            // Lines going up-left
            startX = -height
            while startX < width + height {
                let x1 = startX
                let y1: CGFloat = 0
                let x2 = startX - CGFloat(tan60) * height
                let y2 = height
                context.move(to: CGPoint(x: x1, y: y1))
                context.addLine(to: CGPoint(x: x2, y: y2))
                context.strokePath()
                startX += spacing
            }
            // Horizontal lines
            var y: CGFloat = 0
            while y < height {
                context.move(to: CGPoint(x: 0, y: y))
                context.addLine(to: CGPoint(x: width, y: y))
                context.strokePath()
                y += spacing * CGFloat(tan60) / 2
            }
        }

        image.unlockFocus()
        return image
    }
}
