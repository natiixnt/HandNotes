import SwiftUI

// MARK: - Available Font Families

private let availableFonts: [(name: String, display: String)] = [
    ("System", "System"),
    ("Helvetica Neue", "Helvetica"),
    ("Georgia", "Georgia"),
    ("Menlo", "Menlo"),
    ("Avenir Next", "Avenir"),
    ("Baskerville", "Baskerville"),
    ("Futura", "Futura"),
    ("Gill Sans", "Gill Sans"),
    ("Optima", "Optima"),
    ("Palatino", "Palatino"),
    ("Courier New", "Courier"),
    ("American Typewriter", "Typewriter"),
    ("Didot", "Didot"),
    ("Copperplate", "Copperplate"),
]

// MARK: - Text Overlay Container

struct TextOverlayView: View {
    @ObservedObject var store: NotebookStore
    var isTextToolActive: Bool

    var body: some View {
        if let page = store.currentPage {
            ForEach(page.textOverlays) { overlay in
                TextBoxView(
                    overlay: overlay,
                    store: store,
                    isTextToolActive: isTextToolActive
                )
            }
        }
    }
}

// MARK: - Individual Text Box

struct TextBoxView: View {
    @State var overlay: TextOverlay
    @ObservedObject var store: NotebookStore
    var isTextToolActive: Bool

    @State private var isEditing = false
    @State private var isDragging = false
    @State private var isSelected = false
    @State private var isResizing = false
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    @State private var resizeStartWidth: Double = 0
    @State private var resizeStartHeight: Double = 0

    private var fontColor: Color {
        Color(
            red: overlay.fontColor.red,
            green: overlay.fontColor.green,
            blue: overlay.fontColor.blue,
            opacity: overlay.fontColor.alpha
        )
    }

    private var bgColor: Color? {
        guard let bg = overlay.backgroundColor else { return nil }
        return Color(red: bg.red, green: bg.green, blue: bg.blue, opacity: bg.alpha)
    }

