import SwiftUI

/// Bottom bar for navigating between pages with page indicator, add/delete, template badge.
struct PageNavigationView: View {
    @EnvironmentObject var store: NotebookStore

    var body: some View {
        if let notebook = store.selectedNotebook {
            HStack(spacing: 10) {
                // Navigation
                HStack(spacing: 2) {
                    Button {
                        store.goToPreviousPage()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.currentPageIndex <= 0)
                    .keyboardShortcut(.leftArrow, modifiers: [.command])
                    .help("Previous page")

                    Text("\(store.currentPageIndex + 1) / \(notebook.pageCount)")
                        .font(.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 36)

                    Button {
                        store.goToNextPage()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.currentPageIndex >= notebook.pageCount - 1)
                    .keyboardShortcut(.rightArrow, modifiers: [.command])
                    .help("Next page")
                }

                // Template badge
                if let page = store.currentPage, page.template != .blank {
                    HStack(spacing: 3) {
                        Image(systemName: page.template.icon)
                            .font(.system(size: 9))
                        Text(page.template.rawValue)
                            .font(.caption2)
                    }
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.1)))
                }

                Spacer()

                // Page actions
                HStack(spacing: 6) {
                    Button {
                        store.addPage()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Add page")

                    Button {
                        store.deletePage(at: store.currentPageIndex)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(notebook.pageCount <= 1 ? Color.gray.opacity(0.4) : Color.red.opacity(0.6))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(notebook.pageCount <= 1)
                    .help("Delete page")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(.bar)
        }
    }
}
