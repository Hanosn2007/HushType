// Standalone macOS 14+ experiment. Build ProgressiveBlur.metal into
// Contents/Resources/default.metallib before running; the app loads it explicitly.
import AppKit
import SwiftUI

@main
struct ShaderDemoApp: App {
    var body: some Scene {
        WindowGroup("B10 · 搜索圆角对齐") {
            ShaderDemo().frame(minWidth: 850, minHeight: 600)
        }
        .defaultSize(width: 950, height: 650)
        .windowStyle(.titleBar).windowToolbarStyle(.unified)
    }
}

struct ShaderDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sidebarExpanded = true
    @State private var chrome = ShaderChromeMetrics()
    @State private var selected = "General"
    @State private var search = ""
    private var isHistory: Bool { selected == "History" }

    var body: some View {
        ShaderChromeLayout(progress: sidebarExpanded ? 1 : 0,
                           minimumToggleX: chrome.minimumToggleX,
                           titlebarCenterY: chrome.titlebarCenterY,
                           detailLayoutProgress: isHistory ? (sidebarExpanded ? 1 : 0) : nil) {
            ShaderDetail(headerBottom: max(64, chrome.titlebarCenterY + 28), search: isHistory ? search : "")
                .clipped().transaction { if isHistory { $0.animation = nil } }
            ShaderSidebar(topInset: max(48, chrome.titlebarCenterY + 22), selected: $selected)
                // Leave the native glass rim uncovered by the scroll/tint layers.
                .clipShape(RoundedRectangle(cornerRadius: 20).inset(by: 1.5))
                .modifier(ShaderSidebarSurface())
                .allowsHitTesting(sidebarExpanded).accessibilityHidden(!sidebarExpanded)
            ChromeFadeLayer(progress: sidebarExpanded ? 1 : 0,
                            minimumToggleX: chrome.minimumToggleX,
                            titlebarCenterY: chrome.titlebarCenterY,
                            detailLayoutProgress: isHistory ? (sidebarExpanded ? 1 : 0) : nil,
                            hasSearch: isHistory)
                .allowsHitTesting(false).accessibilityHidden(true)
            Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { sidebarExpanded.toggle() } } label: {
                Image(systemName: "sidebar.left").font(.system(size: 18)).frame(width: 36, height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Show or hide sidebar").accessibilityLabel("Show or hide sidebar")
            .accessibilityIdentifier("shader-demo.sidebar-toggle")
            .modifier(ToggleGlassBackdrop(progress: sidebarExpanded ? 1 : 0, minimumToggleX: chrome.minimumToggleX))
            HStack(spacing: 16) {
                ShaderHeader(selected: $selected)
                Spacer(minLength: 8)
                if isHistory {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("搜索示例记录", text: $search).textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 12).frame(width: 190, height: 36)
                    .clipShape(Capsule())
                    .glassEffect(.regular, in: Capsule())
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .modifier(ShaderToolbarChrome())
        .background(Color(nsColor: .windowBackgroundColor))
        .background(ShaderChromeReader { chrome = $0 })
        .clipped().ignoresSafeArea(.container, edges: .top)
    }
}


// A persistent icon; only its glass backdrop fades with the same layout progress.
private struct ToggleGlassBackdrop: ViewModifier, Animatable {
    var progress: CGFloat
    let minimumToggleX: CGFloat
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    private var glassOpacity: Double { toggleGlassOpacity(progress, minimumToggleX) }
    func body(content: Content) -> some View {
        content.background {
            Color.clear.frame(width: 44, height: 36)
                .glassEffect(.regular, in: Capsule())
                .opacity(glassOpacity).allowsHitTesting(false)
        }
    }
}

private enum ShaderPages {
    static let rows = ["General", "Dictation", "History", "Updates"] + (1...30).map { "History sample \($0)" }
}

private struct ShaderHeader: View {
    @Binding var selected: String
    private var index: Int { ShaderPages.rows.firstIndex(of: selected) ?? 0 }
    var body: some View {
        HStack(spacing: 14) {
            ShaderNavigationButtons(
                backDisabled: index == 0,
                forwardDisabled: index == ShaderPages.rows.count - 1,
                backLabel: "上一页", forwardLabel: "下一页",
                back: { selected = ShaderPages.rows[index - 1] },
                forward: { selected = ShaderPages.rows[index + 1] })
            Text(selected).font(.headline).lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)

    }
}

struct ShaderToolbarChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .toolbar {
                if #available(macOS 26.0, *) {
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 40).accessibilityHidden(true)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .principal) {
                        Color.clear.frame(width: 1, height: 40).accessibilityHidden(true)
                    }
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .toolbar(removing: .title)
    }
}

struct ShaderNavigationButtons: View {
    let backDisabled: Bool
    let forwardDisabled: Bool
    let backLabel: String
    let forwardLabel: String
    let back: () -> Void
    let forward: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .frame(width: 35, height: 36).contentShape(Rectangle())
            }
            .disabled(backDisabled)
            .accessibilityLabel(backLabel)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 18)
            Button(action: forward) {
                Image(systemName: "chevron.right")
                    .frame(width: 35, height: 36).contentShape(Rectangle())
            }
            .disabled(forwardDisabled)
            .accessibilityLabel(forwardLabel)
        }
        .font(.system(size: 18))
        .buttonStyle(.plain)
        .glassEffect(.regular, in: Capsule())
        .fixedSize()
    }
}