    private var resolvedFont: Font {
        let base: Font
        if overlay.fontName == "System" {
            base = .system(size: overlay.fontSize, weight: overlay.isBold ? .bold : .regular)
        } else {
            if overlay.isBold {
                base = .custom(overlay.fontName, size: overlay.fontSize).bold()
            } else {
                base = .custom(overlay.fontName, size: overlay.fontSize)
            }
        }
        return overlay.isItalic ? base.italic() : base
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            textContent
                .frame(width: overlay.width, height: overlay.height)
                .background(boxBackground)
                .overlay(boxBorder)
                .overlay(alignment: .top) {
                    if (isSelected || isEditing) && !isDragging {
                        TextFormatBar(overlay: $overlay, isEditing: $isEditing, isFocused: _isFocused, store: store)
                            .offset(y: overlay.y < 50 ? overlay.height + 6 : -42)
                            .zIndex(100)
                    }
                }

            if isSelected || isEditing {
                resizeHandles
            }

            if overlay.isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
        }
        .frame(width: overlay.width, height: overlay.height)
        .contentShape(Rectangle())
        .rotationEffect(.degrees(overlay.rotation))
        .opacity(overlay.opacity)
        .position(x: overlay.x + overlay.width / 2, y: overlay.y + overlay.height / 2)
        .zIndex(isSelected || isEditing ? 999 : 0)
        .onHover { hovering in
            isHovering = hovering
        }
        // Single click: select. If already selected: start editing.
        .onTapGesture(count: 1) {
            if overlay.isLocked {
                isSelected.toggle()
                return
            }
            if isEditing {
                // Already editing - do nothing (let TextEditor handle it)
                return
            }
            if isSelected {
                // Second click on selected box -> start editing
                startEditing()
            } else {
                isSelected = true
            }
        }
        .gesture(dragGesture)
        .contextMenu { contextMenuItems }
        .onKeyPress(.escape) {
            if isEditing {
                stopEditing()
                return .handled
            }
            if isSelected {
                isSelected = false
                return .handled
            }
            return .ignored
        }
        .onKeyPress(.delete) {
            if isSelected && !isEditing && overlay.text.isEmpty {
                store.deleteTextOverlay(id: overlay.id)
                return .handled
            }
            return .ignored
        }
        .onAppear {
            // Auto-edit newly created text boxes
            if store.editingTextOverlayID == overlay.id {
                store.editingTextOverlayID = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    startEditing()
                }
            }
        }
        .onChange(of: store.editingTextOverlayID) { _, newID in
            if newID == overlay.id {
                store.editingTextOverlayID = nil
                startEditing()
            }
        }
        .animation(.easeInOut(duration: 0.12), value: isSelected)
        .animation(.easeInOut(duration: 0.12), value: isEditing)
        .animation(.easeInOut(duration: 0.1), value: isHovering)
    }

    // MARK: - Start / Stop Editing

    private func startEditing() {
        guard !overlay.isLocked else { return }
        isEditing = true
        isSelected = true
        isFocused = true
    }

    private func stopEditing() {
        isEditing = false
        isFocused = false
        store.updateTextOverlay(overlay)
    }

    // MARK: - Text Content

    @ViewBuilder
    private var textContent: some View {
        if isEditing {
            TextEditor(text: $overlay.text)
                .font(resolvedFont)
                .foregroundStyle(fontColor)
                .focused($isFocused)
                .scrollContentBackground(.hidden)
                .multilineTextAlignment(overlay.textAlignment.swiftUIAlignment)
                .background(Color.clear)
                .padding(6)
                .onChange(of: overlay.text) { _, _ in
                    store.updateTextOverlay(overlay)
                }
        } else {
            let displayText = overlay.text.isEmpty ? "Click to type..." : overlay.text
            Text(displayText)
                .font(resolvedFont)
                .underline(overlay.isUnderline)
                .strikethrough(overlay.isStrikethrough)
                .multilineTextAlignment(overlay.textAlignment.swiftUIAlignment)
                .foregroundStyle(overlay.text.isEmpty ? Color.gray.opacity(0.4) : fontColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: overlay.textAlignment.frameAlignment)
                .padding(6)
        }
    }

    // MARK: - Background & Border

    @ViewBuilder
    private var boxBackground: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(bgColor ?? backgroundFill)
    }

    private var backgroundFill: Color {
        if isEditing { return Color(nsColor: .textBackgroundColor).opacity(0.95) }
        if isSelected { return Color(nsColor: .textBackgroundColor).opacity(0.9) }
        if isHovering && isTextToolActive { return Color(nsColor: .textBackgroundColor).opacity(0.6) }
        return Color(nsColor: .textBackgroundColor).opacity(0.01)
    }

    @ViewBuilder
    private var boxBorder: some View {
        if isEditing {
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor, lineWidth: 2)
        } else if isSelected {
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor.opacity(0.7), lineWidth: 1.5)
        } else if isTextToolActive {
            // Always show subtle border when text tool is active so user can see text boxes
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(isHovering ? 0.5 : 0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        } else if !overlay.text.isEmpty {
            // When not in text mode, show very subtle indicator for non-empty text boxes
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.clear, lineWidth: 0)
        }
    }

    // MARK: - Drag Gesture

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 5)
            .onChanged { value in
                guard !isResizing, !isEditing, !overlay.isLocked else { return }
                isDragging = true
                isSelected = true
                overlay.x = value.location.x - overlay.width / 2
                overlay.y = value.location.y - overlay.height / 2
            }
            .onEnded { _ in
                isDragging = false
                store.updateTextOverlay(overlay)
            }
    }

    // MARK: - Resize Handles

    @ViewBuilder
    private var resizeHandles: some View {
        // Bottom-right (main resize)
        resizeHandle(at: CGPoint(x: overlay.width, y: overlay.height))
            .gesture(cornerResizeGesture)
            .cursor(.resizeDiagonal)

        // Right edge (width only)
        resizeHandle(at: CGPoint(x: overlay.width, y: overlay.height / 2))
            .gesture(widthResizeGesture)
            .cursor(.resizeLeftRight)

        // Bottom edge (height only)
        resizeHandle(at: CGPoint(x: overlay.width / 2, y: overlay.height))
            .gesture(heightResizeGesture)
            .cursor(.resizeUpDown)
    }

    private func resizeHandle(at point: CGPoint) -> some View {
        Circle()
            .fill(Color.accentColor)
            .frame(width: 10, height: 10)
            .shadow(color: .black.opacity(0.15), radius: 2)
            .position(x: point.x, y: point.y)
    }

    private var cornerResizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if !isResizing {
                    isResizing = true
                    resizeStartWidth = overlay.width
                    resizeStartHeight = overlay.height
                }
                overlay.width = max(80, resizeStartWidth + value.translation.width)
                overlay.height = max(36, resizeStartHeight + value.translation.height)
            }
            .onEnded { _ in
                isResizing = false
                store.updateTextOverlay(overlay)
            }
    }

    private var widthResizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if !isResizing {
                    isResizing = true
                    resizeStartWidth = overlay.width
                }
                overlay.width = max(80, resizeStartWidth + value.translation.width)
            }
            .onEnded { _ in
                isResizing = false
                store.updateTextOverlay(overlay)
            }
    }

    private var heightResizeGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if !isResizing {
                    isResizing = true
                    resizeStartHeight = overlay.height
                }
                overlay.height = max(36, resizeStartHeight + value.translation.height)
            }
            .onEnded { _ in
                isResizing = false
                store.updateTextOverlay(overlay)
            }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private var contextMenuItems: some View {
        Button("Edit") { startEditing() }
            .disabled(overlay.isLocked)

        Divider()

        Menu("Font") {
            ForEach(availableFonts, id: \.name) { font in
                Button {
                    overlay.fontName = font.name
                    store.updateTextOverlay(overlay)
                } label: {
                    HStack {
                        Text(font.display)
                        if overlay.fontName == font.name {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }

        Menu("Size") {
            ForEach([10, 12, 14, 16, 18, 20, 24, 28, 32, 36, 40, 48, 64, 96], id: \.self) { size in
                Button {
                    overlay.fontSize = Double(size)
                    store.updateTextOverlay(overlay)
                } label: {
                    HStack {
                        Text("\(size) pt")
                        if Int(overlay.fontSize) == size { Image(systemName: "checkmark") }
                    }
                }
            }
        }

        Menu("Text Color") {
            ForEach([
                ("Black", CodableColor(red: 0, green: 0, blue: 0, alpha: 1)),
                ("White", CodableColor(red: 1, green: 1, blue: 1, alpha: 1)),
                ("Blue", CodableColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)),
                ("Red", CodableColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1)),
                ("Green", CodableColor(red: 0.1, green: 0.7, blue: 0.2, alpha: 1)),
                ("Orange", CodableColor(red: 0.9, green: 0.5, blue: 0.1, alpha: 1)),
                ("Purple", CodableColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1)),
                ("Gray", CodableColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)),
            ], id: \.0) { name, color in
                Button(name) {
                    overlay.fontColor = color
                    store.updateTextOverlay(overlay)
                }
            }
        }

        Menu("Background") {
            Button("None") {
                overlay.backgroundColor = nil
                store.updateTextOverlay(overlay)
            }
            Divider()
            ForEach([
                ("White", CodableColor(red: 1, green: 1, blue: 1, alpha: 0.95)),
                ("Yellow Note", CodableColor(red: 1, green: 0.97, blue: 0.8, alpha: 0.95)),
                ("Blue Note", CodableColor(red: 0.88, green: 0.93, blue: 1, alpha: 0.95)),
                ("Green Note", CodableColor(red: 0.88, green: 0.97, blue: 0.88, alpha: 0.95)),
                ("Pink Note", CodableColor(red: 1, green: 0.9, blue: 0.93, alpha: 0.95)),
                ("Dark", CodableColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 0.95)),
            ], id: \.0) { name, color in
                Button(name) {
                    overlay.backgroundColor = color
                    store.updateTextOverlay(overlay)
                }
            }
        }

        Divider()

        Toggle("Bold", isOn: Binding(
            get: { overlay.isBold },
            set: { overlay.isBold = $0; store.updateTextOverlay(overlay) }
        ))
        Toggle("Italic", isOn: Binding(
            get: { overlay.isItalic },
            set: { overlay.isItalic = $0; store.updateTextOverlay(overlay) }
        ))
        Toggle("Underline", isOn: Binding(
            get: { overlay.isUnderline },
            set: { overlay.isUnderline = $0; store.updateTextOverlay(overlay) }
        ))

        Divider()

        Menu("Alignment") {
            Button { overlay.textAlignment = .leading; store.updateTextOverlay(overlay) } label: {
                Label("Left", systemImage: "text.alignleft")
            }
            Button { overlay.textAlignment = .center; store.updateTextOverlay(overlay) } label: {
                Label("Center", systemImage: "text.aligncenter")
            }
            Button { overlay.textAlignment = .trailing; store.updateTextOverlay(overlay) } label: {
                Label("Right", systemImage: "text.alignright")
            }
        }

        Divider()

        Button {
            overlay.isLocked.toggle()
            store.updateTextOverlay(overlay)
        } label: {
            Label(overlay.isLocked ? "Unlock" : "Lock Position", systemImage: overlay.isLocked ? "lock.open" : "lock")
        }

        Button {
            store.duplicateTextOverlay(overlay)
        } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }

        Divider()

        Button("Delete", role: .destructive) {
            store.deleteTextOverlay(id: overlay.id)
        }
    }
}

