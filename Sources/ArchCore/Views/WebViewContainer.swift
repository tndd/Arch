import AppKit
import SwiftUI
@preconcurrency import WebKit

public struct WebViewContainer: NSViewRepresentable {
    public let managedTab: ManagedWebTab?

    public init(managedTab: ManagedWebTab?) {
        self.managedTab = managedTab
    }

    public func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        return container
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        let targetWebView = managedTab?.webView

        if let current = nsView.subviews.first, current === targetWebView {
            return
        }

        for subview in nsView.subviews {
            subview.removeFromSuperview()
        }

        guard let targetWebView else { return }
        targetWebView.translatesAutoresizingMaskIntoConstraints = false
        nsView.addSubview(targetWebView)
        NSLayoutConstraint.activate([
            targetWebView.leadingAnchor.constraint(equalTo: nsView.leadingAnchor),
            targetWebView.trailingAnchor.constraint(equalTo: nsView.trailingAnchor),
            targetWebView.topAnchor.constraint(equalTo: nsView.topAnchor),
            targetWebView.bottomAnchor.constraint(equalTo: nsView.bottomAnchor)
        ])
    }
}

/// Configures the hosting NSWindow for an Arc-like ultra-thin frameless chrome
/// with traffic lights aligned into the top-left of the sidebar.
public struct WindowChromeConfigurator: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window else { return }
            configure(window: window)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window {
            configure(window: window)
        }
    }

    @MainActor
    private func configure(window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        // Must be false so SwiftUI `.draggable` items in the sidebar (Favorites, tabs, folders)
        // start drag-and-drop cleanly instead of moving the entire window.
        window.isMovableByWindowBackground = false
        window.toolbar = nil
        window.titlebarSeparatorStyle = .none
    }
}

/// Dedicated native AppKit drag strip for moving the frameless window from safe chrome areas
/// (such as the sidebar top header bar or outer window bezel) without interfering with item drag-and-drop.
public struct WindowDragRegionView: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> WindowDragNSView {
        WindowDragNSView()
    }

    public func updateNSView(_ nsView: WindowDragNSView, context: Context) {}
}

public final class WindowDragNSView: NSView {
    public override var mouseDownCanMoveWindow: Bool {
        true
    }

    public override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

/// Native AppKit sidebar resize handle.
/// Crucially overrides `mouseDownCanMoveWindow = false` so dragging the divider
/// resizes the sidebar smoothly without ever dragging the host NSWindow.
public struct SidebarResizeHandleView: NSViewRepresentable {
    @Binding public var width: CGFloat
    public let minWidth: CGFloat
    public let maxWidth: CGFloat

    public init(width: Binding<CGFloat>, minWidth: CGFloat = 180, maxWidth: CGFloat = 380) {
        self._width = width
        self.minWidth = minWidth
        self.maxWidth = maxWidth
    }

    public func makeNSView(context: Context) -> ResizeDividerNSView {
        let view = ResizeDividerNSView()
        view.onDragStart = { [width] in width }
        view.onDragChanged = { newWidth in
            let clamped = min(maxWidth, max(minWidth, newWidth))
            width = clamped
        }
        return view
    }

    public func updateNSView(_ nsView: ResizeDividerNSView, context: Context) {
        nsView.onDragStart = { [width] in width }
        nsView.onDragChanged = { newWidth in
            let clamped = min(maxWidth, max(minWidth, newWidth))
            width = clamped
        }
    }
}

public final class ResizeDividerNSView: NSView {
    public var onDragStart: (() -> CGFloat)?
    public var onDragChanged: ((CGFloat) -> Void)?

    private var initialMouseX: CGFloat = 0
    private var initialWidth: CGFloat = 224
    private var isDragging: Bool = false

    public override var mouseDownCanMoveWindow: Bool {
        false
    }

    public override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    public override func mouseDown(with event: NSEvent) {
        isDragging = true
        initialMouseX = NSEvent.mouseLocation.x
        initialWidth = onDragStart?() ?? 224
        NSCursor.resizeLeftRight.set()
    }

    public override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let delta = NSEvent.mouseLocation.x - initialMouseX
        onDragChanged?(initialWidth + delta)
    }

    public override func mouseUp(with event: NSEvent) {
        isDragging = false
    }
}