// Experimental replacement for List: every row is ordinary SwiftUI content.
private struct ShaderSidebar: View {
    let topInset: CGFloat
    @Binding var selected: String
    @Environment(\.controlActiveState) private var activeState
    private let rows = ShaderPages.rows
    var body: some View {
        ProgressiveBlurScroll(blurHeight: topInset) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(rows, id: \.self) { row in
                    // Keep the sampled subtree entirely drawn content: no
                    // native-backed Button label or lazy row recycling.
                    Text(row).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(selected == row ? (activeState == .inactive ? Color.gray.opacity(0.25) : Color.accentColor.opacity(0.18)) : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                        .onTapGesture { selected = row }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { selected = row }
                }
            }
            // Resolve dynamic label/vibrancy before Metal samples the glyphs.
            .foregroundStyle(Color(nsColor: activeState == .inactive ? .secondaryLabelColor : .labelColor))
            .drawingGroup(opaque: false)
            // Sampled layer starts at sidebar y=0; rows can scroll into its top band.
            .padding(.top, topInset).padding(.horizontal, 8).padding(.bottom, 8)
        }
    }
}

// Kept outside the sampled stack to match the accepted settings sidebar chrome.
private struct ShaderSidebarSurface: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // Glass owns only the background, never the shader/text subtree.
            content.background {
                Color.clear.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20))
            }
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

// Experimental replacement for Form: the actual card stack gets the shader.
private struct ShaderDetail: View {
    let headerBottom: CGFloat
    var search: String = ""
    private var matchingRows: [Int] {
        (0..<32).filter { search.isEmpty || "Setting \($0 + 1)".localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        ProgressiveBlurScroll(blurHeight: headerBottom) {
            LazyVStack(alignment: .leading, spacing: 14) { ForEach(matchingRows, id: \.self) { ShaderCard(index: $0) } }
                // Layer starts at detail y=0; this is a static titlebar margin.
                .padding(.top, headerBottom + 24).padding(.horizontal, 24).padding(.bottom, 24)
        }
    }
}

// Content remains unfiltered. The root draws the fade below the glass controls.
private struct ProgressiveBlurScroll<Content: View>: View {
    let blurHeight: CGFloat
    @ViewBuilder var content: () -> Content
    var body: some View { ScrollView { content() } }
}

private func toggleGlassOpacity(_ progress: CGFloat, _ minimumToggleX: CGFloat) -> Double {
    let right = 188 * min(1, max(0, progress))
    let gap = max(minimumToggleX, right - 44) - 4 - right
    let startingGap = max(1, minimumToggleX - 4)
    let t = min(1, max(0, (gap / startingGap - 0.2) / 0.8))
    return Double(t * t * (3 - 2 * t))
}

// One animation progress drives the content frames, glass and fade openings.
// This layer is below the actual controls; it cannot tint or clip their glyphs.
private struct ChromeFadeLayer: View, Animatable {
    var progress: CGFloat
    let minimumToggleX, titlebarCenterY: CGFloat
    let detailLayoutProgress: CGFloat?
    let hasSearch: Bool
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    var body: some View {
        GeometryReader { geometry in
            let f = ShaderChromeFrames(size: geometry.size, progress: progress,
                minimumToggleX: minimumToggleX, titlebarCenterY: titlebarCenterY,
                detailLayoutProgress: detailLayoutProgress)
            let navigation = CGRect(x: f.header.minX, y: f.header.minY, width: 71, height: 36)
            let search = CGRect(x: f.header.maxX - 190, y: f.header.minY, width: 190, height: 36)
            let toggle = f.toggle.insetBy(dx: -4, dy: 0)
            ZStack(alignment: .topLeading) {
                fade(in: f.detail, height: max(64, titlebarCenterY + 28), sidebar: false,
                     navigation: navigation, search: search, toggle: toggle)
                fade(in: f.sidebar, height: max(48, titlebarCenterY + 22), sidebar: true,
                     navigation: navigation, search: search, toggle: toggle)
            }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
    }
    private func fade(in frame: CGRect, height: CGFloat, sidebar: Bool,
                      navigation: CGRect, search: CGRect, toggle: CGRect) -> some View {
        LinearGradient(stops: [
            .init(color: Color(nsColor: .windowBackgroundColor), location: 0),
            .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.7), location: 0.35),
            .init(color: Color(nsColor: .windowBackgroundColor).opacity(0.22), location: 0.72),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .frame(width: frame.width, height: height)
        .mask(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.white)
                opening(navigation, relativeTo: frame, opacity: 1)
                if hasSearch { opening(search, relativeTo: frame, opacity: 1) }
                opening(toggle, relativeTo: frame, opacity: toggleGlassOpacity(progress, minimumToggleX))
            }
            .frame(width: frame.width, height: height)
            .compositingGroup()
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: sidebar ? 20 : 0).inset(by: sidebar ? 1.5 : 0))
        .offset(x: frame.minX, y: frame.minY)
    }
    private func opening(_ hole: CGRect, relativeTo frame: CGRect, opacity: Double) -> some View {
        Capsule().fill(.black.opacity(opacity))
            .frame(width: hole.width, height: hole.height)
            .offset(x: hole.minX - frame.minX, y: hole.minY - frame.minY)
            .blendMode(.destinationOut)
    }
}

