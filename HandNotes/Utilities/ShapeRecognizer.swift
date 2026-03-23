import Foundation
import PencilKit

/// Recognizes and perfects hand-drawn shapes from PencilKit strokes.
struct ShapeRecognizer {

    struct RecognizedShape {
        let type: String // "rectangle", "circle", "triangle", "line", "arrow"
        let bounds: CGRect
        let points: [CGPoint] // Key points for the shape
    }

    /// Attempt to recognize a shape from recent strokes.
    static func recognize(from strokes: [PKStroke]) -> RecognizedShape? {
        guard let stroke = strokes.last else { return nil }

        let points = extractPoints(from: stroke)
        guard points.count >= 2 else { return nil }

        let bounds = boundingRect(of: points)

        // Check if it's a straight line
        if isLine(points) {
            return RecognizedShape(
                type: "line",
                bounds: bounds,
                points: [points.first!, points.last!]
            )
        }

        // Check if it's a circle/ellipse
        if isCircle(points, bounds: bounds) {
            return RecognizedShape(
                type: "circle",
                bounds: bounds,
                points: [
                    CGPoint(x: bounds.midX, y: bounds.midY) // center
                ]
            )
        }

        // Check if it's a triangle
        if let corners = isTriangle(points) {
            return RecognizedShape(
                type: "triangle",
                bounds: bounds,
                points: corners
            )
        }

        // Check if it's a rectangle
        if isRectangle(points, bounds: bounds) {
            return RecognizedShape(
                type: "rectangle",
                bounds: bounds,
                points: [
                    CGPoint(x: bounds.minX, y: bounds.minY),
                    CGPoint(x: bounds.maxX, y: bounds.minY),
                    CGPoint(x: bounds.maxX, y: bounds.maxY),
                    CGPoint(x: bounds.minX, y: bounds.maxY)
                ]
            )
        }

        return nil
    }

    // MARK: - Shape Detection Helpers

    private static func extractPoints(from stroke: PKStroke) -> [CGPoint] {
        let path = stroke.path
        var points: [CGPoint] = []
        let step = max(1, path.count / 50) // Sample up to 50 points
        for i in stride(from: 0, to: path.count, by: step) {
            points.append(path[i].location)
        }
        if let last = path.last {
            points.append(last.location)
        }
        return points
    }

    private static func boundingRect(of points: [CGPoint]) -> CGRect {
        guard !points.isEmpty else { return .zero }
        var minX = CGFloat.infinity, minY = CGFloat.infinity
        var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for p in points {
            minX = min(minX, p.x)
            minY = min(minY, p.y)
            maxX = max(maxX, p.x)
            maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func isLine(_ points: [CGPoint]) -> Bool {
        guard points.count >= 2 else { return false }
        let start = points.first!
        let end = points.last!
        let lineLength = distance(start, end)
        guard lineLength > 20 else { return false }

        let maxDeviation = points.map { point in
            pointToLineDistance(point: point, lineStart: start, lineEnd: end)
        }.max() ?? 0

        return maxDeviation / lineLength < 0.08
    }

    private static func isCircle(_ points: [CGPoint], bounds: CGRect) -> Bool {
        guard points.count >= 8 else { return false }

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let avgRadius = (bounds.width + bounds.height) / 4

        guard avgRadius > 10 else { return false }

        let aspectRatio = bounds.width / max(bounds.height, 1)
        guard aspectRatio > 0.5 && aspectRatio < 2.0 else { return false }

        // Check that points are approximately equidistant from center
        let distances = points.map { distance($0, center) }
        let meanDist = distances.reduce(0, +) / Double(distances.count)
        let variance = distances.map { ($0 - meanDist) * ($0 - meanDist) }.reduce(0, +) / Double(distances.count)
        let stdDev = sqrt(variance)

        // Check closure (first and last points should be close)
        let closureRatio = distance(points.first!, points.last!) / avgRadius

        return stdDev / meanDist < 0.2 && closureRatio < 0.5
    }

    private static func isTriangle(_ points: [CGPoint]) -> [CGPoint]? {
        guard points.count >= 6 else { return nil }

        // Find the 3 corners using Douglas-Peucker simplification
        let simplified = douglasPeucker(points: points, epsilon: 15)
        guard simplified.count >= 3 && simplified.count <= 5 else { return nil }

        // Take the first 3 distinct corners
        let corners = Array(simplified.prefix(4))
        guard corners.count >= 3 else { return nil }

        // Check closure
        let closureDist = distance(points.first!, points.last!)
        let perimeter = zip(corners, corners.dropFirst() + [corners[0]]).map { distance($0, $1) }.reduce(0, +)
        guard closureDist / perimeter < 0.2 else { return nil }

        return Array(corners.prefix(3))
    }

    private static func isRectangle(_ points: [CGPoint], bounds: CGRect) -> Bool {
        guard points.count >= 8 else { return false }

        // Check closure
        let closureDist = distance(points.first!, points.last!)
        let perimeter = 2 * (bounds.width + bounds.height)
        guard closureDist / perimeter < 0.15 else { return false }

        // Check that total path length is close to expected perimeter
        var pathLength: CGFloat = 0
        for i in 1..<points.count {
            pathLength += distance(points[i - 1], points[i])
        }

        let perimeterRatio = pathLength / perimeter
        guard perimeterRatio > 0.7 && perimeterRatio < 1.5 else { return false }

        // Check that points mostly lie near the rectangle edges
        var nearEdgeCount = 0
        let threshold = max(bounds.width, bounds.height) * 0.1
        for point in points {
            let distToLeft = abs(point.x - bounds.minX)
            let distToRight = abs(point.x - bounds.maxX)
            let distToTop = abs(point.y - bounds.minY)
            let distToBottom = abs(point.y - bounds.maxY)
            let minDist = min(distToLeft, distToRight, distToTop, distToBottom)
            if minDist < threshold {
                nearEdgeCount += 1
            }
        }

        return Double(nearEdgeCount) / Double(points.count) > 0.7
    }

    // MARK: - Geometry Helpers

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y))
    }

    private static func pointToLineDistance(point: CGPoint, lineStart: CGPoint, lineEnd: CGPoint) -> CGFloat {
        let dx = lineEnd.x - lineStart.x
        let dy = lineEnd.y - lineStart.y
        let lineLengthSq = dx * dx + dy * dy
        guard lineLengthSq > 0 else { return distance(point, lineStart) }

        let t = max(0, min(1, ((point.x - lineStart.x) * dx + (point.y - lineStart.y) * dy) / lineLengthSq))
        let projection = CGPoint(x: lineStart.x + t * dx, y: lineStart.y + t * dy)
        return distance(point, projection)
    }

    private static func douglasPeucker(points: [CGPoint], epsilon: CGFloat) -> [CGPoint] {
        guard points.count >= 3 else { return points }

        var maxDist: CGFloat = 0
        var maxIndex = 0

        let start = points.first!
        let end = points.last!

        for i in 1..<(points.count - 1) {
            let dist = pointToLineDistance(point: points[i], lineStart: start, lineEnd: end)
            if dist > maxDist {
                maxDist = dist
                maxIndex = i
            }
        }

        if maxDist > epsilon {
            let left = douglasPeucker(points: Array(points[0...maxIndex]), epsilon: epsilon)
            let right = douglasPeucker(points: Array(points[maxIndex...]), epsilon: epsilon)
            return left + Array(right.dropFirst())
        } else {
            return [start, end]
        }
    }
}
