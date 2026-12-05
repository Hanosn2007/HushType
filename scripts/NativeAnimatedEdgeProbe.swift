// Standalone macOS 26.1 probe for an AppKit sidebar collapse and a titlebar
// accessory button that follows the sidebar's rendered edge. This is an
// experiment only; it does not make a claim about visual acceptance.
import AppKit
import QuartzCore
import SwiftUI

@main
struct NativeAnimatedEdgeProbe {
    static func main() {
        let application = NSApplication.shared
        let delegate = ProbeAppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        application.run()
    }
}

@MainActor
private final class ProbeAppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: ProbeWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = ProbeWindowController()
        windowController = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)

        if CommandLine.arguments.contains("--self-test") {
            controller.runSelfTest()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
private final class ProbeWindowController: NSWindowController {
    private let splitController = NSSplitViewController()
    private let sidebarHost = NSHostingController(rootView: SidebarProbeView())
    private let detailHost = NSHostingController(rootView: DetailProbeView())
    private let sidebarItem: NSSplitViewItem
    private let titlebarAccessory = NSTitlebarAccessoryViewController()
    private let titlebarContainer = NSView(frame: NSRect(x: 0, y: 0, width: 56, height: 28))
    private let toggleButton = NSButton()
    private let logger = ProbeLogger()

    private var displayLink: CADisplayLink?
    private var requestedCollapsed = false
    private var sampleUntil: TimeInterval = 0
    private var endWorkItem: DispatchWorkItem?

    private let buttonID: String

    init() {
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarHost)
        self.sidebarItem = sidebarItem
        self.buttonID = "native-sidebar-toggle-\(UUID().uuidString)"

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 950, height: 650),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 850, height: 600)
        window.title = "Native Animated Edge Probe"
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified

        super.init(window: window)

        sidebarItem.minimumThickness = 180
        sidebarItem.maximumThickness = 220
        sidebarItem.canCollapse = true
        sidebarItem.collapseBehavior = .useConstraints

        let detailItem = NSSplitViewItem(viewController: detailHost)
        let headerAccessory = NSSplitViewItemAccessoryViewController()
        headerAccessory.view = NSHostingView(rootView: DetailHeaderView())
        headerAccessory.view.frame = NSRect(x: 0, y: 0, width: 400, height: 58)
        if #available(macOS 26.1, *) {
            headerAccessory.preferredScrollEdgeEffectStyle = .soft
        }
        detailItem.addTopAlignedAccessoryViewController(headerAccessory)

        splitController.addSplitViewItem(sidebarItem)
        splitController.addSplitViewItem(detailItem)
        splitController.splitView.dividerStyle = .thin
        window.contentViewController = splitController

        // Own layers permit a public presentation-layer reading without walking
        // framework-owned subviews. The model frame can jump to its end value.
        sidebarHost.view.wantsLayer = true
        toggleButton.wantsLayer = true

        configureTitlebarToggle(in: window)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.center()
        installDisplayLink()
        DispatchQueue.main.async { [weak self] in
            self?.sampleAndPlaceButton()
        }
    }

    private func configureTitlebarToggle(in window: NSWindow) {
        titlebarContainer.wantsLayer = true
        titlebarContainer.autoresizesSubviews = true

        let image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Toggle sidebar")
        toggleButton.image = image
        toggleButton.imagePosition = .imageOnly
        toggleButton.bezelStyle = .toolbar
        toggleButton.isBordered = true
        toggleButton.target = self
        toggleButton.action = #selector(toggleSidebar(_:))
        toggleButton.identifier = NSUserInterfaceItemIdentifier(buttonID)
        toggleButton.toolTip = "Toggle sidebar"
        toggleButton.frame = NSRect(x: 28, y: 1, width: 28, height: 26)
        toggleButton.autoresizingMask = [.minXMargin]
        titlebarContainer.addSubview(toggleButton)

        titlebarAccessory.view = titlebarContainer
        titlebarAccessory.layoutAttribute = .left
        if #available(macOS 26.1, *) {
            titlebarAccessory.preferredScrollEdgeEffectStyle = .soft
        }
        window.addTitlebarAccessoryViewController(titlebarAccessory)
    }

    @objc private func toggleSidebar(_ sender: Any?) {
        requestedCollapsed.toggle()
        beginToggle(to: requestedCollapsed)
    }

    private func beginToggle(to collapsed: Bool) {
        endWorkItem?.cancel()
        requestedCollapsed = collapsed
        sampleUntil = ProcessInfo.processInfo.systemUptime + 0.55
        logger.write(
            event: "start",
            sidebarRight: renderedSidebarRight(),
            buttonX: renderedButtonX(),
            minButtonX: minimumButtonX(),
            collapsed: collapsed,
            buttonID: buttonID
        )

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sidebarItem.animator().isCollapsed = collapsed
        }

        let completion = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.sampleAndPlaceButton()
            self.logger.write(
                event: "end",
                sidebarRight: self.renderedSidebarRight(),
                buttonX: self.renderedButtonX(),
                minButtonX: self.minimumButtonX(),
                collapsed: self.sidebarItem.isCollapsed,
                buttonID: self.buttonID
            )
        }
        endWorkItem = completion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.40, execute: completion)
    }

    private func installDisplayLink() {
        guard let hostView = window?.contentView else { return }
        let link = hostView.displayLink(target: self, selector: #selector(displayLinkFired(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func displayLinkFired(_ link: CADisplayLink) {
        guard ProcessInfo.processInfo.systemUptime <= sampleUntil else { return }
        sampleAndPlaceButton()
    }

    private func sampleAndPlaceButton() {
        let sidebarRight = renderedSidebarRight()
        let minimumX = minimumButtonX()
        let targetX = max(minimumX, sidebarRight - 44)
        placeButton(at: targetX)
        logger.write(
            event: "sample",
            sidebarRight: sidebarRight,
            buttonX: renderedButtonX(),
            minButtonX: minimumX,
            collapsed: sidebarItem.isCollapsed,
            buttonID: buttonID
        )
    }

    private func placeButton(at targetX: CGFloat) {
        let currentX = modelButtonX()
        let width = max(28, titlebarContainer.frame.width + targetX - currentX)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            titlebarContainer.setFrameSize(NSSize(width: width, height: titlebarContainer.frame.height))
            titlebarContainer.layoutSubtreeIfNeeded()
        }
    }

    // Read the rendered layer position when Core Animation supplies one; the
    // model view's frame is only a fallback and is not treated as proof of a
    // continuous animation.
    private func renderedSidebarRight() -> CGFloat {
        // A collapsed item retains its old model frame after its presentation
        // layer disappears. That stale frame is not a visible sidebar edge.
        if sidebarHost.view.isHiddenOrHasHiddenAncestor { return 0 }
        return renderedRight(of: sidebarHost.view) ?? modelRight(of: sidebarHost.view)
    }

    private func renderedButtonX() -> CGFloat {
        renderedLeft(of: toggleButton) ?? modelButtonX()
    }

    private func modelButtonX() -> CGFloat {
        guard let contentView = window?.contentView else { return 0 }
        return toggleButton.convert(toggleButton.bounds, to: contentView).minX
    }

    private func modelRight(of view: NSView) -> CGFloat {
        guard let contentView = window?.contentView else { return 0 }
        return view.convert(view.bounds, to: contentView).maxX
    }

    private func renderedRight(of view: NSView) -> CGFloat? {
        renderedRect(of: view)?.maxX
    }

    private func renderedLeft(of view: NSView) -> CGFloat? {
        renderedRect(of: view)?.minX
    }

    private func renderedRect(of view: NSView) -> CGRect? {
        guard let contentLayer = window?.contentView?.layer,
              let presentation = view.layer?.presentation()
        else { return nil }
        // Convert between presentation layers when possible. Falling back to
        // the content model layer is only a coordinate fallback, not evidence
        // that Core Animation exposed an intermediate sidebar frame.
        return presentation.convert(presentation.bounds, to: contentLayer.presentation() ?? contentLayer)
    }

    private func minimumButtonX() -> CGFloat {
        guard let window, let contentView = window.contentView else { return 16 }
        let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        let rightmost = buttons.compactMap { type -> CGFloat? in
            guard let button = window.standardWindowButton(type), !button.isHidden else { return nil }
            return button.convert(button.bounds, to: contentView).maxX
        }.max() ?? 0
        return rightmost + 16
    }

    func runSelfTest() {
        // The probe calls only its own action path; it never injects system input.
        // Each pair reverses before the preceding 0.28-second AppKit animation
        // completes, exercising rapid user clicks without input injection.
        let fullCycles = CommandLine.arguments.contains("--full-cycles")
        let plan: [(TimeInterval, Bool)] = fullCycles
            ? [(0.8, true), (1.6, false), (2.4, true), (3.2, false)]
            : [(0.15, true), (0.33, false), (0.78, true), (0.96, false)]
        for (delay, collapsed) in plan {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.beginToggle(to: collapsed)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (fullCycles ? 4.0 : 1.65)) {
            NSApp.terminate(nil)
        }
    }

    deinit {
        displayLink?.invalidate()
    }
}

