// Standalone macOS 26 probe for SwiftUI's native scroll-edge effect.
//
// This deliberately avoids HushType's custom SettingsChromeLayout, overlays,
// and ignoresSafeArea calls. The real safeAreaBar supplies the pinned controls
// whose geometry lets the underlying NSScrollView create its top edge effect.
import SwiftUI

@main
struct NativeScrollEdgeProbe: App {
    var body: some Scene {
        Window("原生顶部渐模糊对照", id: "native-scroll-edge-probe") {
            ProbeRootView()
                .frame(minWidth: 820, minHeight: 560)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 940, height: 640)
    }
}

private struct ProbeRootView: View {
    @State private var selection: ProbeSection? = .overview
    @State private var contentKind: DetailContentKind = .form

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(ProbeSection.allCases) { section in
                    Label(section.title, systemImage: section.symbolName).tag(section)
                }
                ForEach(1...30, id: \.self) { index in
                    Label("侧栏滚动测试 \(index)", systemImage: "folder")
                }
            }
            .navigationTitle("原生侧栏")
            .scrollEdgeEffectStyle(.soft, for: .top)
        } detail: {
            detailContent
                .safeAreaBar(edge: .top, spacing: 0) {
                    header
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .navigationTitle(selection?.title ?? "Scroll Edge Probe")
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch contentKind {
        case .form:
            ProbeForm(section: selection ?? .overview)
        case .scrollView:
            ProbeScrollView(section: selection ?? .overview)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selection?.title ?? "Scroll Edge Probe")
                    .font(.headline)
                Text("向上滚动，比较 Form 与 ScrollView 的顶部模糊")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 20)

            Picker("Detail container", selection: $contentKind) {
                ForEach(DetailContentKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
        .padding(.horizontal, 20)
        .frame(height: 64)
    }
}

private struct ProbeForm: View {
    let section: ProbeSection

    var body: some View {
        Form {
            Section("Form control") {
                Text("This is SwiftUI Form, normally backed by AppKit scrolling views on macOS.")
                    .foregroundStyle(.secondary)
                Toggle("Keep native styling", isOn: .constant(true))
            }

            ForEach(1...24, id: \.self) { index in
                Section("\(section.title) section \(index)") {
                    Text(sampleText(index))
                    HStack {
                        Text("Value")
                        Spacer()
                        Text(index.formatted())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func sampleText(_ index: Int) -> String {
        "Form row \(index). Move this text beneath the pinned header to inspect the soft blur transition."
    }
}

private struct ProbeScrollView: View {
    let section: ProbeSection

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(1...60, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(section.title) row \(index)")
                            .font(.headline)
                        Text("This is a pure SwiftUI ScrollView row. Scroll it beneath the safe-area bar and inspect the progressive soft edge.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(20)
        }
    }
}

private enum DetailContentKind: String, CaseIterable, Identifiable {
    case form
    case scrollView

    var id: Self { self }

    var title: String {
        switch self {
        case .form: "Form"
        case .scrollView: "ScrollView"
        }
    }
}

private enum ProbeSection: String, CaseIterable, Identifiable {
    case overview
    case dictation
    case history
    case model
    case dictionary
    case permissions
    case general

    var id: Self { self }

    var title: String {
        rawValue.capitalized
    }

    var symbolName: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .dictation: "mic"
        case .history: "clock.arrow.circlepath"
        case .model: "cpu"
        case .dictionary: "book"
        case .permissions: "checklist"
        case .general: "gear"
        }
    }
}
