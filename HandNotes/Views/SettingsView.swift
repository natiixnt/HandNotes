import SwiftUI

/// App settings popover with canvas, tool, and appearance preferences.
struct SettingsView: View {
    @EnvironmentObject var store: NotebookStore
    @Binding var isPresented: Bool
    @Binding var selectedColor: Color
    @Binding var toolWidth: CGFloat

    @AppStorage("showGridOverlay") private var showGridOverlay = false
    @AppStorage("snapToGrid") private var snapToGrid = false
    @AppStorage("gridSpacing") private var gridSpacing: Double = 20
    @AppStorage("autoSaveEnabled") private var autoSaveEnabled = true
    @AppStorage("strokeSmoothing") private var strokeSmoothing: Double = 0.5
    @AppStorage("pressureSensitivity") private var pressureSensitivity: Double = 1.0

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "gearshape")
                    .foregroundStyle(Color.accentColor)
                Text("Settings")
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
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // MARK: - Page Defaults
                    settingsSection("Page Defaults") {
                        HStack {
                            Text("Default Template")
                                .font(.callout)
                            Spacer()
                            Picker("", selection: $store.defaultTemplate) {
                                ForEach(PageTemplate.allCases, id: \.self) { template in
                                    Text(template.rawValue).tag(template)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 120)
                        }
                    }

                    // MARK: - Drawing
                    settingsSection("Drawing") {
                        VStack(spacing: 10) {
                            HStack {
                                Text("Stroke Smoothing")
                                    .font(.callout)
                                Spacer()
                                Slider(value: $strokeSmoothing, in: 0...1, step: 0.1)
                                    .frame(width: 100)
                                    .controlSize(.small)
                                Text("\(Int(strokeSmoothing * 100))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, alignment: .trailing)
                            }

                            HStack {
                                Text("Pressure Sensitivity")
                                    .font(.callout)
                                Spacer()
                                Slider(value: $pressureSensitivity, in: 0.2...2.0, step: 0.1)
                                    .frame(width: 100)
                                    .controlSize(.small)
                                Text(String(format: "%.1f", pressureSensitivity))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 32, alignment: .trailing)
                            }
                        }
                    }

                    // MARK: - Grid & Snap
                    settingsSection("Grid & Snapping") {
                        VStack(spacing: 10) {
                            Toggle("Show Grid Overlay", isOn: $showGridOverlay)
                                .font(.callout)

                            Toggle("Snap to Grid", isOn: $snapToGrid)
                                .font(.callout)
                                .disabled(!showGridOverlay)

                            if showGridOverlay {
                                HStack {
                                    Text("Grid Spacing")
                                        .font(.callout)
                                    Spacer()
                                    Slider(value: $gridSpacing, in: 10...50, step: 5)
                                        .frame(width: 100)
                                        .controlSize(.small)
                                    Text("\(Int(gridSpacing)) pt")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(width: 36, alignment: .trailing)
                                }
                            }
                        }
                    }

                    // MARK: - Save
                    settingsSection("Storage") {
                        Toggle("Auto-save (2s delay)", isOn: $autoSaveEnabled)
                            .font(.callout)

                        Button {
                            store.saveNotebooks()
                            store.saveFolders()
                        } label: {
                            Label("Save Now", systemImage: "arrow.down.doc")
                                .font(.callout)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(16)
            }
        }
        .frame(width: 340, height: 420)
    }

    @ViewBuilder
    private func settingsSection(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .textCase(.uppercase)

            VStack(alignment: .leading, spacing: 6) {
                content()
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.primary.opacity(0.05), lineWidth: 0.5)
            )
        }
    }
}