private struct ShaderCard: View {
    let index: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Setting \(index + 1)").font(.headline)
            Text("This actual SwiftUI card stack is sampled in two Gaussian passes while the chrome controls stay sharp.").foregroundStyle(.secondary)
            ShaderToggle(label: "Enable this option", isOn: index.isMultiple(of: 3))
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}

// Avoid an AppKit-backed Toggle inside the sampled layer.
private struct ShaderToggle: View {
    let label: String; let isOn: Bool
    var body: some View {
        HStack { Text(label); Spacer(); Capsule().fill(isOn ? Color.accentColor : .secondary.opacity(0.35)).frame(width: 34, height: 20).overlay(Circle().fill(.white).frame(width: 16, height: 16).offset(x: isOn ? 7 : -7)) }
            .accessibilityElement(children: .combine).accessibilityLabel(label).accessibilityValue(isOn ? "On" : "Off")
    }
}

// Same one-progress geometry as db9a9e0. Detail begins at y=0 so its sampled
// ScrollView layer can move under the titlebar; its content inset is above.
private struct ShaderChromeFrames {
    let sidebar, detail, toggle, header: CGRect
    init(size: CGSize, progress: CGFloat, sidebarWidth: CGFloat = 180, minimumToggleX: CGFloat, titlebarCenterY: CGFloat, detailLayoutProgress: CGFloat?) {
        let p = min(1, max(0, progress)), sidebarRight = (sidebarWidth + 8) * p, toggleX = max(minimumToggleX, sidebarRight - 44), headerX = max(toggleX + 52, sidebarRight + 18)
        sidebar = CGRect(x: sidebarRight - sidebarWidth, y: 8, width: sidebarWidth, height: max(0, size.height - 16))
        detail = CGRect(x: sidebarRight, y: 0, width: max(0, size.width - (sidebarWidth + 8) * min(1, max(0, detailLayoutProgress ?? p))), height: size.height)
        toggle = CGRect(x: toggleX, y: titlebarCenterY - 18, width: 36, height: 36)
        // Match the search capsule's right inset to its top inset, so its
        // upper-right arc nests inside the window corner rather than the cards.
        let searchEdgeInset = max(8, titlebarCenterY - 18)
        header = CGRect(x: headerX, y: titlebarCenterY - 18, width: max(0, size.width - headerX - searchEdgeInset), height: 36)
    }
}

private struct ShaderChromeLayout: Layout {
    var progress, minimumToggleX, titlebarCenterY: CGFloat
    var detailLayoutProgress: CGFloat?
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 950, height: 650)) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 5 else { return }; let f = ShaderChromeFrames(size: bounds.size, progress: progress, minimumToggleX: minimumToggleX, titlebarCenterY: titlebarCenterY, detailLayoutProgress: detailLayoutProgress)
        for (view, frame) in zip(subviews, [f.detail, f.sidebar, CGRect(origin: .zero, size: bounds.size), f.toggle, f.header]) { view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size)) }
    }
}

private struct ShaderChromeMetrics: Equatable { var minimumToggleX: CGFloat = 100; var titlebarCenterY: CGFloat = 28 }
private struct ShaderChromeReader: NSViewRepresentable {
    let onChange: (ShaderChromeMetrics) -> Void
    func makeNSView(context: Context) -> Reader { let v = Reader(); v.onChange = onChange; return v }
    func updateNSView(_ view: Reader, context: Context) { view.onChange = onChange; view.scheduleRead() }
    final class Reader: NSView {
        override var isFlipped: Bool { true }; var onChange: ((ShaderChromeMetrics) -> Void)?; private var scheduled = false; private var previous: ShaderChromeMetrics?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scheduleRead() }; override func layout() { super.layout(); scheduleRead() }
        func scheduleRead() { guard !scheduled else { return }; scheduled = true; DispatchQueue.main.async { [weak self] in
            guard let self else { return }; self.scheduled = false; guard let window = self.window, self.bounds.height > 0 else { return }
            let frames = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }.filter { !$0.isHiddenOrHasHiddenAncestor }.map { self.convert($0.bounds, from: $0) }
            var next = ShaderChromeMetrics(); if let right = frames.map(\.maxX).max(), let y = frames.first?.midY { next.minimumToggleX = right + 16; next.titlebarCenterY = y } else if window.styleMask.contains(.fullScreen) { next.minimumToggleX = 16 }
            guard next != self.previous else { return }; self.previous = next; self.onChange?(next)
        } }
    }
}
