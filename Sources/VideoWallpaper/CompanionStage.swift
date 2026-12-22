import AppKit
import QuartzCore
import WallpaperCore

/// Hosts one transparent desktop-layer companion window (`desktopWindow + 2`) per active display
/// and moves the companions that live on them (#17). While they roam, all displays are one desk.
@MainActor
final class CompanionStage: NSObject {
    private struct Entry {
        let slot: Int
        let window: NSWindow
        var view: CompanionCanvasView?
    }

    /// What the companions were born from; any change to it starts them afresh.
    private struct Birth: Equatable {
        var style: InteractiveWallpaper.Style
        var variant: Int?
        var roams: Bool
        var displays: [String]
    }

    var settings = InteractiveWallpaper.standard {
        didSet {
            guard settings != oldValue else { return }
            entries.values.forEach {
                $0.view?.settings = settings
                $0.view?.needsDisplay = true
            }
        }
    }

    private var entries: [String: Entry] = [:]
    private var scenes: [CompanionScene] = []
    private var born: Birth?
    private var displaySlots: [String: Int] = [:]
    private var link: CADisplayLink?
    private weak var linkHost: NSView?
    private var lastTick: CFTimeInterval?
    private var clock = FixedStepClock()
    private var windows = WindowSnapshot(windows: [])
    private var lastWindowRead: CFTimeInterval = 0
    /// Asked for while a mouse button is down, so a window being dragged keeps its riders.
    var readWindows: (() -> Void)?
    private var pointer = PointerTracker()
    private lazy var grabber = GrabPanel(
        onPress: { [weak self] point in self?.press(at: point) },
        onDrag: { [weak self] point in self?.dragHeld(to: point) },
        onRelease: { [weak self] point in self?.letGo(at: point) })
    /// The press in progress: where it began, and whether it became a drag.
    private var press: (scene: CompanionScene, start: CGPoint, isDrag: Bool)?
    private var handSamples: [(point: CGPoint, time: CFTimeInterval)] = []

    func updateWindows(_ snapshot: WindowSnapshot) {
        windows = snapshot
        for scene in scenes {
            let pointer = scene.world.pointer
            scene.world = furnished(scene.world.screens)
            scene.world.pointer = pointer
        }
    }

    private func furnished(_ screens: [CompanionWorld.Screen]) -> CompanionWorld {
        var world = CompanionWorld(screens: screens)
        world.isSolid = settings.usesWindows
        if settings.usesWindows {
            (world.ledges, world.obstacles) = windows.companionSurfaces(on: screens)
        }
        return world
    }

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

        var screens: [(id: String, screen: NSScreen, bounds: CGRect)] = []
        for screen in NSScreen.screens {
            guard let id = screen.displayUUID, let number = screen.displayID, displayIDs.contains(id) else { continue }
            screens.append((id, screen, CGDisplayBounds(number)))
        }
        screens.sort { ($0.bounds.minX, $0.bounds.minY, $0.id) < ($1.bounds.minX, $1.bounds.minY, $1.id) }

        for (id, entry) in entries where !screens.contains(where: { $0.id == id }) {
            entry.window.close()
            entries[id] = nil
        }
        var usedSlots = Set(entries.values.map(\.slot))
        for (id, screen, _) in screens {
            if let entry = entries[id] {
                if entry.window.frame != screen.frame { entry.window.setFrame(screen.frame, display: false) }
            } else {
                var slot = displaySlots[id] ?? 0
                while usedSlots.contains(slot) { slot += 1 }
                usedSlots.insert(slot)
                displaySlots[id] = slot
                entries[id] = Entry(slot: slot, window: makeWindow(on: screen))
            }
        }

        // The menu bar and Dock mark where the usable floor is
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let worldScreens = screens.map { item in
            CompanionWorld.Screen(frame: item.bounds, floorY: primaryHeight - item.screen.visibleFrame.minY,
                                  isActive: !pausedDisplays.contains(item.id))
        }
        let birth = Birth(style: settings.style, variant: settings.variant, roams: settings.roams,
                          displays: screens.map(\.id))
        let groups = settings.roams ? [Array(screens.indices)] : screens.indices.map { [$0] }
        if birth != born || scenes.count != groups.count {
            born = birth
            scenes = groups.map { group in
                let homes = group.compactMap { index -> CompanionPopulation.Home? in
                    let (id, _, bounds) = screens[index]
                    guard let slot = entries[id]?.slot else { return nil }
                    return .init(frame: bounds, slot: slot, seed: CompanionSeed.hash(id))
                }
                return CompanionScene(
                    population: CompanionPopulation(style: settings.style, homes: homes, variant: settings.variant),
                    world: furnished(group.map { worldScreens[$0] }))
            }
            entries.keys.forEach { entries[$0]?.view = nil }
        }

