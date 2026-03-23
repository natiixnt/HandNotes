import SwiftUI

/// Popover for selecting a page template with preview thumbnails.
struct TemplatePickerView: View {
    @EnvironmentObject var store: NotebookStore
    @Binding var isPresented: Bool
    var onSelect: (PageTemplate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "doc.badge.plus")
                    .foregroundStyle(Color.accentColor)
                Text("Page Template")
                    .font(.headline)
                Spacer()
                Button {
                    isPresented = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ], spacing: 12) {
                ForEach(PageTemplate.allCases, id: \.self) { template in
                    let isActive = store.currentPage?.template == template
                    Button {
                        onSelect(template)
                    } label: {
                        VStack(spacing: 6) {
                            // Icon-based preview (faster than rendering)
                            ZStack {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .frame(width: 56, height: 72)
                                    .shadow(color: .black.opacity(0.08), radius: 2, y: 1)

                                Image(systemName: template.icon)
                                    .font(.title3)
                                    .foregroundStyle(isActive ? Color.accentColor : .secondary)
                            }
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(
                                        isActive ? Color.accentColor : Color.clear,
                                        lineWidth: 2
                                    )
                            )

                            Text(template.rawValue)
                                .font(.caption2)
                                .foregroundStyle(isActive ? Color.accentColor : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            HStack {
                Text("Default:")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("", selection: $store.defaultTemplate) {
                    ForEach(PageTemplate.allCases, id: \.self) { template in
                        Text(template.rawValue).tag(template)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .font(.caption)
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}
