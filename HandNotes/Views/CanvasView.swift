import SwiftUI
import PencilKit
import AppKit

/// Production-quality custom drawing canvas with shape recognition,
/// trackpad gestures (pinch-to-zoom, scroll), and shape drawing mode.
class DrawingCanvasNSView: NSView {
    var store: NotebookStore?
    var selectedTool: DrawingTool = .fountainPen
    var selectedColor: NSColor = .black
    var toolWidth: CGFloat = 3.0
    var smoothing: CGFloat = 0.5  // 0.0 = raw, 1.0 = max smoothing
    var pressureSensitivity: CGFloat = 1.0 // 0.2 = flat, 2.0 = exaggerated
    var isRulerActive: Bool = false
    var selectedShapeType: String = "rectangle"

    // Callbacks for trackpad gestures
    var onZoom: ((CGFloat) -> Void)?
    var onShapeCreated: ((ShapeOverlay) -> Void)?

    private var currentStroke: [StrokePoint] = []
    private var isDrawing = false
    private var undoStack: [Data] = []
    private var redoStack: [Data] = []
    private var cachedDrawingImage: NSImage?
    private var cachedDrawingData: Data?
    private var lastPageID: UUID?

    // Shape drawing state (shape tool)
    private var shapeDragStart: CGPoint?
    private var shapeDragCurrent: CGPoint?

    // Hold-to-snap state (pen tool shape recognition like GoodNotes)
    private var holdTimer: Timer?
    private var recognizedType: String?     // e.g. "circle", "rectangle"
    private var recognizedBounds: CGRect?   // bounds of the recognized shape
    private var isHoldingForShape = false    // user is holding still, shape preview shown
    private var isResizingShape = false      // user is dragging to resize after hold
    private var resizeAnchor: CGPoint?       // fixed corner while resizing
    private var resizeOriginalBounds: CGRect? // original bounds at start of resize

    struct StrokePoint {
        let location: CGPoint
        let pressure: CGFloat
        let timestamp: TimeInterval
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.drawsAsynchronously = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Cursor

    override func resetCursorRects() {
        discardCursorRects()
        let cursor: NSCursor
        switch selectedTool {
        case .eraser: cursor = .disappearingItem
        case .text: cursor = .iBeam
        default: cursor = .crosshair
        }
        addCursorRect(bounds, cursor: cursor)
    }

    // MARK: - Trackpad Gestures

    override func magnify(with event: NSEvent) {
        onZoom?(event.magnification)
    }

    override func smartMagnify(with event: NSEvent) {
        onZoom?(0.5) // Double-tap zoom
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)

        drawCachedDrawing(in: context)

        // If holding and shape recognized, show perfect shape preview instead of freehand
        if isHoldingForShape, let type = recognizedType, let rect = recognizedBounds {
            // Dim the freehand stroke
            context.setAlpha(0.2)
            if currentStroke.count >= 2 { drawLiveStroke(in: context) }
            context.setAlpha(1.0)

            // Draw the perfect shape preview
            context.setStrokeColor(selectedColor.cgColor)
            context.setLineWidth(toolWidth)
            drawPerfectShape(type, in: rect, context: context)
        } else if currentStroke.count >= 2 {
            drawLiveStroke(in: context)
        }

        // Shape tool preview while dragging
        if selectedTool == .shapes, let start = shapeDragStart, let current = shapeDragCurrent {
            drawShapePreview(in: context, from: start, to: current)
        }
    }

