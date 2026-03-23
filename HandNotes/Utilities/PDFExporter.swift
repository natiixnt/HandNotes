import Foundation
import AppKit
import PencilKit
import PDFKit
import UniformTypeIdentifiers

/// Handles exporting notebooks to PDF files and pages to images.
/// Each page in the notebook becomes a page in the PDF, including template background,
/// drawings, text overlays, image overlays, and shape overlays.
struct PDFExporter {
    static let pageWidth: CGFloat = 612
    static let pageHeight: CGFloat = 792

    /// Export an entire notebook to a PDF file at the specified URL.
    static func export(notebook: Notebook, to url: URL) {
        let pdfDocument = PDFDocument()

        for (index, page) in notebook.pages.enumerated() {
            if let pdfPage = renderPage(page) {
                pdfDocument.insert(pdfPage, at: index)
            }
        }

        pdfDocument.write(to: url)
    }

    /// Export a single page to a PDF file.
    static func exportSinglePage(_ page: Page, to url: URL) {
        let pdfDocument = PDFDocument()
        if let pdfPage = renderPage(page) {
            pdfDocument.insert(pdfPage, at: 0)
        }
        pdfDocument.write(to: url)
    }

    /// Export a single page as a PNG image.
    static func exportPageAsImage(_ page: Page, to url: URL) {
        let image = renderPageAsImage(page)
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else { return }
        try? pngData.write(to: url, options: .atomic)
    }

    /// Render a page to an NSImage.
    static func renderPageAsImage(_ page: Page, scale: CGFloat = 2.0) -> NSImage {
        let size = NSSize(width: pageWidth * scale, height: pageHeight * scale)
        let image = NSImage(size: size)
        image.lockFocus()

        guard let context = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        context.scaleBy(x: scale, y: scale)
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        // Draw template background
        drawTemplateBackground(page.template, in: context, rect: pageRect)

        // Draw image overlays
        drawImageOverlays(page.imageOverlays, in: context)

        // Draw PencilKit drawing
        drawPencilKitDrawing(page.drawing, in: pageRect)

        // Draw shape overlays
        drawShapeOverlays(page.shapeOverlays, in: context)

        // Draw text overlays
        drawTextOverlays(page.textOverlays, in: context)

        image.unlockFocus()
        return image
    }

    private static func renderPage(_ page: Page) -> PDFPage? {
        // Render the page to a temporary PDF file and load the page from it
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        var mediaBox = pageRect
        guard let pdfContext = CGContext(tempURL as CFURL, mediaBox: &mediaBox, nil) else {
            return nil
        }

        pdfContext.beginPDFPage(nil as CFDictionary?)

        let nsContext = NSGraphicsContext(cgContext: pdfContext, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext

        // Draw template background
        drawTemplateBackground(page.template, in: pdfContext, rect: pageRect)

        // Draw image overlays behind the drawing
        drawImageOverlays(page.imageOverlays, in: pdfContext)

        // Draw PencilKit drawing
        drawPencilKitDrawing(page.drawing, in: pageRect)

        // Draw shape overlays
        drawShapeOverlays(page.shapeOverlays, in: pdfContext)

        // Draw text overlays
        drawTextOverlays(page.textOverlays, in: pdfContext)

        NSGraphicsContext.restoreGraphicsState()
        pdfContext.endPDFPage()
        pdfContext.closePDF()

        guard let pdfDoc = PDFDocument(url: tempURL),
              let pdfPage = pdfDoc.page(at: 0) else {
            return nil
        }

        return pdfPage
    }

    // MARK: - Drawing Helpers

    private static func drawTemplateBackground(_ template: PageTemplate, in context: CGContext, rect: CGRect) {
        // White background
        context.setFillColor(NSColor.white.cgColor)
        context.fill(rect)

        guard template != .blank else { return }

        // Render template
        let templateImage = template.renderBackground(width: rect.width, height: rect.height)
        if let cgImage = templateImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            context.draw(cgImage, in: rect)
        }
    }

    private static func drawImageOverlays(_ overlays: [ImageOverlay], in context: CGContext) {
        for imageOverlay in overlays {
            if let nsImage = NSImage(data: imageOverlay.imageData) {
                let rect = CGRect(
                    x: imageOverlay.x,
                    y: pageHeight - imageOverlay.y - imageOverlay.height,
                    width: imageOverlay.width,
                    height: imageOverlay.height
                )
                nsImage.draw(in: rect)
            }
        }
    }

    private static func drawPencilKitDrawing(_ drawing: PKDrawing, in rect: CGRect) {
        if !drawing.strokes.isEmpty {
            let drawingImage = drawing.image(from: rect, scale: 2.0)
            drawingImage.draw(in: rect)
        }
    }