        for (group, scene) in zip(groups, scenes) {
            scene.world = furnished(group.map { worldScreens[$0] })
            for index in group {
                let (id, screen, bounds) = screens[index]
                guard let entry = entries[id] else { continue }
                let frame = NSRect(origin: .zero, size: screen.frame.size)
                if let view = entry.view {
                    view.frame = frame
                    view.origin = bounds.origin
                    view.needsDisplay = true
                } else {
                    let view = CompanionCanvasView(frame: frame, scene: scene, origin: bounds.origin,
                                                   settings: settings)
                    view.wantsLayer = true
                    entry.window.contentView = view
                    entry.window.orderFront(nil)
                    entries[id]?.view = view
                    if linkHost !== view { invalidateLink() }
                }
            }
        }

        ensureDisplayLink()
        let anyPlaying = worldScreens.contains(where: \.isActive)
        if !anyPlaying {
            lastTick = nil
            grabber.orderOut(nil)
        }
        link?.isPaused = !anyPlaying
    }

    func handleClick(at quartzPoint: CGPoint, displayID: String) {
        guard let scene = entries[displayID]?.view?.scene,
              !scene.world.isFrozen(quartzPoint) else { return }
        scene.population.handleClick(at: quartzPoint, world: scene.world, settings: settings)
        redraw()
    }

    // MARK: - Picking companions up

    private func quartz(_ appKit: NSPoint) -> CGPoint {
        InteractiveWallpaper.quartzPoint(fromAppKit: appKit, primaryHeight: NSScreen.screens.first?.frame.height ?? 0)
    }

    /// Tells each desk where the pointer is, and puts the grab panel under it while it is over a
    /// creature, so a press there reaches the creature instead of the desktop.
    private func followPointer(dt: Double) {
        guard settings.followsCursor else {
            for scene in scenes { scene.world.pointer = nil }
            grabber.orderOut(nil)
            return
        }
        let mouse = NSEvent.mouseLocation
        let point = quartz(mouse)
        let tracked = pointer.update(to: point, dt: dt)
        let pressed = NSEvent.pressedMouseButtons != 0
        let scene = scenes.first { scene in scene.world.screens.contains { $0.isActive && $0.frame.contains(point) } }
        let onDesktop = press != nil || (scene != nil && windows.isDesktopClick(point))
        for other in scenes { other.world.pointer = other === scene && onDesktop ? tracked : nil }
        // Never appear under a button already held: that is someone selecting or dragging files
        if press == nil {
            if !pressed, onDesktop, let scene, scene.population.canGrab(at: point, settings: settings) {
                grabber.show(at: mouse)
            } else if !pressed {
                grabber.orderOut(nil)
            }
        }
    }

    private func press(at appKit: NSPoint) {
        let point = quartz(appKit)
        guard let scene = scenes.first(where: { $0.world.screens.contains { $0.frame.contains(point) } }) else { return }
        press = (scene, point, false)
        handSamples = [(point, CACurrentMediaTime())]
    }

    private func dragHeld(to appKit: NSPoint) {
        guard var current = press else { return }
        let point = quartz(appKit)
        if !current.isDrag, hypot(point.x - current.start.x, point.y - current.start.y) > 4 {
            current.isDrag = current.scene.population.grab(at: current.start, settings: settings)
            press = current
        }
        guard current.isDrag else { return }
        current.scene.population.drag(to: point)
        let now = CACurrentMediaTime()
        handSamples.append((point, now))
        handSamples.removeAll { now - $0.time > 0.1 }
    }

    private func letGo(at appKit: NSPoint) {
        guard let current = press else { return }
        press = nil
        let point = quartz(appKit)
        if current.isDrag {
            // The hand's speed over the last moments; a pause before letting go throws nothing
            var velocity = CGPoint.zero
            if let first = handSamples.first, let last = handSamples.last,
               last.time - first.time > 0.01, CACurrentMediaTime() - last.time < 0.08 {
                let span = last.time - first.time
                velocity = CGPoint(x: (last.point.x - first.point.x) / span, y: (last.point.y - first.point.y) / span)
            }
            current.scene.population.release(velocity: velocity)
        } else {
            current.scene.population.handleClick(at: point, world: current.scene.world, settings: settings)
        }
        handSamples = []
        grabber.orderOut(nil)
        redraw()
    }

    func stop() {
        grabber.orderOut(nil)
        press = nil
        pointer.reset()
        invalidateLink()
        lastTick = nil
        entries.values.forEach { $0.window.close() }
        entries = [:]
        scenes = []
        born = nil
        displaySlots = [:]
        clock.reset()
    }

    private func invalidateLink() {
        link?.invalidate()
        link = nil
        linkHost = nil
    }

    private func ensureDisplayLink() {
        guard link == nil, let host = entries.values.compactMap(\.view).first else { return }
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
        if settings.usesWindows && NSEvent.pressedMouseButtons != 0 && link.timestamp - lastWindowRead > 0.1 {
            lastWindowRead = link.timestamp
            readWindows?()
        }
        followPointer(dt: dt)
        let steps = clock.steps(for: dt)
        guard steps > 0 else { return }
        for scene in scenes {
            for _ in 0..<steps {
                scene.population.step(dt: FixedStepClock.step, world: scene.world, settings: settings)
            }
        }
        redraw()
    }

    private func redraw() {
        entries.values.forEach { $0.view?.needsDisplay = true }
    }
}