    /// Draws a perfect shape outline (solid line, not dashed).
    private func drawPerfectShape(_ type: String, in rect: CGRect, context: CGContext) {
        switch type {
        case "circle":
            context.strokeEllipse(in: rect)
        case "rectangle":
            context.stroke(rect)
        case "triangle":
            context.move(to: CGPoint(x: rect.midX, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            context.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            context.closePath()
            context.strokePath()
        case "line":
            context.move(to: CGPoint(x: rect.minX, y: rect.midY))
            context.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            context.strokePath()
        default:
            context.stroke(rect)
        }
    }

    private func drawCachedDrawing(in context: CGContext) {
        guard let page = store?.currentPage else { return }
        let drawing = page.drawing
        guard !drawing.strokes.isEmpty else { return }

        // Render committed strokes with our own CG code (matches live drawing exactly)
        let currentData = page.drawingData
        if cachedDrawingImage == nil || cachedDrawingData != currentData || lastPageID != page.id {
            let size = bounds.size
            guard size.width > 0 && size.height > 0 else { return }
            let img = NSImage(size: size)
            img.lockFocus()
            if let ctx = NSGraphicsContext.current?.cgContext {
                for stroke in drawing.strokes {
                    drawPKStroke(stroke, in: ctx)
                }
            }
            img.unlockFocus()
            cachedDrawingImage = img
            cachedDrawingData = currentData
            lastPageID = page.id
        }

        cachedDrawingImage?.draw(in: bounds)
    }

    /// Renders a single PKStroke using our CG code (same as live drawing).
    private func drawPKStroke(_ stroke: PKStroke, in context: CGContext) {
        let ink = stroke.ink
        let isMarker = ink.inkType == .marker
        let isPencilInk = ink.inkType == .pencil

        let color = ink.color
        context.setLineCap(.round)
        context.setLineJoin(.round)
        if isMarker { context.setBlendMode(.multiply) }

        let pathObj = stroke.path
        guard pathObj.count >= 2 else { return }

        for i in 1..<pathObj.count {
            let prev = pathObj[i - 1]
            let curr = pathObj[i]

            // Use the stored size directly (matches what we set in commitStroke)
            let w = (prev.size.width + curr.size.width) / 2
            let alpha: CGFloat = isPencilInk ? 0.8 : (isMarker ? 0.3 : 1.0)

            context.setStrokeColor(color.withAlphaComponent(alpha).cgColor)
            context.setLineWidth(w)

            if i >= 2 {
                let prevPrev = pathObj[i - 2]
                let mid1 = CGPoint(
                    x: (prevPrev.location.x + prev.location.x) / 2,
                    y: (prevPrev.location.y + prev.location.y) / 2
                )
                let mid2 = CGPoint(
                    x: (prev.location.x + curr.location.x) / 2,
                    y: (prev.location.y + curr.location.y) / 2
                )
                context.move(to: mid1)
                context.addQuadCurve(to: mid2, control: prev.location)
                context.strokePath()
            } else {
                context.move(to: prev.location)
                context.addLine(to: curr.location)
                context.strokePath()
            }
        }
        context.setBlendMode(.normal)
    }

    private func drawShapePreview(in context: CGContext, from start: CGPoint, to end: CGPoint) {
        let rect = CGRect(
            x: min(start.x, end.x), y: min(start.y, end.y),
            width: abs(end.x - start.x), height: abs(end.y - start.y)
        )
        guard rect.width > 3 || rect.height > 3 else { return }

        context.setStrokeColor(selectedColor.cgColor)
        context.setLineWidth(toolWidth)
        context.setLineDash(phase: 0, lengths: [6, 3])

        switch selectedShapeType.lowercased() {
        case "circle":
            context.strokeEllipse(in: rect)
        case "triangle":
            context.move(to: CGPoint(x: rect.midX, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            context.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            context.closePath()
            context.strokePath()
        case "line":
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
        case "arrow":
            let headSize = min(rect.height * 0.35, rect.width * 0.2, 20)
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
            let angle = atan2(end.y - start.y, end.x - start.x)
            context.move(to: end)
            context.addLine(to: CGPoint(
                x: end.x - headSize * cos(angle - .pi / 6),
                y: end.y - headSize * sin(angle - .pi / 6)
            ))
            context.strokePath()
            context.move(to: end)
            context.addLine(to: CGPoint(
                x: end.x - headSize * cos(angle + .pi / 6),
                y: end.y - headSize * sin(angle + .pi / 6)
            ))
            context.strokePath()
        case "star":
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let outer = min(rect.width, rect.height) / 2
            let inner = outer * 0.4
            for i in 0..<10 {
                let a = Double(i) * .pi / 5.0 - .pi / 2
                let r = i.isMultiple(of: 2) ? outer : inner
                let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
                if i == 0 { context.move(to: pt) } else { context.addLine(to: pt) }
            }
            context.closePath()
            context.strokePath()
        default: // rectangle
            context.stroke(rect)
        }

        context.setLineDash(phase: 0, lengths: [])
    }

    private func drawLiveStroke(in context: CGContext) {
        let isHighlighter = selectedTool == .highlighter
        let isEraser = selectedTool == .eraser

        if isEraser {
            if let last = currentStroke.last {
                let size = toolWidth * 4
                context.setStrokeColor(NSColor.gray.withAlphaComponent(0.5).cgColor)
                context.setLineWidth(1)
                context.strokeEllipse(in: CGRect(
                    x: last.location.x - size / 2,
                    y: last.location.y - size / 2,
                    width: size, height: size
                ))
            }
            return
        }

        let color = isHighlighter ? selectedColor.withAlphaComponent(0.3) : selectedColor
        let baseWidth = effectiveWidth(for: selectedTool)

        context.setLineCap(.round)
        context.setLineJoin(.round)
        if isHighlighter { context.setBlendMode(.multiply) }

        let points = currentStroke
        guard points.count >= 2 else { return }

        for i in 1..<points.count {
            let prev = points[i - 1]
            let curr = points[i]
            let pressure = max(0.2, (prev.pressure + curr.pressure) / 2)
            let w = baseWidth * pressure
            let alpha: CGFloat = selectedTool == .pencil ? 0.7 + pressure * 0.3 : 1.0

            context.setStrokeColor(color.withAlphaComponent(isHighlighter ? 0.3 : alpha).cgColor)
            context.setLineWidth(w)

            if i >= 2 {
                let prevPrev = points[i - 2]
                let mid1 = CGPoint(
                    x: (prevPrev.location.x + prev.location.x) / 2,
                    y: (prevPrev.location.y + prev.location.y) / 2
                )
                let mid2 = CGPoint(
                    x: (prev.location.x + curr.location.x) / 2,
                    y: (prev.location.y + curr.location.y) / 2
                )
                context.move(to: mid1)
                context.addQuadCurve(to: mid2, control: prev.location)
                context.strokePath()
            } else {
                context.move(to: prev.location)
                context.addLine(to: curr.location)
                context.strokePath()
            }
        }
        context.setBlendMode(.normal)
    }

    private func effectiveWidth(for tool: DrawingTool) -> CGFloat {
        switch tool {
        case .fountainPen: return toolWidth * 1.3
        case .ballpoint: return toolWidth * 0.7
        case .brushPen: return toolWidth * 2.0
        case .pencil: return toolWidth * 0.5
        case .highlighter: return toolWidth * 4.0
        default: return toolWidth
        }
    }

    // MARK: - Mouse Events

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)

        // Shape tool: start drag
        if selectedTool == .shapes {
            shapeDragStart = point
            shapeDragCurrent = point
            return
        }

        guard selectedTool.isPenType || selectedTool == .eraser else { return }

        isDrawing = true
        let rawPressure: CGFloat = event.pressure > 0 ? CGFloat(event.pressure) : 0.5
        let pressure = pow(rawPressure, 1.0 / max(0.2, pressureSensitivity))
        currentStroke = [StrokePoint(location: point, pressure: pressure, timestamp: event.timestamp)]

        if let page = store?.currentPage {
            undoStack.append(page.drawingData)
            if undoStack.count > 50 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let clamped = CGPoint(x: max(0, min(bounds.width, point.x)), y: max(0, min(bounds.height, point.y)))

        // Shape tool: update preview
        if selectedTool == .shapes && shapeDragStart != nil {
            shapeDragCurrent = clamped
            needsDisplay = true
            return
        }

        guard isDrawing else { return }

        // If holding for shape -> enter resize mode on movement
        if isHoldingForShape {
            if !isResizingShape {
                // First movement after hold: start resizing from the anchor
                isResizingShape = true
                resizeOriginalBounds = recognizedBounds
                // Anchor is the corner farthest from current mouse position
                if let b = recognizedBounds {
                    let corners = [
                        CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                        CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)
                    ]
                    resizeAnchor = corners.max(by: { dist($0, clamped) < dist($1, clamped) })
                }
            }

            // Update bounds from anchor to current mouse position
            if let anchor = resizeAnchor {
                var w = max(10, abs(clamped.x - anchor.x))
                var h = max(10, abs(clamped.y - anchor.y))

                // Circle: snap to square (perfect circle) unless user
                // drags hard in one direction (aspect > 1.4) -> allow ellipse
                if recognizedType == "circle" {
                    let aspect = w / max(h, 1)
                    if aspect > 0.7 && aspect < 1.4 {
                        // Snap to perfect circle
                        let size = max(w, h)
                        w = size
                        h = size
                    }
                    // else: user is clearly making an ellipse, let them
                }

                recognizedBounds = CGRect(
                    x: min(anchor.x, anchor.x + (clamped.x < anchor.x ? -w : 0)),
                    y: min(anchor.y, anchor.y + (clamped.y < anchor.y ? -h : 0)),
                    width: w,
                    height: h
                )
            }
            needsDisplay = true
            return
        }

        let rawPressure: CGFloat = event.pressure > 0 ? CGFloat(event.pressure) : 0.5
        let pressure = pow(rawPressure, 1.0 / max(0.2, pressureSensitivity))

        if let last = currentStroke.last {
            let dx = clamped.x - last.location.x
            let dy = clamped.y - last.location.y
            if dx * dx + dy * dy < 1.0 { return }
        }

        // Apply smoothing: blend new point with previous points
        let smoothed: CGPoint
        if smoothing > 0.01 && currentStroke.count >= 2 && selectedTool.isPenType {
            let prev = currentStroke[currentStroke.count - 1].location
            let blend = smoothing * 0.6 // max 60% blend with previous
            smoothed = CGPoint(
                x: clamped.x * (1 - blend) + prev.x * blend,
                y: clamped.y * (1 - blend) + prev.y * blend
            )
        } else {
            smoothed = clamped
        }

        currentStroke.append(StrokePoint(location: smoothed, pressure: pressure, timestamp: event.timestamp))

        if selectedTool == .eraser { eraseAt(clamped) }

        // Reset hold timer on every movement - it fires when user stops moving
        resetHoldTimer()

        needsDisplay = true
    }

    /// Start/reset the hold timer. Fires after 0.4s of no mouse movement.
    private func resetHoldTimer() {
        holdTimer?.invalidate()
        guard selectedTool.isPenType, currentStroke.count >= 8 else { return }

        holdTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                self?.onHoldDetected()
            }
        }
    }

