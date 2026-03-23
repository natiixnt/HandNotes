import SwiftUI

/// Renders shape overlays on the canvas with selection, drag, resize, and context menus.
struct ShapeOverlayLayerView: View {
    @ObservedObject var store: NotebookStore

    var body: some View {
        if let page = store.currentPage {
            ForEach(page.shapeOverlays) { shape in
                ShapeOverlayItemView(shape: shape, store: store)
            }
        }
    }
}

struct ShapeOverlayItemView: View {
    @State var shape: ShapeOverlay
    @ObservedObject var store: NotebookStore
    @State private var isSelected = false
    @State private var isResizing = false

    private var strokeColor: Color {
        Color(
            red: shape.strokeColor.red,
            green: shape.strokeColor.green,
            blue: shape.strokeColor.blue,
            opacity: shape.strokeColor.alpha
        )
    }

    private var fillColor: Color? {
        guard let fill = shape.fillColor else { return nil }
        return Color(red: fill.red, green: fill.green, blue: fill.blue, opacity: fill.alpha)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                let shapePath = pathForShape(in: rect)

                if let fill = fillColor {
                    context.fill(shapePath, with: .color(fill))
                }
                context.stroke(shapePath, with: .color(strokeColor), lineWidth: shape.strokeWidth)
            }
            .frame(width: shape.width, height: shape.height)

            // Selection border
            if isSelected {
                Rectangle()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(width: shape.width, height: shape.height)

                // Resize handle
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 10, height: 10)
                    .offset(x: 3, y: 3)
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                isResizing = true
                                shape.width = max(20, shape.width + value.translation.width)
                                shape.height = max(20, shape.height + value.translation.height)
                            }
                            .onEnded { _ in
                                isResizing = false
                                store.updateShapeOverlay(shape)
                            }
                    )
                    .cursor(.resizeDiagonal)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isSelected)
        .rotationEffect(.degrees(shape.rotation))
        .position(x: shape.x + shape.width / 2, y: shape.y + shape.height / 2)
        .gesture(
            DragGesture()
                .onChanged { value in
                    guard !isResizing else { return }
                    isSelected = true
                    shape.x = value.location.x - shape.width / 2
                    shape.y = value.location.y - shape.height / 2
                }
                .onEnded { _ in
                    store.updateShapeOverlay(shape)
                }
        )
        .onTapGesture {
            isSelected.toggle()
        }
        .contextMenu {
            Menu("Fill Color") {
                Button("None") {
                    shape.fillColor = nil
                    store.updateShapeOverlay(shape)
                }
                Divider()
                ForEach([
                    ("Red", CodableColor(red: 1, green: 0, blue: 0, alpha: 0.2)),
                    ("Blue", CodableColor(red: 0, green: 0, blue: 1, alpha: 0.2)),
                    ("Green", CodableColor(red: 0, green: 0.8, blue: 0, alpha: 0.2)),
                    ("Yellow", CodableColor(red: 1, green: 1, blue: 0, alpha: 0.2)),
                    ("Orange", CodableColor(red: 1, green: 0.6, blue: 0, alpha: 0.2))
                ], id: \.0) { name, color in
                    Button(name) {
                        shape.fillColor = color
                        store.updateShapeOverlay(shape)
                    }
                }
            }
            Menu("Stroke Width") {
                ForEach([1, 2, 3, 5, 8], id: \.self) { width in
                    Button {
                        shape.strokeWidth = Double(width)
                        store.updateShapeOverlay(shape)
                    } label: {
                        HStack {
                            Text("\(width) pt")
                            if Int(shape.strokeWidth) == width {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) {
                store.deleteShapeOverlay(id: shape.id)
            }
        }
    }

    /// Maps shapeType string to a SwiftUI Path. Case-insensitive matching.
    private func pathForShape(in rect: CGRect) -> Path {
        switch shape.shapeType.lowercased() {
        case "circle", "ellipse":
            return Path(ellipseIn: rect)
        case "triangle":
            return TriangleShape().path(in: rect)
        case "star":
            return StarShape().path(in: rect)
        case "line":
            return LineShape().path(in: rect)
        case "arrow":
            return ArrowShape().path(in: rect)
        default: // rectangle
            return Path(rect)
        }
    }
}

// MARK: - Custom Shapes

struct TriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.4
        return Path { p in
            for i in 0..<10 {
                let angle = Double(i) * .pi / 5.0 - .pi / 2
                let r = i.isMultiple(of: 2) ? outer : inner
                let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        }
    }
}

struct LineShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            let headSize = min(rect.height * 0.35, rect.width * 0.2)
            // Shaft
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            // Head
            p.move(to: CGPoint(x: rect.maxX - headSize, y: rect.midY - headSize))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX - headSize, y: rect.midY + headSize))
        }
    }
}
