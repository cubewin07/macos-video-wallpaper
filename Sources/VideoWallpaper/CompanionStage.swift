import AppKit
import QuartzCore
import WallpaperCore

/// Hosts one transparent desktop-layer companion window (`desktopWindow + 2`) per active display
/// for the Spirit Fox and Koi Pond interactive styles (#17).
@MainActor
final class CompanionStage: NSObject {
    private struct Entry {
        let slot: Int
        let window: NSWindow
        let view: CompanionCanvasView
        var isPaused: Bool
    }

    var settings = InteractiveWallpaper.standard {
        didSet {
            guard settings != oldValue else { return }
            entries.values.forEach { $0.view.settings = settings }
        }
    }

    private var entries: [String: Entry] = [:]
    private var displaySlots: [String: Int] = [:]
    private var link: CADisplayLink?
    private weak var linkHost: NSView?
    private var lastTick: CFTimeInterval?

    func sync(
        active: Bool,
        displayIDs: Set<String>,
        pausedDisplays: Set<String>,
        settings: InteractiveWallpaper
    ) {
        self.settings = settings
        guard active, !displayIDs.isEmpty, settings.style.isCompanion else {
            stop()
            return
        }

        var activeScreens: [(id: String, screen: NSScreen)] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, displayIDs.contains(id) else { continue }
            activeScreens.append((id, screen))
        }
        activeScreens.sort { lhs, rhs in
            if lhs.screen.frame.minX != rhs.screen.frame.minX {
                return lhs.screen.frame.minX < rhs.screen.frame.minX
            }
            if lhs.screen.frame.minY != rhs.screen.frame.minY {
                return lhs.screen.frame.minY < rhs.screen.frame.minY
            }
            return lhs.id < rhs.id
        }
        let validIDs = Set(activeScreens.map(\.id))

        for (id, entry) in entries where !validIDs.contains(id) {
            if entry.view === linkHost {
                link?.invalidate()
                link = nil
                linkHost = nil
            }
            entry.window.close()
            entries[id] = nil
        }

        var usedSlots = Set(entries.values.map(\.slot))
        for (id, screen) in activeScreens {
            let paused = pausedDisplays.contains(id)
            if var existing = entries[id] {
                if existing.window.frame != screen.frame {
                    existing.window.setFrame(screen.frame, display: false)
                }
                if existing.view.bounds.size != screen.frame.size {
                    existing.view.frame = NSRect(origin: .zero, size: screen.frame.size)
                    existing.view.resizeSimulation(to: screen.frame.size)
                }
                existing.isPaused = paused
                entries[id] = existing
            } else {
                let slot: Int
                if let remembered = displaySlots[id], !usedSlots.contains(remembered) {
                    slot = remembered
                } else {
                    var candidate = 0
                    while usedSlots.contains(candidate) { candidate += 1 }
                    slot = candidate
                }
                usedSlots.insert(slot)
                displaySlots[id] = slot

                let window = makeWindow(on: screen)
                let view = CompanionCanvasView(
                    frame: NSRect(origin: .zero, size: screen.frame.size),
                    settings: settings,
                    monitorIndex: slot,
                    displaySeed: CompanionSeed.hash(id)
                )
                view.wantsLayer = true
                window.contentView = view
                window.orderFront(nil)
                entries[id] = Entry(slot: slot, window: window, view: view, isPaused: paused)
            }
        }

        ensureDisplayLink()
        let anyPlaying = entries.values.contains { !$0.isPaused }
        if !anyPlaying { lastTick = nil }
        link?.isPaused = !anyPlaying
    }

    func handleClick(at quartzPoint: CGPoint, displayID: String) {
        guard let screen = NSScreen.screens.first(where: { $0.displayUUID == displayID }),
              let number = screen.displayID,
              let entry = entries[displayID],
              !entry.isPaused else { return }
        let localPoint = WindowAwareness.localPixelPoint(quartzPoint, on: CGDisplayBounds(number), scale: 1)
        entry.view.handleClick(at: localPoint)
    }

    func stop() {
        link?.invalidate()
        link = nil
        linkHost = nil
        lastTick = nil
        entries.values.forEach { $0.window.close() }
        entries = [:]
        displaySlots = [:]
    }

    private func ensureDisplayLink() {
        guard link == nil, let host = entries.values.first?.view else { return }
        let link = host.displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
        self.linkHost = host
    }

    private func makeWindow(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        // Above Player's video window (+1), strictly below desktop icons and every app window.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        return window
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTick.map { max(0, link.timestamp - $0) } ?? 0
        lastTick = link.timestamp
        guard dt > 0 else { return }
        for entry in entries.values where !entry.isPaused {
            entry.view.step(dt: dt)
        }
    }
}