    /// Called when user holds still for 0.4s while drawing.
    private func onHoldDetected() {
        guard isDrawing, currentStroke.count >= 8 else { return }

        let points = currentStroke.map { $0.location }
        let bounds = boundingRect(of: points)
        guard bounds.width > 25 || bounds.height > 25 else { return }

        // Try to recognize a shape
        if let type = detectShapeType(points: points, bounds: bounds) {
            recognizedType = type

            // Circle: snap to perfect circle (square bounds) initially
            if type == "circle" {
                let size = max(bounds.width, bounds.height)
                let cx = bounds.midX, cy = bounds.midY
                recognizedBounds = CGRect(x: cx - size/2, y: cy - size/2, width: size, height: size)
            } else {
                recognizedBounds = bounds
            }

            isHoldingForShape = true
            needsDisplay = true
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    private func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        isHoldingForShape = false
        isResizingShape = false
        recognizedType = nil
        recognizedBounds = nil
        resizeAnchor = nil
        resizeOriginalBounds = nil
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        // Shape tool: commit shape
        if selectedTool == .shapes, let start = shapeDragStart {
            let end = CGPoint(x: max(0, min(bounds.width, point.x)), y: max(0, min(bounds.height, point.y)))
            let rect = CGRect(
                x: min(start.x, end.x), y: min(start.y, end.y),
                width: abs(end.x - start.x), height: abs(end.y - start.y)
            )
            if rect.width > 5 || rect.height > 5 {
                let nsColor = selectedColor.usingColorSpace(.sRGB) ?? selectedColor
                let sc = CodableColor(
                    red: Double(nsColor.redComponent),
                    green: Double(nsColor.greenComponent),
                    blue: Double(nsColor.blueComponent),
                    alpha: Double(nsColor.alphaComponent)
                )
                let shape = ShapeOverlay(
                    shapeType: selectedShapeType.lowercased(),
                    x: rect.origin.x, y: rect.origin.y,
                    width: rect.width, height: rect.height,
                    strokeColor: sc,
                    strokeWidth: Double(toolWidth)
                )
                onShapeCreated?(shape)
            }
            shapeDragStart = nil
            shapeDragCurrent = nil
            needsDisplay = true
            return
        }

        guard isDrawing else { return }
        isDrawing = false
        holdTimer?.invalidate()
        holdTimer = nil

        if selectedTool == .eraser {
            currentStroke.removeAll()
            needsDisplay = true
            return
        }

        guard currentStroke.count >= 2 else {
            currentStroke.removeAll()
            cancelHold()
            return
        }

        // If user was holding and shape was recognized -> commit perfect shape
        if isHoldingForShape, let type = recognizedType, let rect = recognizedBounds {
            createShapeFromRecognition(type: type, bounds: rect)
            currentStroke.removeAll()
            cancelHold()
            cachedDrawingImage = nil
            needsDisplay = true
            return
        }

        // No hold -> commit as normal freehand stroke
        cancelHold()
        commitStroke()
        currentStroke.removeAll()
        cachedDrawingImage = nil
        needsDisplay = true
    }

    // MARK: - Shape Recognition

    /// Detects if the given points form a recognizable shape. Returns the type or nil.
    private func detectShapeType(points: [CGPoint], bounds: CGRect) -> String? {
        guard points.count >= 8 else { return nil }
        guard bounds.width > 25 || bounds.height > 25 else { return nil }

        let startEnd = dist(points.first!, points.last!)
        let diag = dist(
            CGPoint(x: bounds.minX, y: bounds.minY),
            CGPoint(x: bounds.maxX, y: bounds.maxY)
        )
        let isClosed = startEnd / diag < 0.3

        if !isClosed {
            if isLineLike(points) { return "line" }
            return nil
        }

        if isCircleLike(points, bounds: bounds) { return "circle" }
        if isRectLike(points, bounds: bounds) { return "rectangle" }
        if isTriangleLike(points) { return "triangle" }

        return nil
    }

    private func createShapeFromRecognition(type: String, bounds: CGRect) {
        let nsColor = selectedColor.usingColorSpace(.sRGB) ?? selectedColor
        let sc = CodableColor(
            red: Double(nsColor.redComponent),
            green: Double(nsColor.greenComponent),
            blue: Double(nsColor.blueComponent),
            alpha: Double(nsColor.alphaComponent)
        )
        let shape = ShapeOverlay(
            shapeType: type,
            x: bounds.origin.x, y: bounds.origin.y,
            width: bounds.width, height: bounds.height,
            strokeColor: sc,
            strokeWidth: Double(toolWidth)
        )
        onShapeCreated?(shape)
    }

    private func isLineLike(_ points: [CGPoint]) -> Bool {
        guard points.count >= 4 else { return false }
        let start = points.first!, end = points.last!
        let len = dist(start, end)
        guard len > 30 else { return false }
        let maxDev = points.map { pointToLineDist($0, start, end) }.max() ?? 0
        return maxDev / len < 0.06
    }

    private func isCircleLike(_ points: [CGPoint], bounds: CGRect) -> Bool {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let avgR = (bounds.width + bounds.height) / 4
        guard avgR > 15 else { return false }
        let aspect = bounds.width / max(bounds.height, 1)
        guard aspect > 0.5 && aspect < 2.0 else { return false }
        let dists = points.map { dist($0, center) }
        let mean = dists.reduce(0, +) / CGFloat(dists.count)
        let variance = dists.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / CGFloat(dists.count)
        return sqrt(variance) / mean < 0.18
    }

    private func isRectLike(_ points: [CGPoint], bounds: CGRect) -> Bool {
        guard points.count >= 10 else { return false }
        let perimeter = 2 * (bounds.width + bounds.height)
        var pathLen: CGFloat = 0
        for i in 1..<points.count { pathLen += dist(points[i-1], points[i]) }
        let ratio = pathLen / perimeter
        guard ratio > 0.75 && ratio < 1.4 else { return false }
        let threshold = max(bounds.width, bounds.height) * 0.12
        var near = 0
        for p in points {
            let d = min(
                abs(p.x - bounds.minX), abs(p.x - bounds.maxX),
                abs(p.y - bounds.minY), abs(p.y - bounds.maxY)
            )
            if d < threshold { near += 1 }
        }
        return CGFloat(near) / CGFloat(points.count) > 0.65
    }

    private func isTriangleLike(_ points: [CGPoint]) -> Bool {
        // Simplify to find 3 corners
        let simplified = douglasPeucker(points, 15)
        return simplified.count >= 3 && simplified.count <= 5
    }

    // MARK: - Geometry helpers

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        sqrt((a.x-b.x)*(a.x-b.x) + (a.y-b.y)*(a.y-b.y))
    }

