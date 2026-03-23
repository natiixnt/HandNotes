import Foundation
import Vision
import PencilKit
import AppKit

/// Provides handwriting recognition using the Vision framework.
/// Can recognize text from PencilKit drawings and search across notebooks.
struct HandwritingRecognizer {

    /// Recognize handwritten text from a PKDrawing.
    static func recognizeText(from drawing: PKDrawing, in rect: CGRect? = nil) async -> String {
        let bounds = rect ?? drawing.bounds
        guard !bounds.isEmpty else { return "" }

        let renderRect = CGRect(
            x: 0, y: 0,
            width: max(bounds.width + 40, 200),
            height: max(bounds.height + 40, 200)
        )
        let image = drawing.image(from: renderRect, scale: 2.0)

        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return ""
        }

        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: "")
                    return
                }
                let text = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }.joined(separator: " ")
                continuation.resume(returning: text)
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: "")
            }
        }
    }

    /// Search for text across all pages in a notebook.
    static func search(
        query: String,
        in notebooks: [Notebook]
    ) async -> [SearchResult] {
        var results: [SearchResult] = []

        for notebook in notebooks {
            for (pageIndex, page) in notebook.pages.enumerated() {
                let drawing = page.drawing

                // Search in drawing (handwriting)
                if !drawing.strokes.isEmpty {
                    let recognizedText = await recognizeText(from: drawing)
                    if recognizedText.localizedCaseInsensitiveContains(query) {
                        results.append(SearchResult(
                            notebookID: notebook.id,
                            notebookName: notebook.name,
                            pageIndex: pageIndex,
                            matchedText: recognizedText,
                            source: .handwriting
                        ))
                    }
                }

                // Search in text overlays
                for overlay in page.textOverlays {
                    if overlay.text.localizedCaseInsensitiveContains(query) {
                        results.append(SearchResult(
                            notebookID: notebook.id,
                            notebookName: notebook.name,
                            pageIndex: pageIndex,
                            matchedText: overlay.text,
                            source: .textOverlay
                        ))
                    }
                }

                // Search in audio transcriptions
                for recording in page.audioRecordings {
                    if let transcription = recording.transcription,
                       transcription.localizedCaseInsensitiveContains(query) {
                        results.append(SearchResult(
                            notebookID: notebook.id,
                            notebookName: notebook.name,
                            pageIndex: pageIndex,
                            matchedText: transcription,
                            source: .audioTranscription
                        ))
                    }
                }
            }
        }

        return results
    }
}

/// Represents a search result across notebooks.
struct SearchResult: Identifiable {
    let id = UUID()
    let notebookID: UUID
    let notebookName: String
    let pageIndex: Int
    let matchedText: String
    let source: SearchSource

    enum SearchSource: String {
        case handwriting = "Handwriting"
        case textOverlay = "Text"
        case audioTranscription = "Audio"
    }
}