    private static func drawShapeOverlays(_ overlays: [ShapeOverlay], in context: CGContext) {
        for shape in overlays {
            let rect = CGRect(
                x: shape.x,
                y: pageHeight - shape.y - shape.height,
                width: shape.width,
                height: shape.height
            )

            context.setStrokeColor(NSColor(
                red: shape.strokeColor.red,
                green: shape.strokeColor.green,
                blue: shape.strokeColor.blue,
                alpha: shape.strokeColor.alpha
            ).cgColor)
            context.setLineWidth(shape.strokeWidth)

            if let fill = shape.fillColor {
                context.setFillColor(NSColor(
                    red: fill.red,
                    green: fill.green,
                    blue: fill.blue,
                    alpha: fill.alpha
                ).cgColor)
            }

            switch shape.shapeType {
            case "circle":
                if shape.fillColor != nil {
                    context.fillEllipse(in: rect)
                }
                context.strokeEllipse(in: rect)
            case "triangle":
                let path = CGMutablePath()
                path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                path.closeSubpath()
                if shape.fillColor != nil { context.addPath(path); context.fillPath() }
                context.addPath(path)
                context.strokePath()
            case "line":
                context.move(to: CGPoint(x: rect.minX, y: rect.midY))
                context.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                context.strokePath()
            case "arrow":
                let arrowSize = min(rect.height * 0.4, rect.width * 0.2)
                context.move(to: CGPoint(x: rect.minX, y: rect.midY))
                context.addLine(to: CGPoint(x: rect.maxX - arrowSize, y: rect.midY))
                context.strokePath()
                context.move(to: CGPoint(x: rect.maxX, y: rect.midY))
                context.addLine(to: CGPoint(x: rect.maxX - arrowSize, y: rect.midY - arrowSize))
                context.strokePath()
                context.move(to: CGPoint(x: rect.maxX, y: rect.midY))
                context.addLine(to: CGPoint(x: rect.maxX - arrowSize, y: rect.midY + arrowSize))
                context.strokePath()
            case "star":
                let center = CGPoint(x: rect.midX, y: rect.midY)
                let outer = min(rect.width, rect.height) / 2
                let inner = outer * 0.4
                let starPath = CGMutablePath()
                for i in 0..<10 {
                    let angle = Double(i) * .pi / 5.0 - .pi / 2
                    let r = i.isMultiple(of: 2) ? outer : inner
                    let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                    if i == 0 { starPath.move(to: pt) } else { starPath.addLine(to: pt) }
                }
                starPath.closeSubpath()
                if shape.fillColor != nil { context.addPath(starPath); context.fillPath() }
                context.addPath(starPath)
                context.strokePath()
            default: // rectangle
                if shape.fillColor != nil { context.fill(rect) }
                context.stroke(rect)
            }
        }
    }

    private static func drawTextOverlays(_ overlays: [TextOverlay], in context: CGContext) {
        for textOverlay in overlays {
            let rect = CGRect(
                x: textOverlay.x,
                y: pageHeight - textOverlay.y - textOverlay.height,
                width: textOverlay.width,
                height: textOverlay.height
            )

            // Draw background if set
            if let bg = textOverlay.backgroundColor {
                context.setFillColor(NSColor(red: bg.red, green: bg.green, blue: bg.blue, alpha: bg.alpha).cgColor)
                let bgPath = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
                context.addPath(bgPath)
                context.fillPath()
            }

            // Resolve font
            let baseFontSize = textOverlay.fontSize
            var font: NSFont
            if textOverlay.fontName == "System" {
                font = textOverlay.isBold
                    ? NSFont.boldSystemFont(ofSize: baseFontSize)
                    : NSFont.systemFont(ofSize: baseFontSize)
            } else {
                font = NSFont(name: textOverlay.fontName, size: baseFontSize)
                    ?? NSFont.systemFont(ofSize: baseFontSize)
                if textOverlay.isBold {
                    font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
                }
            }
            if textOverlay.isItalic {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }

            let color = NSColor(
                red: textOverlay.fontColor.red,
                green: textOverlay.fontColor.green,
                blue: textOverlay.fontColor.blue,
                alpha: textOverlay.fontColor.alpha
            )

            let paragraphStyle = NSMutableParagraphStyle()
            switch textOverlay.textAlignment {
            case .leading: paragraphStyle.alignment = .left
            case .center: paragraphStyle.alignment = .center
            case .trailing: paragraphStyle.alignment = .right
            }

            var attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraphStyle,
            ]
            if textOverlay.isUnderline {
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if textOverlay.isStrikethrough {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }

            context.saveGState()
            context.setAlpha(textOverlay.opacity)

            if textOverlay.rotation != 0 {
                let centerX = rect.midX
                let centerY = rect.midY
                context.translateBy(x: centerX, y: centerY)
                context.rotate(by: -textOverlay.rotation * .pi / 180)
                context.translateBy(x: -centerX, y: -centerY)
            }

            let insetRect = rect.insetBy(dx: 6, dy: 6)
            textOverlay.text.draw(in: insetRect, withAttributes: attributes)

            context.restoreGState()
        }
    }
}