    private func pointToLineDist(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lenSq = dx*dx + dy*dy
        guard lenSq > 0 else { return dist(p, a) }
        let t = max(0, min(1, ((p.x-a.x)*dx + (p.y-a.y)*dy) / lenSq))
        return dist(p, CGPoint(x: a.x + t*dx, y: a.y + t*dy))
    }

    private func boundingRect(of pts: [CGPoint]) -> CGRect {
        var mnX = CGFloat.infinity, mnY = CGFloat.infinity
        var mxX = -CGFloat.infinity, mxY = -CGFloat.infinity
        for p in pts { mnX = min(mnX,p.x); mnY = min(mnY,p.y); mxX = max(mxX,p.x); mxY = max(mxY,p.y) }
        return CGRect(x: mnX, y: mnY, width: mxX-mnX, height: mxY-mnY)
    }

    private func douglasPeucker(_ pts: [CGPoint], _ eps: CGFloat) -> [CGPoint] {
        guard pts.count >= 3 else { return pts }
        var maxD: CGFloat = 0; var maxI = 0
        for i in 1..<(pts.count-1) {
            let d = pointToLineDist(pts[i], pts.first!, pts.last!)
            if d > maxD { maxD = d; maxI = i }
        }
        if maxD > eps {
            let l = douglasPeucker(Array(pts[0...maxI]), eps)
            let r = douglasPeucker(Array(pts[maxI...]), eps)
            return l + Array(r.dropFirst())
        }
        return [pts.first!, pts.last!]
    }

