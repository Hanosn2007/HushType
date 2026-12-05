// Isolated experiment A: variable backdrop blur for the settings chrome.
// Compile with BackdropDemo.swift. It intentionally does not touch app sources.
//
// Backdrop implementation adapted from Glur (MIT), revision
// ba4f05d3c9a608ec773b9305f2af6089390de68a, Copyright (c) João Gabriel
// Pozzobon dos Santos. The private API names are deliberately explicit here.
import AppKit
import QuartzCore
import SwiftUI

struct SettingsToolbarChrome: ViewModifier {
    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 40).accessibilityHidden(true) }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar(removing: .title)
    }
}

struct SettingsNavigationButtons: View {
    let backDisabled: Bool; let forwardDisabled: Bool
    let backLabel: String; let forwardLabel: String
    let back: () -> Void; let forward: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Button(action: back) { Image(systemName: "chevron.left").frame(width: 35, height: 36) }.disabled(backDisabled).accessibilityLabel(backLabel)
            Rectangle().fill(.primary.opacity(0.12)).frame(width: 1, height: 18)
            Button(action: forward) { Image(systemName: "chevron.right").frame(width: 35, height: 36) }.disabled(forwardDisabled).accessibilityLabel(forwardLabel)
        }.font(.system(size: 18)).buttonStyle(.plain).background(.ultraThinMaterial, in: Capsule()).overlay(Capsule().strokeBorder(.primary.opacity(0.12))).fixedSize()
    }
}

private struct SettingsTopBarHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
private extension EnvironmentValues {
    var settingsTopBarHeight: CGFloat { get { self[SettingsTopBarHeightKey.self] } set { self[SettingsTopBarHeightKey.self] = newValue } }
}

