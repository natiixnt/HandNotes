import SwiftUI
import PencilKit

/// The main content view, combining the sidebar, canvas, toolbar, and all overlay layers.
struct ContentView: View {
    @EnvironmentObject var store: NotebookStore
    @StateObject private var audioManager = AudioManager()
    @State private var selectedTool: DrawingTool = .fountainPen
    @State private var selectedColor: Color = .black
    @State private var toolWidth: CGFloat = 3.0
    @State private var isRulerActive = false
    @AppStorage("strokeSmoothing") private var smoothing: Double = 0.5
    @AppStorage("pressureSensitivity") private var pressureSensitivity: Double = 1.0
    @State private var selectedShape: ShapeType = .rectangle
    @State private var showImagePicker = false
    @State private var showTemplatePicker = false
    @State private var showAudioRecorder = false
    @State private var showSearchSheet = false
    @State private var showSettings = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var canvasZoom: CGFloat = 1.0

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
        } detail: {
            if let notebook = store.selectedNotebook {
                VStack(spacing: 0) {
                    // Notebook title bar
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(
                                red: notebook.coverColorRed,
                                green: notebook.coverColorGreen,
                                blue: notebook.coverColorBlue
                            ))
                            .frame(width: 4, height: 16)

                        Text(notebook.name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(notebook.name)

                        if notebook.isWhiteboardMode {
                            Text("Whiteboard")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.1)))
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(.bar)

                    ToolbarView(
                        selectedTool: $selectedTool,
                        selectedColor: $selectedColor,
                        toolWidth: $toolWidth,
                        smoothing: $smoothing,
                        isRulerActive: $isRulerActive,
                        selectedShape: $selectedShape,
                        onAddImage: { showImagePicker = true },
                        onExportPDF: exportPDF,
                        onImportPDF: importPDF,
                        onToggleTemplates: { showTemplatePicker.toggle() },
                        onToggleAudioRecorder: { showAudioRecorder.toggle() },
                        onSearch: { showSearchSheet.toggle() },
                        onUndo: { NotificationCenter.default.post(name: .undoAction, object: nil) },
                        onRedo: { NotificationCenter.default.post(name: .redoAction, object: nil) },
                        onToggleSettings: { showSettings.toggle() }
                    )

                    canvasArea
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .underPageBackgroundColor))
                        .clipped()

                    PageNavigationView()
                }
                .popover(isPresented: $showTemplatePicker, arrowEdge: .bottom) {
                    TemplatePickerView(isPresented: $showTemplatePicker) { template in
                        store.setPageTemplate(template)
                    }
                    .environmentObject(store)
                }
                .popover(isPresented: $showAudioRecorder, arrowEdge: .bottom) {
                    AudioRecorderView(
                        audioManager: audioManager,
                        isPresented: $showAudioRecorder
                    )
                    .environmentObject(store)
                }
                .sheet(isPresented: $showSearchSheet) {
                    HandwritingSearchView(isPresented: $showSearchSheet)
                        .environmentObject(store)
                }
                .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                    SettingsView(
                        isPresented: $showSettings,
                        selectedColor: $selectedColor,
                        toolWidth: $toolWidth
                    )
                    .environmentObject(store)
                }
                .onReceive(NotificationCenter.default.publisher(for: .addTextBox)) { _ in
                    selectedTool = .text
                    store.addTextOverlay()
                }
                .onReceive(NotificationCenter.default.publisher(for: .searchNotes)) { _ in
                    showSearchSheet = true
                }
            } else {
                VStack(spacing: 20) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 48, weight: .ultraLight))
                        .foregroundStyle(.tertiary)

                    VStack(spacing: 8) {
                        Text("HandNotes")
                            .font(.system(size: 28, weight: .light, design: .rounded))
                            .foregroundStyle(.primary)
                        Text("Select a notebook from the sidebar or create a new one to get started.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 320)
                    }

                    Button {
                        store.createNotebook()
                    } label: {
                        Label("Create Notebook", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
            }
        }
        .fileImporter(
            isPresented: $showImagePicker,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            handleImageImport(result)
        }
        .preferredColorScheme(nil)
    }

    private var isWhiteboard: Bool {
        store.selectedNotebook?.isWhiteboardMode ?? false
    }

    private var canvasSize: CGSize {
        isWhiteboard ? CGSize(width: 3000, height: 3000) : CGSize(width: 612, height: 792)
    }

    @ViewBuilder
    private var canvasArea: some View {
        let content = ZStack {
            // Template background
            if let page = store.currentPage {
                TemplateBackgroundView(
                    template: page.template,
                    width: canvasSize.width,
                    height: canvasSize.height
                )
            }

            // Drawing canvas (handles pen, eraser, shapes, pinch-to-zoom)
            CanvasView(
                store: store,
                selectedTool: $selectedTool,
                selectedColor: $selectedColor,
                toolWidth: $toolWidth,
                isRulerActive: $isRulerActive,
                smoothing: smoothing,
                pressureSensitivity: pressureSensitivity,
                selectedShapeType: selectedShape.rawValue,
                onZoom: { delta in
                    canvasZoom = max(0.25, min(4.0, canvasZoom + delta))
                },
                onShapeCreated: { shape in
                    store.addShapeOverlay(shape)
                }
            )
            .allowsHitTesting(selectedTool != .text)

            // Shape overlays (not hit-testable when drawing)
            ShapeOverlayLayerView(store: store)
                .allowsHitTesting(selectedTool != .shapes && !selectedTool.isPenType && selectedTool != .eraser && selectedTool != .text)

            // Image overlays
            ImageOverlayLayerView(store: store)
                .allowsHitTesting(selectedTool != .shapes && !selectedTool.isPenType && selectedTool != .eraser && selectedTool != .text)

            // Click-to-create text overlay (behind text boxes so clicks on existing boxes hit them first)
            if selectedTool == .text {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onEnded { value in
                                let dist = abs(value.translation.width) + abs(value.translation.height)
                                if dist < 5 {
                                    store.addTextOverlay(at: value.location)
                                }
                            }
                    )
            }

            // Text overlays - interactive when text tool or lasso is active
            TextOverlayView(store: store, isTextToolActive: selectedTool == .text)
                .allowsHitTesting(selectedTool == .text || selectedTool == .lasso)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)

        if isWhiteboard {
            ScrollView([.horizontal, .vertical]) {
                content
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 4)
                    .scaleEffect(canvasZoom)
                    .frame(
                        width: canvasSize.width * canvasZoom,
                        height: canvasSize.height * canvasZoom
                    )
                    .padding(24)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 6) {
                    Button { canvasZoom = max(0.25, canvasZoom - 0.25) } label: {
                        Image(systemName: "minus.magnifyingglass")
                            .font(.callout)
                    }
                    .buttonStyle(.plain)
                    .help("Zoom out")

                    Text("\(Int(canvasZoom * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40)

                    Button { canvasZoom = min(4.0, canvasZoom + 0.25) } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .font(.callout)
                    }
                    .buttonStyle(.plain)
                    .help("Zoom in")

                    Divider().frame(height: 16)

                    Button { canvasZoom = 1.0 } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .help("Reset zoom")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
                .padding(12)
            }
        } else {
            GeometryReader { geo in
                ScrollView([.vertical, .horizontal]) {
                    content
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
                        )
                        .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 4)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 24)
                        .frame(
                            minWidth: geo.size.width,
                            minHeight: geo.size.height
                        )
                }
            }
        }
    }

    private func exportPDF() {
        guard let notebook = store.selectedNotebook else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "\(notebook.name).pdf"
        panel.begin { response in
            if response == .OK, let url = panel.url {
                PDFExporter.export(notebook: notebook, to: url)
            }
        }
    }

    private func importPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.begin { response in
            if response == .OK, let url = panel.url {
                let pages = PDFImporter.importPDF(from: url)
                store.importPDFPages(pages)
            }
        }
    }

    private func handleImageImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            if let data = try? Data(contentsOf: url) {
                store.addImageOverlay(imageData: data)
            }
        case .failure(let error):
            print("Image import error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Image Overlay Layer

struct ImageOverlayLayerView: View {
    @ObservedObject var store: NotebookStore

    var body: some View {
        if let page = store.currentPage {
            ForEach(page.imageOverlays) { overlay in
                ImageOverlayItemView(overlay: overlay, store: store)
            }
        }
    }
}

struct ImageOverlayItemView: View {
    @State var overlay: ImageOverlay
    @ObservedObject var store: NotebookStore
    @State private var isDragging = false

    var body: some View {
        Group {
            if let nsImage = NSImage(data: overlay.imageData) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: overlay.width, height: overlay.height)
            } else {
                Rectangle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: overlay.width, height: overlay.height)
                    .overlay(
                        Image(systemName: "photo")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                    )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(isDragging ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .shadow(color: isDragging ? Color.accentColor.opacity(0.2) : .clear, radius: 4)
        .contentShape(Rectangle())
        .position(x: overlay.x + overlay.width / 2, y: overlay.y + overlay.height / 2)
        .gesture(
            DragGesture()
                .onChanged { value in
                    isDragging = true
                    overlay.x = value.location.x - overlay.width / 2
                    overlay.y = value.location.y - overlay.height / 2
                }
                .onEnded { _ in
                    isDragging = false
                    store.updateImageOverlay(overlay)
                }
        )
        .contextMenu {
            Button("Delete Image", role: .destructive) {
                store.deleteImageOverlay(id: overlay.id)
            }
        }
    }
}

// MARK: - Drawing Tool Enum

enum DrawingTool: String, CaseIterable {
    case fountainPen = "Fountain Pen"
    case ballpoint = "Ballpoint"
    case brushPen = "Brush Pen"
    case pencil = "Pencil"
    case highlighter = "Highlighter"
    case eraser = "Eraser"
    case lasso = "Lasso"
    case shapes = "Shapes"
    case ruler = "Ruler"
    case text = "Text"

    var icon: String {
        switch self {
        case .fountainPen: return "pencil.tip"
        case .ballpoint: return "pencil"
        case .brushPen: return "paintbrush.pointed"
        case .pencil: return "pencil.line"
        case .highlighter: return "highlighter"
        case .eraser: return "eraser"
        case .lasso: return "lasso"
        case .shapes: return "diamond"
        case .ruler: return "ruler"
        case .text: return "character.textbox"
        }
    }

    var isPenType: Bool {
        switch self {
        case .fountainPen, .ballpoint, .brushPen, .pencil, .highlighter:
            return true
        default:
            return false
        }
    }
}