    // MARK: - Commit stroke

    private func commitStroke() {
        guard currentStroke.count >= 2 else { return }

        let inkType: PKInk.InkType
        switch selectedTool {
        case .fountainPen, .ballpoint, .brushPen: inkType = .pen
        case .pencil: inkType = .pencil
        case .highlighter: inkType = .marker
        default: inkType = .pen
        }

        let commitColor = selectedTool == .highlighter
            ? selectedColor.withAlphaComponent(0.3) : selectedColor
        let ink = PKInk(inkType, color: commitColor)

        var controlPoints: [PKStrokePoint] = []
        for sp in currentStroke {
            let width = effectiveWidth(for: selectedTool) * max(0.2, sp.pressure)
            controlPoints.append(PKStrokePoint(
                location: sp.location,
                timeOffset: sp.timestamp - (currentStroke.first?.timestamp ?? 0),
                size: CGSize(width: width, height: width),
                opacity: selectedTool == .highlighter ? 0.3 : (selectedTool == .pencil ? 0.8 : 1.0),
                force: sp.pressure, azimuth: 0, altitude: .pi / 2
            ))
        }

        let path = PKStrokePath(controlPoints: controlPoints, creationDate: Date())
        let stroke = PKStroke(ink: ink, path: path)

        Task { @MainActor in
            guard var page = self.store?.currentPage else { return }
            var drawing = page.drawing
            drawing.strokes.append(stroke)
            page.drawing = drawing
            self.store?.currentPage = page
            self.store?.triggerAutoSave()
        }
    }