/// Leave the NSScrollView viewport at y=0. contentMargins reserves readable
/// content space while the overlay samples the rows which scroll beneath it.
struct SettingsTopScrollEdge: ViewModifier {
    private let explicitHeight: CGFloat?
    @Environment(\.settingsTopBarHeight) private var height
    init(height: CGFloat? = nil) { explicitHeight = height }
    func body(content: Content) -> some View {
        let edgeHeight = explicitHeight ?? height
        content
            .contentMargins(.top, edgeHeight, for: .scrollContent)
            .overlay(alignment: .top) {
                ZStack {
                    VariableBackdropBlur(radius: 8)
                    // A separate tint closes the seam with the window chrome.
                    LinearGradient(stops: (0...32).map { index in
                        let y = Double(index) / 32
                        return Gradient.Stop(color: Color(nsColor: .windowBackgroundColor).opacity((1 - y) * (1 - y) * (1 + 2 * y)), location: y)
                    }, startPoint: .top, endPoint: .bottom)
                }
                    .frame(height: edgeHeight)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

struct SettingsWindowShell<Detail: View, Sidebar: View, Header: View>: View {
    let toggleLabel: String; let expandedLabel: String; let collapsedLabel: String
    var stabilizesDetailWidth = false
    @ViewBuilder var detail: () -> Detail; @ViewBuilder var sidebar: () -> Sidebar; @ViewBuilder var header: () -> Header
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sidebarExpanded = true
    @State private var chrome = SettingsWindowChromeMetrics()

    var body: some View {
        SettingsChromeLayout(progress: sidebarExpanded ? 1 : 0, minimumToggleX: chrome.minimumToggleX, titlebarCenterY: chrome.titlebarCenterY, detailLayoutProgress: stabilizesDetailWidth ? (sidebarExpanded ? 1 : 0) : nil) {
            detail().environment(\.settingsTopBarHeight, max(64, chrome.titlebarCenterY + 28)).clipped().transaction { if stabilizesDetailWidth { $0.animation = nil } }
            sidebar()
                .modifier(SettingsSidebarTopInset(height: max(48, chrome.titlebarCenterY + 22)))
                // The scroll content and backdrop are both clipped before the rim.
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .modifier(SettingsSidebarSurface())
                .allowsHitTesting(sidebarExpanded).accessibilityHidden(!sidebarExpanded)
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { sidebarExpanded.toggle() }
            } label: { Image(systemName: "sidebar.left").font(.system(size: 18)).frame(width: 36, height: 36) }
                .buttonStyle(.plain).help(toggleLabel).accessibilityLabel(toggleLabel).accessibilityValue(sidebarExpanded ? expandedLabel : collapsedLabel).accessibilityIdentifier("hushtype.settings.sidebar-toggle")
            header().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .background(SettingsWindowChromeReader { chrome = $0 })
        .clipped().ignoresSafeArea(.container, edges: .top)
    }
}

/// Kept byte-for-byte in behavior with the accepted single-progress layout:
/// the toggle follows sidebarRight - 44 while the detail uses target-width state.
struct SettingsChromeFrames {
    let sidebar, detail, toggle, header: CGRect
    init(size: CGSize, progress: CGFloat, sidebarWidth: CGFloat = 180, minimumToggleX: CGFloat = 100, titlebarCenterY: CGFloat = 28, detailLayoutProgress: CGFloat? = nil) {
        let p = min(1, max(0, progress)); let sidebarRight = (sidebarWidth + 8) * p
        let toggleX = max(minimumToggleX, sidebarRight - 44); let headerX = max(toggleX + 52, sidebarRight + 18)
        let detailInset = (sidebarWidth + 8) * min(1, max(0, detailLayoutProgress ?? p))
        sidebar = CGRect(x: sidebarRight - sidebarWidth, y: 8, width: sidebarWidth, height: max(0, size.height - 16))
        detail = CGRect(x: sidebarRight, y: 0, width: max(0, size.width - detailInset), height: max(0, size.height))
        toggle = CGRect(x: toggleX, y: titlebarCenterY - 18, width: 36, height: 36)
        header = CGRect(x: headerX, y: titlebarCenterY - 18, width: max(0, size.width - headerX - 20), height: 36)
    }
}

struct SettingsChromeLayout: Layout {
    var progress: CGFloat; var minimumToggleX: CGFloat; var titlebarCenterY: CGFloat; var detailLayoutProgress: CGFloat? = nil
    var animatableData: CGFloat { get { progress } set { progress = newValue } }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions(by: CGSize(width: 950, height: 650)) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let f = SettingsChromeFrames(size: bounds.size, progress: progress, minimumToggleX: minimumToggleX, titlebarCenterY: titlebarCenterY, detailLayoutProgress: detailLayoutProgress)
        for (view, frame) in zip(subviews, [f.detail, f.sidebar, f.toggle, f.header]) { view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size)) }
    }
}

struct SettingsWindowChromeMetrics: Equatable { var minimumToggleX: CGFloat = 100; var titlebarCenterY: CGFloat = 28 }
struct SettingsWindowChromeReader: NSViewRepresentable {
    let onChange: (SettingsWindowChromeMetrics) -> Void
    func makeNSView(context: Context) -> Reader { let v = Reader(); v.onChange = onChange; return v }
    func updateNSView(_ view: Reader, context: Context) { view.onChange = onChange; view.scheduleRead() }
    final class Reader: NSView {
        override var isFlipped: Bool { true }; var onChange: ((SettingsWindowChromeMetrics) -> Void)?; private var scheduled = false; private var previous: SettingsWindowChromeMetrics?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); scheduleRead() }; override func layout() { super.layout(); scheduleRead() }
        func scheduleRead() { guard !scheduled else { return }; scheduled = true; DispatchQueue.main.async { [weak self] in guard let self else { return }; self.scheduled = false; guard let window = self.window, self.bounds.height > 0 else { return }; let frames = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }.filter { !$0.isHiddenOrHasHiddenAncestor }.map { self.convert($0.bounds, from: $0) }; var metrics = SettingsWindowChromeMetrics(); if let right = frames.map(\.maxX).max(), let center = frames.first?.midY { metrics.minimumToggleX = right + 16; metrics.titlebarCenterY = center } else if window.styleMask.contains(.fullScreen) { metrics.minimumToggleX = 16 }; guard metrics != self.previous else { return }; self.previous = metrics; self.onChange?(metrics) } }
    }
}

