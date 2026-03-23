import SwiftUI

/// Sheet for searching handwriting, text, and audio transcriptions across all notebooks.
struct HandwritingSearchView: View {
    @EnvironmentObject var store: NotebookStore
    @Binding var isPresented: Bool
    @State private var query = ""
    @State private var results: [SearchResult] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "doc.text.magnifyingglass")
                    .foregroundStyle(Color.accentColor)
                Text("Search Notes")
                    .font(.headline)
                Spacer()
                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            // Search field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tertiary)
                TextField("Search handwriting, text, audio...", text: $query)
                    .textFieldStyle(.plain)
                    .focused($isQueryFocused)
                    .onSubmit { performSearch() }
                if isSearching {
                    ProgressView()
                        .scaleEffect(0.6)
                        .frame(width: 16, height: 16)
                }
                if !query.isEmpty && !isSearching {
                    Button {
                        query = ""
                        results = []
                        hasSearched = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            Divider()

            // Results area
            if !hasSearched && results.isEmpty {
                // Initial state
                VStack(spacing: 8) {
                    Image(systemName: "text.magnifyingglass")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("Search across all your notebooks")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Handwriting, typed text, and audio transcriptions")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if hasSearched && results.isEmpty && !isSearching {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundStyle(.tertiary)
                    Text("No results for \"\(query)\"")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Try a different search term")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if !results.isEmpty {
                    Text("\(results.count) result\(results.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                }

                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(results) { result in
                            Button {
                                navigateToResult(result)
                                isPresented = false
                            } label: {
                                searchResultRow(result)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }
            }
        }
        .frame(minWidth: 380, idealWidth: 440, maxWidth: 500, minHeight: 350, idealHeight: 460, maxHeight: 550)
        .onAppear { isQueryFocused = true }
    }

    private func searchResultRow(_ result: SearchResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: sourceIcon(result.source))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
                .font(.callout)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(result.notebookName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    Text("p.\(result.pageIndex + 1)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.secondary.opacity(0.1)))
                }
                Text(snippetText(result.matchedText))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.quaternary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(0.03))
        )
        .contentShape(Rectangle())
    }

    private func sourceIcon(_ source: SearchResult.SearchSource) -> String {
        switch source {
        case .handwriting: return "pencil.tip"
        case .textOverlay: return "textformat"
        case .audioTranscription: return "waveform"
        }
    }

    private func snippetText(_ text: String) -> String {
        let maxLen = 120
        guard text.count > maxLen else { return text }

        if let range = text.range(of: query, options: .caseInsensitive) {
            let start = text.index(range.lowerBound, offsetBy: -40, limitedBy: text.startIndex) ?? text.startIndex
            let end = text.index(range.upperBound, offsetBy: 40, limitedBy: text.endIndex) ?? text.endIndex
            var s = String(text[start..<end])
            if start != text.startIndex { s = "..." + s }
            if end != text.endIndex { s += "..." }
            return s
        }
        return String(text.prefix(maxLen)) + "..."
    }

    private func performSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        hasSearched = true
        Task {
            results = await HandwritingRecognizer.search(query: q, in: store.notebooks)
            isSearching = false
        }
    }

    private func navigateToResult(_ result: SearchResult) {
        store.selectNotebook(id: result.notebookID)
        if let notebook = store.selectedNotebook,
           result.pageIndex < notebook.pages.count {
            store.currentPageIndex = result.pageIndex
        }
    }
}