    private func eraseAt(_ point: CGPoint) {
        Task { @MainActor in
            guard var page = self.store?.currentPage else { return }
            var drawing = page.drawing
            let r = self.toolWidth * 4
            let rect = CGRect(x: point.x - r, y: point.y - r, width: r*2, height: r*2)
            let before = drawing.strokes.count
            drawing.strokes.removeAll { stroke in
                for i in stride(from: 0, to: stroke.path.count, by: max(1, stroke.path.count / 20)) {
                    if rect.contains(stroke.path[i].location) { return true }
                }
                return false
            }
            if drawing.strokes.count != before {
                page.drawing = drawing
                self.store?.currentPage = page
                self.store?.triggerAutoSave()
                self.cachedDrawingImage = nil
                self.needsDisplay = true
            }
        }
    }

    // MARK: - Undo/Redo

    func performUndo() {
        guard let prev = undoStack.popLast() else { return }
        Task { @MainActor in
            guard var page = self.store?.currentPage else { return }
            self.redoStack.append(page.drawingData)
            page.drawingData = prev
            self.store?.currentPage = page
            self.store?.triggerAutoSave()
            self.cachedDrawingImage = nil
            self.needsDisplay = true
        }
    }

    func performRedo() {
        guard let next = redoStack.popLast() else { return }
        Task { @MainActor in
            guard var page = self.store?.currentPage else { return }
            self.undoStack.append(page.drawingData)
            page.drawingData = next
            self.store?.currentPage = page
            self.store?.triggerAutoSave()
            self.cachedDrawingImage = nil
            self.needsDisplay = true
        }
    }