struct SettingsSidebarSurface: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

/// Sidebar rows use the same extended viewport and content-margin model as the
/// detail column, then the shell clips the whole result to its 20-point panel.
private struct SettingsSidebarTopInset: ViewModifier {
    let height: CGFloat
    func body(content: Content) -> some View {
        content
            .environment(\.settingsTopBarHeight, height)
            .modifier(SettingsTopScrollEdge(height: height))
    }
}

/// Private Core Animation backdrop experiment. A transparent-to-opaque alpha
/// mask maps radius 8 at the top -> 0 at the bottom; scale follows backingScaleFactor.
private struct VariableBackdropBlur: NSViewRepresentable {
    let radius: CGFloat
    func makeNSView(context: Context) -> BackdropView { BackdropView(radius: radius) }
    func updateNSView(_ view: BackdropView, context: Context) { view.update(radius: radius) }
    final class BackdropView: NSView {
        private var radius: CGFloat; private let fade = CAGradientLayer(); private let filter = BackdropBlurFilter(); private var backdrop: CALayer?
        init(radius: CGFloat) { self.radius = radius; super.init(frame: .zero); wantsLayer = true; layer?.masksToBounds = true; guard let object = filter.object, let backdrop = BackdropBlurFilter.makeBackdropLayer() else { return }; backdrop.filters = [object]; layer?.addSublayer(backdrop); self.backdrop = backdrop; apply() }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }; override var isOpaque: Bool { false }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if let scale = window?.backingScaleFactor { backdrop?.setValue(scale, forKey: "scale") } }
        override func layout() { super.layout(); CATransaction.begin(); CATransaction.setDisableActions(true); backdrop?.frame = bounds; fade.frame = bounds; CATransaction.commit() }
        func update(radius: CGFloat) { self.radius = radius; apply() }
        // Zero slope at both ends avoids a concentrated lip at the clear edge.
        private static func smoothRadius(at y: CGFloat) -> CGFloat {
            let t = 1 - y
            return t * t * (3 - 2 * t)
        }
        private func apply() { fade.startPoint = CGPoint(x: 0.5, y: 1); fade.endPoint = CGPoint(x: 0.5, y: 0); fade.colors = (0...32).map { NSColor.black.withAlphaComponent(Self.smoothRadius(at: CGFloat($0) / 32)).cgColor }; fade.locations = (0...32).map { NSNumber(value: Double($0) / 32) }; filter.setValue(radius, forKey: "inputRadius"); filter.setValue(fadeMaskImage(), forKey: "inputMaskImage"); filter.setValue(true, forKey: "inputNormalizeEdges") }
        private func fadeMaskImage() -> CGImage? { let size = CGSize(width: 1, height: 256); fade.frame = CGRect(origin: .zero, size: size); return fade.renderedImage(size: size) }
    }
}

private final class BackdropBlurFilter {
    let object: NSObject?
    init() { let selector = NSSelectorFromString("filterWithType:"); object = (NSClassFromString("CAFilter") as? NSObject.Type)?.perform(selector, with: "variableBlur")?.takeUnretainedValue() as? NSObject }
    func setValue(_ value: Any?, forKey key: String) { object?.setValue(value, forKey: key) }
    static func makeBackdropLayer() -> CALayer? { (NSClassFromString("CABackdropLayer") as? CALayer.Type)?.init() }
}

private extension CAGradientLayer {
    func renderedImage(size: CGSize) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        render(in: context)
        return context.makeImage()
    }
}
