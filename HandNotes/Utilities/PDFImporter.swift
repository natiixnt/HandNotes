import Foundation
import AppKit
import PDFKit

/// Handles importing PDF files for annotation.
/// Each page of the PDF is converted to an image and added as an image overlay
/// on a new notebook page, allowing the user to draw on top.
struct PDFImporter {

    /// Import a PDF from the given URL and return an array of image data,
    /// one entry per page.
    static func importPDF(from url: URL) -> [Data] {
        guard let pdfDocument = PDFDocument(url: url) else {
            print("Failed to load PDF from: \(url.path)")
            return []
        }

        var pages: [Data] = []

        for i in 0..<pdfDocument.pageCount {
            guard let pdfPage = pdfDocument.page(at: i) else { continue }

            let pageRect = pdfPage.bounds(for: .mediaBox)
            let scale: CGFloat = 2.0
            let imageSize = NSSize(
                width: pageRect.width * scale,
                height: pageRect.height * scale
            )

            let image = NSImage(size: imageSize)
            image.lockFocus()

            if let context = NSGraphicsContext.current?.cgContext {
                // White background
                context.setFillColor(NSColor.white.cgColor)
                context.fill(CGRect(origin: .zero, size: imageSize))

                context.scaleBy(x: scale, y: scale)
                pdfPage.draw(with: .mediaBox, to: context)
            }

            image.unlockFocus()

            // Convert to PNG data
            if let tiffData = image.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiffData),
               let pngData = bitmap.representation(using: .png, properties: [:]) {
                pages.append(pngData)
            }
        }

        return pages
    }

    /// Import a single page from a PDF at the given URL.
    static func importSinglePage(from url: URL, pageIndex: Int) -> Data? {
        guard let pdfDocument = PDFDocument(url: url),
              let pdfPage = pdfDocument.page(at: pageIndex) else {
            return nil
        }

        let pageRect = pdfPage.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0
        let imageSize = NSSize(
            width: pageRect.width * scale,
            height: pageRect.height * scale
        )

        let image = NSImage(size: imageSize)
        image.lockFocus()

        if let context = NSGraphicsContext.current?.cgContext {
            context.setFillColor(NSColor.white.cgColor)
            context.fill(CGRect(origin: .zero, size: imageSize))
            context.scaleBy(x: scale, y: scale)
            pdfPage.draw(with: .mediaBox, to: context)
        }

        image.unlockFocus()

        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }

        return pngData
    }
}