    func invalidateCache() {
        cachedDrawingImage = nil
        needsDisplay = true
    }
}

// MARK: - SwiftUI Wrapper

struct CanvasView: NSViewRepresentable {
    @ObservedObject var store: NotebookStore
    @Binding var selectedTool: DrawingTool
    @Binding var selectedColor: Color
    @Binding var toolWidth: CGFloat
    @Binding var isRulerActive: Bool
    var smoothing: CGFloat = 0.5
    var pressureSensitivity: CGFloat = 1.0
    var selectedShapeType: String = "rectangle"
    var onZoom: ((CGFloat) -> Void)?
    var onShapeCreated: ((ShapeOverlay) -> Void)?

    func makeNSView(context: Context) -> DrawingCanvasNSView {
        let v = DrawingCanvasNSView(frame: .zero)
        v.store = store
        v.selectedTool = selectedTool
        v.selectedColor = NSColor(selectedColor)
        v.toolWidth = toolWidth
        v.smoothing = smoothing
        v.pressureSensitivity = pressureSensitivity
        v.selectedShapeType = selectedShapeType
        v.onZoom = onZoom
        v.onShapeCreated = onShapeCreated

        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.performUndo),
            name: .undoAction, object: nil
        )
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.performRedo),
            name: .redoAction, object: nil
        )
        context.coordinator.canvasView = v
        return v
    }

    func updateNSView(_ v: DrawingCanvasNSView, context: Context) {
        let toolChanged = v.selectedTool != selectedTool
        v.store = store
        v.selectedTool = selectedTool
        v.selectedColor = NSColor(selectedColor)
        v.toolWidth = toolWidth
        v.smoothing = smoothing
        v.pressureSensitivity = pressureSensitivity
        v.isRulerActive = isRulerActive
        v.selectedShapeType = selectedShapeType
        v.onZoom = onZoom
        v.onShapeCreated = onShapeCreated

        if toolChanged {
            v.window?.invalidateCursorRects(for: v)
        }
        v.invalidateCache()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator: NSObject {
        var canvasView: DrawingCanvasNSView?
        deinit { NotificationCenter.default.removeObserver(self) }

        @objc func performUndo() { canvasView?.performUndo() }
        @objc func performRedo() { canvasView?.performRedo() }
    }
}
