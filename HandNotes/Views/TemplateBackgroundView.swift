import SwiftUI

/// Renders the page template background (lined, graph, dotted, etc.) behind the canvas.
struct TemplateBackgroundView: View {
    let template: PageTemplate
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            // White background
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(.white)
            )

            let lineColor = Color.gray.opacity(0.25)
            let heavyLineColor = Color.gray.opacity(0.4)

            switch template {
            case .blank:
                break

            case .lined:
                drawLinedTemplate(context: context, size: size, lineColor: lineColor)

            case .graph:
                drawGraphTemplate(context: context, size: size, lineColor: lineColor)

            case .dotted:
                drawDottedTemplate(context: context, size: size)

            case .cornell:
                drawCornellTemplate(context: context, size: size, lineColor: lineColor, heavyLineColor: heavyLineColor)

            case .music:
                drawMusicTemplate(context: context, size: size, lineColor: lineColor)

            case .isometric:
                drawIsometricTemplate(context: context, size: size, lineColor: lineColor)
            }
        }
        .frame(width: width, height: height)
    }

    private func drawLinedTemplate(context: GraphicsContext, size: CGSize, lineColor: Color) {
        let spacing: CGFloat = 28
        let topMargin: CGFloat = 80
        var y = topMargin
        while y < size.height - 40 {
            var path = Path()
            path.move(to: CGPoint(x: 40, y: y))
            path.addLine(to: CGPoint(x: size.width - 40, y: y))
            context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            y += spacing
        }
        // Red margin line
        var marginPath = Path()
        marginPath.move(to: CGPoint(x: 72, y: 40))
        marginPath.addLine(to: CGPoint(x: 72, y: size.height - 40))
        context.stroke(marginPath, with: .color(.red.opacity(0.3)), lineWidth: 1.0)
    }

    private func drawGraphTemplate(context: GraphicsContext, size: CGSize, lineColor: Color) {
        let spacing: CGFloat = 20
        var x: CGFloat = 40
        while x < size.width - 39 {
            var path = Path()
            path.move(to: CGPoint(x: x, y: 40))
            path.addLine(to: CGPoint(x: x, y: size.height - 40))
            context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            x += spacing
        }
        var y: CGFloat = 40
        while y < size.height - 39 {
            var path = Path()
            path.move(to: CGPoint(x: 40, y: y))
            path.addLine(to: CGPoint(x: size.width - 40, y: y))
            context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            y += spacing
        }
    }

    private func drawDottedTemplate(context: GraphicsContext, size: CGSize) {
        let spacing: CGFloat = 20
        let dotColor = Color.gray.opacity(0.35)
        var x: CGFloat = 40
        while x < size.width - 39 {
            var y: CGFloat = 40
            while y < size.height - 39 {
                let dotPath = Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
                context.fill(dotPath, with: .color(dotColor))
                y += spacing
            }
            x += spacing
        }
    }

    private func drawCornellTemplate(context: GraphicsContext, size: CGSize, lineColor: Color, heavyLineColor: Color) {
        let lineSpacing: CGFloat = 28
        let topMargin: CGFloat = 80
        let cueColumnX: CGFloat = 170
        let summaryY: CGFloat = size.height - 140

        // Title separator
        var titlePath = Path()
        titlePath.move(to: CGPoint(x: 40, y: topMargin - 10))
        titlePath.addLine(to: CGPoint(x: size.width - 40, y: topMargin - 10))
        context.stroke(titlePath, with: .color(heavyLineColor), lineWidth: 1.0)

        // Cue column
        var cuePath = Path()
        cuePath.move(to: CGPoint(x: cueColumnX, y: topMargin - 10))
        cuePath.addLine(to: CGPoint(x: cueColumnX, y: summaryY))
        context.stroke(cuePath, with: .color(heavyLineColor), lineWidth: 1.0)

        // Summary separator
        var summaryPath = Path()
        summaryPath.move(to: CGPoint(x: 40, y: summaryY))
        summaryPath.addLine(to: CGPoint(x: size.width - 40, y: summaryY))
        context.stroke(summaryPath, with: .color(heavyLineColor), lineWidth: 1.0)

        // Lines in note area
        var y = topMargin
        while y < summaryY {
            var path = Path()
            path.move(to: CGPoint(x: cueColumnX + 10, y: y))
            path.addLine(to: CGPoint(x: size.width - 40, y: y))
            context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            y += lineSpacing
        }
    }

    private func drawMusicTemplate(context: GraphicsContext, size: CGSize, lineColor: Color) {
        let staffSpacing: CGFloat = 10
        let staffGroupSpacing: CGFloat = 80
        var groupY: CGFloat = 80
        while groupY + 4 * staffSpacing < size.height - 60 {
            for i in 0..<5 {
                let y = groupY + CGFloat(i) * staffSpacing
                var path = Path()
                path.move(to: CGPoint(x: 60, y: y))
                path.addLine(to: CGPoint(x: size.width - 40, y: y))
                context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            }
            groupY += staffGroupSpacing
        }
    }

    private func drawIsometricTemplate(context: GraphicsContext, size: CGSize, lineColor: Color) {
        let spacing: CGFloat = 30
        let tan60 = CGFloat(tan(Double.pi / 3))

        var startX: CGFloat = -size.height
        while startX < size.width + size.height {
            var path1 = Path()
            path1.move(to: CGPoint(x: startX, y: 0))
            path1.addLine(to: CGPoint(x: startX + tan60 * size.height, y: size.height))
            context.stroke(path1, with: .color(lineColor), lineWidth: 0.5)

            var path2 = Path()
            path2.move(to: CGPoint(x: startX, y: 0))
            path2.addLine(to: CGPoint(x: startX - tan60 * size.height, y: size.height))
            context.stroke(path2, with: .color(lineColor), lineWidth: 0.5)

            startX += spacing
        }

        var y: CGFloat = 0
        while y < size.height {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(path, with: .color(lineColor), lineWidth: 0.5)
            y += spacing * tan60 / 2
        }
    }
}