// MARK: - Floating Format Bar

struct TextFormatBar: View {
    @Binding var overlay: TextOverlay
    @Binding var isEditing: Bool
    @FocusState var isFocused: Bool
    var store: NotebookStore

    private var fontColor: Color {
        Color(red: overlay.fontColor.red, green: overlay.fontColor.green, blue: overlay.fontColor.blue, opacity: overlay.fontColor.alpha)
    }

    var body: some View {
        HStack(spacing: 3) {
            // Font picker
            Menu {
                ForEach(availableFonts, id: \.name) { font in
                    Button {
                        overlay.fontName = font.name
                        store.updateTextOverlay(overlay)
                    } label: {
                        HStack {
                            Text(font.display)
                            if overlay.fontName == font.name { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                Text(availableFonts.first(where: { $0.name == overlay.fontName })?.display ?? "System")
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .frame(minWidth: 50)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))

            // Font size stepper
            HStack(spacing: 2) {
                Button {
                    overlay.fontSize = max(8, overlay.fontSize - 2)
                    store.updateTextOverlay(overlay)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .medium))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)

                Text("\(Int(overlay.fontSize))")
                    .font(.system(size: 11).monospacedDigit())
                    .frame(width: 24)

                Button {
                    overlay.fontSize = min(128, overlay.fontSize + 2)
                    store.updateTextOverlay(overlay)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .medium))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }

            Divider().frame(height: 18)

            // B I U
            formatButton(icon: "bold", isActive: overlay.isBold) {
                overlay.isBold.toggle(); store.updateTextOverlay(overlay)
            }
            formatButton(icon: "italic", isActive: overlay.isItalic) {
                overlay.isItalic.toggle(); store.updateTextOverlay(overlay)
            }
            formatButton(icon: "underline", isActive: overlay.isUnderline) {
                overlay.isUnderline.toggle(); store.updateTextOverlay(overlay)
            }
            formatButton(icon: "strikethrough", isActive: overlay.isStrikethrough) {
                overlay.isStrikethrough.toggle(); store.updateTextOverlay(overlay)
            }

            Divider().frame(height: 18)

            // Alignment
            formatButton(icon: "text.alignleft", isActive: overlay.textAlignment == .leading) {
                overlay.textAlignment = .leading; store.updateTextOverlay(overlay)
            }
            formatButton(icon: "text.aligncenter", isActive: overlay.textAlignment == .center) {
                overlay.textAlignment = .center; store.updateTextOverlay(overlay)
            }
            formatButton(icon: "text.alignright", isActive: overlay.textAlignment == .trailing) {
                overlay.textAlignment = .trailing; store.updateTextOverlay(overlay)
            }

            Divider().frame(height: 18)

            // Color
            Menu {
                ForEach([
                    ("Black", CodableColor(red: 0, green: 0, blue: 0, alpha: 1)),
                    ("White", CodableColor(red: 1, green: 1, blue: 1, alpha: 1)),
                    ("Blue", CodableColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)),
                    ("Red", CodableColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1)),
                    ("Green", CodableColor(red: 0.1, green: 0.7, blue: 0.2, alpha: 1)),
                    ("Orange", CodableColor(red: 0.9, green: 0.5, blue: 0.1, alpha: 1)),
                    ("Purple", CodableColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1)),
                ], id: \.0) { name, color in
                    Button(name) {
                        overlay.fontColor = color
                        store.updateTextOverlay(overlay)
                    }
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "textformat")
                        .font(.system(size: 11))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(fontColor)
                        .frame(width: 12, height: 3)
                }
                .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)

            // Background
            Menu {
                Button("None") {
                    overlay.backgroundColor = nil; store.updateTextOverlay(overlay)
                }
                Divider()
                ForEach([
                    ("White", CodableColor(red: 1, green: 1, blue: 1, alpha: 0.95)),
                    ("Yellow", CodableColor(red: 1, green: 0.97, blue: 0.8, alpha: 0.95)),
                    ("Blue", CodableColor(red: 0.88, green: 0.93, blue: 1, alpha: 0.95)),
                    ("Green", CodableColor(red: 0.88, green: 0.97, blue: 0.88, alpha: 0.95)),
                    ("Pink", CodableColor(red: 1, green: 0.9, blue: 0.93, alpha: 0.95)),
                    ("Dark", CodableColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 0.95)),
                ], id: \.0) { name, color in
                    Button(name) {
                        overlay.backgroundColor = color; store.updateTextOverlay(overlay)
                    }
                }
            } label: {
                Image(systemName: overlay.backgroundColor != nil ? "rectangle.inset.filled" : "rectangle")
                    .font(.system(size: 12))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.plain)

            Divider().frame(height: 18)

            // Delete
            Button {
                store.deleteTextOverlay(id: overlay.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .frame(width: 26, height: 26)
                    .foregroundStyle(.red.opacity(0.8))
            }
            .buttonStyle(.plain)
            .help("Delete text box")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 3)
        )
        .fixedSize()
    }

    private func formatButton(icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: isActive ? .bold : .regular))
                .frame(width: 26, height: 26)
                .foregroundStyle(isActive ? Color.accentColor : .primary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isActive ? Color.accentColor.opacity(0.15) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Cursor Helpers

extension View {
    func cursor(_ cursor: NSCursor) -> some View {
        onHover { inside in
            if inside { cursor.push() } else { NSCursor.pop() }
        }
    }
}

extension NSCursor {
    static var resizeDiagonal: NSCursor {
        NSCursor(image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.controlTextColor.setStroke()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 2, y: 2))
            path.line(to: NSPoint(x: 14, y: 14))
            path.move(to: NSPoint(x: 10, y: 14))
            path.line(to: NSPoint(x: 14, y: 14))
            path.line(to: NSPoint(x: 14, y: 10))
            path.move(to: NSPoint(x: 6, y: 2))
            path.line(to: NSPoint(x: 2, y: 2))
            path.line(to: NSPoint(x: 2, y: 6))
            path.lineWidth = 1.5
            path.stroke()
            return true
        }, hotSpot: NSPoint(x: 8, y: 8))
    }

    static var resizeLeftRight: NSCursor {
        NSCursor(image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.controlTextColor.setStroke()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 1, y: 8))
            path.line(to: NSPoint(x: 15, y: 8))
            path.move(to: NSPoint(x: 1, y: 8))
            path.line(to: NSPoint(x: 5, y: 5))
            path.move(to: NSPoint(x: 1, y: 8))
            path.line(to: NSPoint(x: 5, y: 11))
            path.move(to: NSPoint(x: 15, y: 8))
            path.line(to: NSPoint(x: 11, y: 5))
            path.move(to: NSPoint(x: 15, y: 8))
            path.line(to: NSPoint(x: 11, y: 11))
            path.lineWidth = 1.5
            path.stroke()
            return true
        }, hotSpot: NSPoint(x: 8, y: 8))
    }

    static var resizeUpDown: NSCursor {
        NSCursor(image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.controlTextColor.setStroke()
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 8, y: 1))
            path.line(to: NSPoint(x: 8, y: 15))
            path.move(to: NSPoint(x: 8, y: 1))
            path.line(to: NSPoint(x: 5, y: 5))
            path.move(to: NSPoint(x: 8, y: 1))
            path.line(to: NSPoint(x: 11, y: 5))
            path.move(to: NSPoint(x: 8, y: 15))
            path.line(to: NSPoint(x: 5, y: 11))
            path.move(to: NSPoint(x: 8, y: 15))
            path.line(to: NSPoint(x: 11, y: 11))
            path.lineWidth = 1.5
            path.stroke()
            return true
        }, hotSpot: NSPoint(x: 8, y: 8))
    }
}
