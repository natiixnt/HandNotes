import SwiftUI

/// Two-row toolbar: drawing tools on top, actions on bottom.
struct ToolbarView: View {
    @Binding var selectedTool: DrawingTool
    @Binding var selectedColor: Color
    @Binding var toolWidth: CGFloat
    @Binding var smoothing: CGFloat
    @Binding var isRulerActive: Bool
    @Binding var selectedShape: ShapeType
    var onAddImage: () -> Void
    var onExportPDF: () -> Void
    var onImportPDF: () -> Void
    var onToggleTemplates: () -> Void
    var onToggleAudioRecorder: () -> Void
    var onSearch: () -> Void
    var onUndo: () -> Void
    var onRedo: () -> Void
    var onToggleSettings: () -> Void

    private let presetColors: [Color] = [
        .black, .blue, .red, .green, .orange, .purple, .brown, .gray
    ]

    @EnvironmentObject var store: NotebookStore

    var body: some View {
        VStack(spacing: 0) {
            // Row 1: Drawing tools + colors + size
            HStack(spacing: 8) {
                toolGroup
                Divider().frame(height: 24)
                colorGroup
                Divider().frame(height: 24)
                sizeGroup
                Divider().frame(height: 24)
                smoothingGroup
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)

            Divider()

            // Row 2: Icon-only action bar
            HStack(spacing: 2) {
                // Special tools
                iconTool(.lasso)
                shapeIconMenu
                iconToggle("ruler", active: isRulerActive) { isRulerActive.toggle() }
                    .help("Ruler")

                thinDivider

                // Insert
                iconTool(.text)
                iconBtn("photo", action: onAddImage, help: "Image")
                iconBtn("mic", action: onToggleAudioRecorder, help: "Audio")

                thinDivider

                // Edit
                iconBtn("arrow.uturn.backward", action: onUndo, help: "Undo")
                iconBtn("arrow.uturn.forward", action: onRedo, help: "Redo")
                transformMenu

                thinDivider

                // File
                iconBtn("magnifyingglass", action: onSearch, help: "Search")
                iconBtn("doc.badge.plus", action: onToggleTemplates, help: "Template")
                iconBtn("square.and.arrow.down", action: onImportPDF, help: "Import")
                iconBtn("square.and.arrow.up", action: onExportPDF, help: "Export")

                Spacer()

                iconBtn("gearshape", action: onToggleSettings, help: "Settings")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
        }
        .background(.bar)
    }

    // MARK: - Transform Menu

    private var transformMenu: some View {
        Menu {
            Section("Page") {
                Button {
                    store.duplicatePage()
                } label: {
                    Label("Duplicate Page", systemImage: "doc.on.doc")
                }

                Divider()

                Button {
                    store.clearPageDrawing()
                } label: {
                    Label("Clear Drawing", systemImage: "pencil.slash")
                }

                Button {
                    store.clearPageOverlays()
                } label: {
                    Label("Clear Overlays", systemImage: "square.slash")
                }

                Button(role: .destructive) {
                    store.clearEntirePage()
                } label: {
                    Label("Clear Entire Page", systemImage: "trash")
                }
            }

            Divider()

            Section("Flip Drawing") {
                Button {
                    store.flipDrawingHorizontal()
                } label: {
                    Label("Flip Horizontal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                }

                Button {
                    store.flipDrawingVertical()
                } label: {
                    Label("Flip Vertical", systemImage: "arrow.up.and.down.righttriangle.up.righttriangle.down")
                }
            }
        } label: {
            HStack(spacing: 1) {
                Image(systemName: "square.on.square.dashed")
                    .font(.system(size: 12))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .frame(width: 32, height: 24)
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Transform")
    }

    // MARK: - Row 1: Tools

    private var toolGroup: some View {
        HStack(spacing: 2) {
            ForEach([DrawingTool.fountainPen, .ballpoint, .brushPen, .pencil, .highlighter, .eraser], id: \.self) { tool in
                Button {
                    selectedTool = tool
                } label: {
                    Image(systemName: tool.icon)
                        .font(.system(size: 14))
                        .frame(width: 28, height: 24)
                        .foregroundStyle(selectedTool == tool ? Color.accentColor : .primary)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(selectedTool == tool ? Color.accentColor.opacity(0.15) : Color.clear)
                        )
                        .animation(.easeInOut(duration: 0.12), value: selectedTool == tool)
                }
                .buttonStyle(.plain)
                .help(tool.rawValue)
            }
        }
    }

    private var colorGroup: some View {
        HStack(spacing: 6) {
            ForEach(presetColors, id: \.self) { color in
                Button {
                    selectedColor = color
                } label: {
                    Circle()
                        .fill(color)
                        .frame(width: selectedColor == color ? 17 : 14, height: selectedColor == color ? 17 : 14)
                        .background(
                            Circle()
                                .strokeBorder(Color.accentColor, lineWidth: 2)
                                .frame(width: 21, height: 21)
                                .opacity(selectedColor == color ? 1 : 0)
                        )
                        .animation(.easeInOut(duration: 0.1), value: selectedColor == color)
                }
                .buttonStyle(.plain)
                .frame(width: 22, height: 22)
            }

            // Custom color picker - hidden inside a button
            ZStack {
                ColorPicker("", selection: $selectedColor, supportsOpacity: false)
                    .labelsHidden()
                    .opacity(0.02)

                Image(systemName: "paintpalette")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 22, height: 22)
            .help("Custom color")
        }
    }

    private var sizeGroup: some View {
        HStack(spacing: 5) {
            Text("Size")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            // Custom thin slider track
            GeometryReader { geo in
                let fraction = CGFloat((toolWidth - 1) / 19)
                ZStack(alignment: .leading) {
                    // Track background
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                        .frame(height: 3)

                    // Track fill
                    Capsule()
                        .fill(Color.accentColor.opacity(0.5))
                        .frame(width: max(3, fraction * geo.size.width), height: 3)

                    // Thumb
                    Circle()
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(Circle().stroke(Color.primary.opacity(0.2), lineWidth: 0.5))
                        .frame(width: 12, height: 12)
                        .offset(x: fraction * (geo.size.width - 12))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let pct = max(0, min(1, value.location.x / geo.size.width))
                                    toolWidth = 1.0 + pct * 19.0
                                    toolWidth = (toolWidth * 2).rounded() / 2 // snap to 0.5
                                }
                        )
                }
                .frame(height: geo.size.height)
            }
            .frame(width: 80, height: 16)

            Text(String(format: "%.1f", toolWidth))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .leading)
        }
    }

    private var smoothingGroup: some View {
        HStack(spacing: 4) {
            Image(systemName: "scribble.variable")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)

            // Custom thin smoothing slider
            GeometryReader { geo in
                let fraction = CGFloat(smoothing)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                        .frame(height: 3)
                    Capsule()
                        .fill(Color.secondary.opacity(0.4))
                        .frame(width: max(3, fraction * geo.size.width), height: 3)
                    Circle()
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(Circle().stroke(Color.primary.opacity(0.2), lineWidth: 0.5))
                        .frame(width: 10, height: 10)
                        .offset(x: fraction * (geo.size.width - 10))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let pct = max(0, min(1, value.location.x / geo.size.width))
                                    smoothing = (pct * 10).rounded() / 10
                                }
                        )
                }
                .frame(height: geo.size.height)
            }
            .frame(width: 50, height: 14)

            Image(systemName: "water.waves")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .help("Smoothing: \(Int(smoothing * 100))%")
    }

    // MARK: - Row 2: Icon-only helpers

    private var thinDivider: some View {
        Divider().frame(height: 16).padding(.horizontal, 2)
    }

    private func iconTool(_ tool: DrawingTool) -> some View {
        Button {
            selectedTool = tool
        } label: {
            Image(systemName: tool.icon)
                .font(.system(size: 12))
                .frame(width: 26, height: 24)
                .foregroundStyle(selectedTool == tool ? Color.accentColor : .secondary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(selectedTool == tool ? Color.accentColor.opacity(0.12) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(tool.rawValue)
    }

    private func iconToggle(_ icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 26, height: 24)
                .foregroundStyle(active ? Color.accentColor : .secondary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(active ? Color.accentColor.opacity(0.12) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private var shapeIconMenu: some View {
        Menu {
            ForEach(ShapeType.allCases, id: \.self) { shape in
                Button {
                    selectedShape = shape
                    selectedTool = .shapes
                } label: {
                    Label(shape.rawValue, systemImage: shape.icon)
                }
            }
        } label: {
            Image(systemName: selectedShape.icon)
                .font(.system(size: 12))
                .frame(width: 26, height: 24)
                .foregroundStyle(selectedTool == .shapes ? Color.accentColor : .secondary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(selectedTool == .shapes ? Color.accentColor.opacity(0.12) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help("Shapes")
    }

    private func iconBtn(_ icon: String, action: @escaping () -> Void, help: String) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 26, height: 24)
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Shape Types

enum ShapeType: String, CaseIterable {
    case rectangle = "Rectangle"
    case circle = "Circle"
    case triangle = "Triangle"
    case line = "Line"
    case arrow = "Arrow"
    case star = "Star"

    var icon: String {
        switch self {
        case .rectangle: return "rectangle"
        case .circle: return "circle"
        case .triangle: return "triangle"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.right"
        case .star: return "star"
        }
    }
}
