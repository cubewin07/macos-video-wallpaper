import AppKit

/// A small, invisible panel just above the desktop icons. It is shown under the pointer only while
/// the pointer is over a companion, so a press there reaches the companion and Finder draws no
/// selection box. It never takes focus from the app in front.
@MainActor
final class GrabPanel: NSPanel {
    private static let side: CGFloat = 48

    init(onPress: @escaping (NSPoint) -> Void, onDrag: @escaping (NSPoint) -> Void,
         onRelease: @escaping (NSPoint) -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.side, height: Self.side),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        // Set explicitly so the clear panel still receives the pointer
        ignoresMouseEvents = false
        contentView = HandView(onPress: onPress, onDrag: onDrag, onRelease: onRelease)
    }

    override var canBecomeKey: Bool { false }

    func show(at mouse: NSPoint) {
        setFrameOrigin(NSPoint(x: mouse.x - Self.side / 2, y: mouse.y - Self.side / 2))
        if !isVisible { orderFrontRegardless() }
    }

    private final class HandView: NSView {
        private let onPress: (NSPoint) -> Void
        private let onDrag: (NSPoint) -> Void
        private let onRelease: (NSPoint) -> Void

        init(onPress: @escaping (NSPoint) -> Void, onDrag: @escaping (NSPoint) -> Void,
             onRelease: @escaping (NSPoint) -> Void) {
            self.onPress = onPress
            self.onDrag = onDrag
            self.onRelease = onRelease
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with event: NSEvent) { onPress(NSEvent.mouseLocation) }
        override func mouseDragged(with event: NSEvent) { onDrag(NSEvent.mouseLocation) }
        override func mouseUp(with event: NSEvent) { onRelease(NSEvent.mouseLocation) }
    }
}