private struct SidebarProbeView: View {
    var body: some View {
        List(1...48, id: \.self) { index in
            Label("Sidebar item \(index)", systemImage: index.isMultiple(of: 3) ? "waveform" : "folder")
        }
        .navigationTitle("Sidebar")
    }
}

private struct DetailHeaderView: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Native top accessory")
                    .font(.headline)
                Text("macOS 26.1 soft scroll-edge effect probe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .frame(height: 58)
    }
}

private struct DetailProbeView: View {
    var body: some View {
        TabView {
            Form {
                Section("Form") {
                    Text("A native Form is included to exercise a long AppKit-backed scrolling surface.")
                }
                ForEach(1...22, id: \.self) { index in
                    Section("Form section \(index)") {
                        Text("Scroll this content under the top accessory to inspect the native soft edge.")
                        Toggle("Example control \(index)", isOn: .constant(index.isMultiple(of: 2)))
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem { Text("Form") }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(1...60, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ScrollView row \(index)").font(.headline)
                            Text("Long SwiftUI scrolling content for the native soft edge.")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(20)
            }
            .tabItem { Text("ScrollView") }
        }
    }
}

private final class ProbeLogger {
    private let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HUSHTYPE_PROBE_LOG"] ?? "/tmp/hushtype-native-animation-probe.jsonl")

    func write(
        event: String,
        sidebarRight: CGFloat,
        buttonX: CGFloat,
        minButtonX: CGFloat,
        collapsed: Bool,
        buttonID: String
    ) {
        let entry: [String: Any] = [
            "event": event,
            "time": ProcessInfo.processInfo.systemUptime,
            "sidebarRight": Double(sidebarRight),
            "buttonX": Double(buttonX),
            "minButtonX": Double(minButtonX),
            "targetX": Double(max(minButtonX, sidebarRight - 44)),
            "buttonID": buttonID,
            "collapsed": collapsed,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: entry),
              let line = String(data: data, encoding: .utf8)?.appending("\n").data(using: .utf8)
        else { return }

        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: line)
    }
}
